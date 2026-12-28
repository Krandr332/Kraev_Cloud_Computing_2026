# Практика 5 — Logbroker на Yandex Cloud

Собрал сервис приёма логов: NGINX-балансировщик с публичным IP, два приватных
бэкенда (Logbroker), ClickHouse и NAT-инстанс, чтобы приватные узлы выходили
в интернет. Инфраструктура (сеть, ВМ) — в OpenTofu, конфигурация софта —
в Ansible. `tofu apply` поднимает голые ВМ, `ansible-playbook` их настраивает.

## Что просило задание
- балансировщик + бэкенды + хранилище, всё одной командой Terraform/OpenTofu (+5)
- приватные узлы без публичного IP, наружу только через балансировщик,
  в сети ровно 2 публичных адреса (+3)
- лог не теряется при перезапуске бэкенда или базы — персистентный буфер (+2)
- бонус: конфигурация узлов через Ansible (+3)

## Схема

```
интернет
   |  :80
[ nginx  (публичный IP) ]
   |  :8080
[ be1 (приватный) ]   [ be2 (приватный) ]     <- Logbroker, файловый буфер
   |        \           /  |
   |         \         /   |  :8123
   |          [ clickhouse (приватный) ]
   |
[ nat-instance (публичный IP) ]   <- выход приватных в интернет + ssh -J
```

Публичный IPv4 есть только у nginx и nat. Бэкенды и clickhouse — `nat = false`,
снаружи их не видно. Исходящий трафик приватной подсети уходит через NAT
(статический маршрут 0.0.0.0/0 в `yandex_vpc_route_table`). Все ВМ — экономный
профиль из методички: standard-v3, 2 vCPU @ 20%, 1–2 ГБ RAM, 15 ГБ network-hdd,
preemptible.

## Как разворачивать

```bash
cp terraform.tfvars.example terraform.tfvars   # вписать cloud_id / folder_id
export YC_TOKEN="$(yc iam create-token)"
tofu apply
tofu output
```

Дальше Ansible:

```bash
cd ansible
cp inventory.ini.example inventory.ini          # вписать IPs из tofu output
ansible-playbook playbook.yml
```

Порядок в плейбуке важен: NAT настраивается первым (Play 1), иначе приватные
узлы не имеют интернета и apt/docker не работают. Остальные три пley'а
(nginx, backends, clickhouse) идут после.

## Как проверял (реальные адреса из моего облака)

- публичных ровно два: nginx `51.250.8.236`, nat `51.250.2.126`
- на бэкенд попасть можно только через jump-хост:
  `ssh -J ubuntu@51.250.2.126 ubuntu@10.130.0.57`
- кидаю батч через балансировщик:
  `curl -s http://51.250.8.236/write_log -d '{"logs": [[1, "hi"], [2, "yo"]]}'`
  -> `{"accepted": 2}`
- через пару секунд строки уже в ClickHouse:
  ```bash
  ssh -J ubuntu@51.250.2.126 ubuntu@10.130.0.48 \
    "docker exec clickhouse-server clickhouse-client -q 'SELECT * FROM default.kek'"
  ```

## Почему лог не теряется (персистентность)

`app/logbroker.py`, только стандартная библиотека Python:

1. `POST /write_log`: строки пишутся в файл буфера (`/var/lib/logbroker/buffer/`)
   с fsync, и только после этого возвращается 200 OK.
2. фоновый воркер раз в ~секунду атомарно забирает накопленные файлы, вставляет
   их одним INSERT'ом в ClickHouse (HTTP :8123) и удаляет файл только после
   подтверждения; при ошибке файл возвращается в буфер и пробуем снова.
3. после рестарта сервиса/ВМ неотправленные файлы догружаются в базу; при
   SIGTERM текущий буфер сбрасывается в ClickHouse (graceful shutdown).

Проверка: кинул логи, сделал `systemctl restart logbroker` на бэкенде — после
старта строки оказались в CH, ничего не пропало.

## На что наткнулся (подводные камни)

- **SG на NAT**: если на инстансе открыт только 22-й порт, транзитные пакеты
  (они приходят на произвольные порты) группа безопасности просто роняет.
  Пришлось добавить `ingress any` с приватной подсети.
- **маскерейд**: правило `-s <priv_cidr> ! -o eth0 -j MASQUERADE` не срабатывает,
  когда у ВМ одна сетевая карта (весь трафик так и так идёт через eth0) —
  убрал условие по интерфейсу.
- **ClickHouse в докере**: по умолчанию слушает только localhost и для
  удалённых соединений требует пароль. Поставил `listen_host = 0.0.0.0` + свой
  users-конфиг и переменную `CLICKHOUSE_SKIP_USER_SETUP=1`.
- **Ansible + ProxyJump**: приватные узлы недоступны напрямую, в инвенторе
  для них прописан `ansible_ssh_common_args="-o ProxyJump=ubuntu@<NAT_IP>"`.
  Без этого Ansible не может к ним подключиться.

## Файлы

- `main_network.tf` — сеть, подсети, таблица маршрутов, группы безопасности
- `main_compute.tf` — 5 ВМ (nginx, N бэкендов, clickhouse, nat)
- `ansible/playbook.yml` — конфигурация всех узлов (NAT → nginx → backends → CH)
- `ansible/inventory.ini.example` — шаблон инвенторя
- `ansible/files/logbroker.py` — приложение (копия app/logbroker.py)
- `ansible/templates/` — Jinja2-шаблоны (nginx upstream, CH listen.xml)
- `app/logbroker.py` — исходник приложения с персистентным буфером

`*.tfstate` и секреты в репу не попадают (см. `.gitignore`).
