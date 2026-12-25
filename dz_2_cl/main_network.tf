# Сеть hw2: одна VPC, две подсети.
# Публичная подсеть (без таблицы маршрутов): балансировщик NGINX и NAT-инстанс —
# ровно эти два узла получают публичные IPv4 (nat = true).
# Приватная подсеть: бэкенды Logbroker и ClickHouse (nat = false),
# их исходящий трафик уходит через NAT-инстанс по статическому маршруту 0.0.0.0/0.

locals {
  hw2_public_cidr  = "10.130.0.0/27"
  hw2_private_cidr = "10.130.0.32/27"
}

resource "yandex_vpc_network" "hw2" {
  name = "${var.student_prefix}-hw2-net"
}

resource "yandex_vpc_subnet" "hw2_public" {
  name           = "${var.student_prefix}-hw2-subnet-public"
  zone           = var.zone
  network_id     = yandex_vpc_network.hw2.id
  v4_cidr_blocks = [local.hw2_public_cidr]
}

resource "yandex_vpc_route_table" "hw2" {
  name       = "${var.student_prefix}-hw2-rt"
  network_id = yandex_vpc_network.hw2.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    next_hop_address   = yandex_compute_instance.nat.network_interface[0].ip_address
  }
}

resource "yandex_vpc_subnet" "hw2_private" {
  name           = "${var.student_prefix}-hw2-subnet-private"
  zone           = var.zone
  network_id     = yandex_vpc_network.hw2.id
  v4_cidr_blocks = [local.hw2_private_cidr]
  route_table_id = yandex_vpc_route_table.hw2.id
}

# Балансировщик: наружу только 80/443 (+22 для администрирования),
# наружу из него — только на порты бэкендов в приватной подсети.
resource "yandex_vpc_security_group" "hw2_nginx" {
  name       = "${var.student_prefix}-hw2-sg-nginx"
  network_id = yandex_vpc_network.hw2.id

  ingress {
    protocol       = "tcp"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    protocol       = "tcp"
    port           = 443
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    protocol       = "tcp"
    port           = 22
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol       = "any"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# NAT-инстанс: SSH снаружи + прокичка исходящего трафика приватной подсети.
# Важно: правило ingress "any" с приватной подсети — без него SG роняет
# транзитные пакеты (они приходят не на 22-й порт, а на произвольные),
# и маскерейд просто не видит трафика.
resource "yandex_vpc_security_group" "hw2_nat" {
  name       = "${var.student_prefix}-hw2-sg-nat"
  network_id = yandex_vpc_network.hw2.id

  ingress {
    protocol       = "tcp"
    port           = 22
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  # транзитный трафик с бэкендов/ClickHouse через NAT в интернет
  ingress {
    protocol       = "any"
    v4_cidr_blocks = [local.hw2_private_cidr]
  }

  egress {
    protocol       = "any"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# Приватные узлы (бэкенды + ClickHouse):
# 22 — только с NAT-инстанса (ProxyJump), 8080 — только с NGINX,
# 8123/9000 — только из приватной подсети (бэкенды -> ClickHouse).
resource "yandex_vpc_security_group" "hw2_internal" {
  name       = "${var.student_prefix}-hw2-sg-internal"
  network_id = yandex_vpc_network.hw2.id

  ingress {
    protocol       = "tcp"
    port           = 22
    v4_cidr_blocks = [local.hw2_public_cidr]
  }

  ingress {
    protocol       = "tcp"
    port           = var.backend_port
    v4_cidr_blocks = [local.hw2_public_cidr]
  }

  ingress {
    protocol       = "tcp"
    port           = 8123
    v4_cidr_blocks = [local.hw2_private_cidr]
  }

  ingress {
    protocol       = "tcp"
    port           = 9000
    v4_cidr_blocks = [local.hw2_private_cidr]
  }

  egress {
    protocol       = "any"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}
