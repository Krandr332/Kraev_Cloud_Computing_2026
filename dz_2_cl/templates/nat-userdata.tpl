#!/bin/bash
set -eux

# NAT-инстанс: включаем IP-forwarding и маскереди для приватной подсети,
# чтобы бэкенды и ClickHouse выходили в интернет через эту ВМ.

cat > /etc/sysctl.d/99-nat.conf <<SYSCTL
net.ipv4.ip_forward = 1
SYSCTL
sysctl --system

# одна сетевая карта (eth0) и на вход, и на выход — поэтому маскередируем
# весь трафик с приватной подсети без условия по интерфейсу.
iptables -t nat -A POSTROUTING -s ${private_cidr} -j MASQUERADE

apt-get update -y
DEBIAN_FRONTEND=noninteractive apt-get install -y iptables-persistent
netfilter-persistent save
