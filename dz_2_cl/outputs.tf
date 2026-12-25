output "nginx_public_ip" {
  description = "Публичный IP балансировщика NGINX (точка входа)"
  value       = yandex_compute_instance.nginx.network_interface[0].nat_ip_address
}

output "nat_public_ip" {
  description = "Публичный IP NAT-инстанса (SSH bastion)"
  value       = yandex_compute_instance.nat.network_interface[0].nat_ip_address
}

output "public_ips" {
  description = "Все публичные IPv4 стенда — ровно два: NGINX и NAT"
  value = [
    yandex_compute_instance.nginx.network_interface[0].nat_ip_address,
    yandex_compute_instance.nat.network_interface[0].nat_ip_address,
  ]
}

output "backend_private_ips" {
  description = "Внутренние IP бэкендов Logbroker (без публичных адресов)"
  value       = [for b in yandex_compute_instance.backend : b.network_interface[0].ip_address]
}

output "clickhouse_private_ip" {
  description = "Внутренний IP узла ClickHouse (без публичного адреса)"
  value       = yandex_compute_instance.clickhouse.network_interface[0].ip_address
}

output "ssh_jump" {
  description = "Пример входа на приватный бэкенд через NAT-инстанс"
  value       = "ssh -J ubuntu@${yandex_compute_instance.nat.network_interface[0].nat_ip_address} ubuntu@${yandex_compute_instance.backend[0].network_interface[0].ip_address}"
}
