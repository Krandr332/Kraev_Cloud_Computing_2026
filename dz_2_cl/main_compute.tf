data "yandex_compute_image" "ubuntu" {
  folder_id = "standard-images"
  family    = "ubuntu-2404-lts"
}

locals {
  ssh_meta = "ubuntu:${trimspace(file(pathexpand(var.ssh_public_key_path)))}"
}

# NAT-инстанс: публичный IP, выход в интернет для приватных узлов + точка входа ProxyJump.
resource "yandex_compute_instance" "nat" {
  name        = "${var.student_prefix}-hw2-nat"
  zone        = var.zone
  platform_id = "standard-v3"

  scheduling_policy {
    preemptible = true
  }

  resources {
    cores         = 2
    memory        = 1
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      name     = "${var.student_prefix}-hw2-nat-boot"
      size     = 15
      type     = "network-hdd"
      image_id = data.yandex_compute_image.ubuntu.id
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.hw2_public.id
    ipv4               = true
    nat                = true
    security_group_ids = [yandex_vpc_security_group.hw2_nat.id]
  }

  metadata = {
    ssh-keys = local.ssh_meta
  }
}

# Балансировщик NGINX: единственная открытая точка входа (80/443).
resource "yandex_compute_instance" "nginx" {
  name        = "${var.student_prefix}-hw2-nginx"
  zone        = var.zone
  platform_id = "standard-v3"

  scheduling_policy {
    preemptible = true
  }

  resources {
    cores         = 2
    memory        = 1
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      name     = "${var.student_prefix}-hw2-nginx-boot"
      size     = 15
      type     = "network-hdd"
      image_id = data.yandex_compute_image.ubuntu.id
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.hw2_public.id
    ipv4               = true
    nat                = true
    security_group_ids = [yandex_vpc_security_group.hw2_nginx.id]
  }

  metadata = {
    ssh-keys = local.ssh_meta
  }
}

# Бэкенды Logbroker: приватные, без публичного IP.
resource "yandex_compute_instance" "backend" {
  count       = var.backend_count
  name        = "${var.student_prefix}-hw2-be${count.index + 1}"
  zone        = var.zone
  platform_id = "standard-v3"

  scheduling_policy {
    preemptible = true
  }

  resources {
    cores         = 2
    memory        = 1
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      name     = "${var.student_prefix}-hw2-be${count.index + 1}-boot"
      size     = 15
      type     = "network-hdd"
      image_id = data.yandex_compute_image.ubuntu.id
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.hw2_private.id
    ipv4               = true
    nat                = false
    security_group_ids = [yandex_vpc_security_group.hw2_internal.id]
  }

  metadata = {
    ssh-keys = local.ssh_meta
  }
}

# ClickHouse: приватный, контейнер с персистентным томом.
resource "yandex_compute_instance" "clickhouse" {
  name        = "${var.student_prefix}-hw2-clickhouse"
  zone        = var.zone
  platform_id = "standard-v3"

  scheduling_policy {
    preemptible = true
  }

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      name     = "${var.student_prefix}-hw2-ch-boot"
      size     = 15
      type     = "network-hdd"
      image_id = data.yandex_compute_image.ubuntu.id
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.hw2_private.id
    ipv4               = true
    nat                = false
    security_group_ids = [yandex_vpc_security_group.hw2_internal.id]
  }

  metadata = {
    ssh-keys = local.ssh_meta
  }
}
