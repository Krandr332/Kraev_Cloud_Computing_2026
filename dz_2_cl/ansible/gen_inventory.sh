#!/bin/bash
# Генерит ansible/inventory.ini и ips.env из tofu output
set -e
cd "$(dirname "$0")/.."

NGINX_IP=$(tofu output -raw nginx_public_ip)
NAT_IP=$(tofu output -raw nat_public_ip)
CH_IP=$(tofu output -raw clickhouse_private_ip)
BE1_IP=$(tofu output -json | python3 -c "import sys,json; print(json.load(sys.stdin)['backend_private_ips']['value'][0])")
BE2_IP=$(tofu output -json | python3 -c "import sys,json; print(json.load(sys.stdin)['backend_private_ips']['value'][1])")

echo "nginx=$NGINX_IP nat=$NAT_IP be1=$BE1_IP be2=$BE2_IP ch=$CH_IP"

cat > ansible/inventory.ini <<EOF
[nginx]
nginx ansible_host=${NGINX_IP} ansible_user=ubuntu

[nat]
nat ansible_host=${NAT_IP} ansible_user=ubuntu

[backends]
be1 ansible_host=${BE1_IP} ansible_user=ubuntu ansible_ssh_common_args="-o ProxyJump=ubuntu@${NAT_IP}"
be2 ansible_host=${BE2_IP} ansible_user=ubuntu ansible_ssh_common_args="-o ProxyJump=ubuntu@${NAT_IP}"

[clickhouse]
ch ansible_host=${CH_IP} ansible_user=ubuntu ansible_ssh_common_args="-o ProxyJump=ubuntu@${NAT_IP}"

[all:vars]
ansible_python_interpreter=/usr/bin/python3
EOF

cat > ips.env <<EOF
export NGINX_IP=${NGINX_IP}
export NAT_IP=${NAT_IP}
export BE1_IP=${BE1_IP}
export BE2_IP=${BE2_IP}
export CH_IP=${CH_IP}
EOF

echo "inventory.ini + ips.env готовы"
