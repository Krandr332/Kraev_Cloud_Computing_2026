#!/bin/bash
set -eux

mkdir -p /var/lib/logbroker/buffer /etc/logbroker /opt/logbroker

cat > /etc/logbroker/conf.env <<ENV
CH_HOST=${ch_host}
ENV

echo '${app_b64}' | base64 -d > /opt/logbroker/app.py
chmod 755 /opt/logbroker/app.py

cat > /etc/systemd/system/logbroker.service <<'UNIT'
[Unit]
Description=Logbroker (persistent file buffer -> ClickHouse)
After=network-online.target
Wants=network-online.target

[Service]
EnvironmentFile=/etc/logbroker/conf.env
ExecStart=/usr/bin/python3 /opt/logbroker/app.py
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable logbroker
systemctl restart logbroker

sleep 2
curl -sf http://127.0.0.1:8080/healthcheck || journalctl -u logbroker --no-pager | tail -20
