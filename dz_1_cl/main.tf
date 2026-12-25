data "yandex_compute_image" "ubuntu" {
  folder_id = "standard-images"
  family    = "ubuntu-2404-lts"
}

resource "yandex_vpc_network" "hw1_net" {
  name = "${var.student_prefix}-net"
}

resource "yandex_vpc_subnet" "hw1_subnet" {
  name           = "${var.student_prefix}-subnet"
  zone           = var.zone
  network_id     = yandex_vpc_network.hw1_net.id
  v4_cidr_blocks = ["10.120.0.0/24"]
}

resource "yandex_vpc_security_group" "hw1_sg" {
  name       = "${var.student_prefix}-sg"
  network_id = yandex_vpc_network.hw1_net.id

  ingress {
    protocol       = "tcp"
    port           = 22
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    protocol       = "tcp"
    port           = var.service_port
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol       = "any"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_compute_instance" "hw1_vm" {
  name = "${var.student_prefix}-vm"
  zone = var.zone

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
      name     = "${var.student_prefix}-boot"
      size     = 15
      type     = "network-hdd"
      image_id = data.yandex_compute_image.ubuntu.id
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.hw1_subnet.id
    ipv4               = true
    nat                = true
    security_group_ids = [yandex_vpc_security_group.hw1_sg.id]
  }

  metadata = {
    user-data = templatefile("${path.module}/cloud-init.yaml", {
      vm_user              = "ubuntu"
      ssh_pub_key          = trimspace(file(pathexpand(var.ssh_public_key_path)))
      code_server_password = var.code_server_password
    })
  }
}
