#!/bin/bash
set -eux

apt-get update -y
apt-get install -y nginx

cat > /etc/nginx/sites-available/logbroker <<'NGINX'
upstream logbroker {
${upstream_servers}
}

server {
    listen 80 default_server;
    listen [::]:80 default_server;

    location / {
        proxy_pass http://logbroker;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
NGINX

rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/logbroker /etc/nginx/sites-enabled/logbroker

nginx -t
systemctl enable nginx
systemctl restart nginx
