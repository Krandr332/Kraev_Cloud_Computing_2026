#!/bin/bash
set -eux

apt-get update -y
apt-get install -y docker.io
systemctl enable docker
systemctl start docker

mkdir -p "$HOME/logbroker_clickhouse_database"

# по умолчанию образ clickhouse слушает только на localhost и требует пароль
# для удалённых соединений. Нам нужно: слушать на всех интерфейсах и принимать
# соединения от бэкендов без пароля — поэтому кладём свой конфиг пользователей
# и просим init-скрипт образа не трогать нашу настройку юзеров.
mkdir -p "$HOME/ch-config"
cat > "$HOME/ch-config/listen.xml" <<'CHCFG'
<clickhouse>
    <listen_host>0.0.0.0</listen_host>
    <users>
        <default>
            <networks>
                <ip>0.0.0.0/0</ip>
            </networks>
        </default>
    </users>
</clickhouse>
CHCFG

docker run -d --name clickhouse-server \
  --restart unless-stopped \
  --ulimit nofile=262144:262144 \
  -e CLICKHOUSE_SKIP_USER_SETUP=1 \
  -p 8123:8123 -p 9000:9000 \
  --volume "$HOME/logbroker_clickhouse_database:/var/lib/clickhouse" \
  --volume "$HOME/ch-config/listen.xml:/etc/clickhouse-server/config.d/listen.xml" \
  clickhouse/clickhouse-server

# ждём, пока сервер примет подключения
for i in $(seq 1 30); do
  if docker exec clickhouse-server clickhouse-client -q "SELECT 1" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

docker exec clickhouse-server clickhouse-client -q \
  "CREATE TABLE IF NOT EXISTS default.kek (a Int32, b String) ENGINE = MergeTree() PRIMARY KEY a ORDER BY a"
