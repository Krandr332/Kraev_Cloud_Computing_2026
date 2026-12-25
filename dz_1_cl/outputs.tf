output "vm_name" {
  value = yandex_compute_instance.hw1_vm.name
}

output "vm_internal_ip" {
  value = yandex_compute_instance.hw1_vm.network_interface[0].ip_address
}

output "vm_public_ip" {
  value = yandex_compute_instance.hw1_vm.network_interface[0].nat_ip_address
}

output "ssh_command" {
  value = "ssh ubuntu@${yandex_compute_instance.hw1_vm.network_interface[0].nat_ip_address}"
}

output "ssh_tunnel_command" {
  value = "ssh -L ${var.service_port}:127.0.0.1:${var.service_port} ubuntu@${yandex_compute_instance.hw1_vm.network_interface[0].nat_ip_address}"
}

output "code_server_url" {
  value = "http://${yandex_compute_instance.hw1_vm.network_interface[0].nat_ip_address}:${var.service_port}"
}
