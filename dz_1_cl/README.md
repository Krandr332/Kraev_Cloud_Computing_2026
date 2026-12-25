# Практика 4 — Yandex Cloud + Terraform

Стенд в каталоге `student-kraev` (облако hse-cloud-2026): сеть + подсеть + security group
+ прерываемая ВМ (standard-v3, 2 vCPU 20%, 2 ГБ, 15 ГБ network-hdd, ubuntu-2404-lts),
на ВМ code-server на :8080 с паролем.

По файлам: `versions.tf` — провайдер yandex-cloud/yandex; `variables.tf` — входы,
зона только a/d/e; `main.tf` — kraev-net, подсеть 10.120.0.0/24, SG (tcp 22, tcp 8080,
egress any — без egress cloud-init не тянет пакеты), ВМ с user-data;
`cloud-init.yaml` — ставит code-server и включает в systemd (шаблон из конспекта);
`outputs.tf` — IP, URL, команды ssh. Пароль лежит только в `terraform.tfvars`,
он в `.gitignore` (как и tfstate), перед отправкой проверил `git status --ignored`.

Запуск:

```bash
export YC_TOKEN="$(yc iam create-token)"
tofu plan && tofu apply
# ssh yc-hw1, http://<ip>:8080, sudo reboot — сервис поднялся сам
tofu destroy
```

Из РФ releases.hashicorp.com не открывается, поэтому бинарник OpenTofu взял с
hashicorp-releases.yandexcloud.net, а плагины идут через зеркало
terraform-mirror.yandexcloud.net в ~/.terraformrc.
