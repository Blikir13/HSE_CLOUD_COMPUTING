locals {
  nat_ip_public = yandex_compute_instance.nat.network_interface[0].nat_ip_address
  backend_ips   = yandex_compute_instance.backend[*].network_interface[0].ip_address
  db_ip         = yandex_compute_instance.clickhouse.network_interface[0].ip_address
}

output "nat_ip" {
  value = local.nat_ip_public
}

output "lb_ip" {
  value = yandex_compute_instance.nginx.network_interface[0].nat_ip_address
}

output "backend_ips" {
  value = local.backend_ips
}

output "clickhouse_ip" {
  value = local.db_ip
}

# Адреса для Ansible обновляются при каждом apply.
resource "local_file" "ansible_inventory" {
  filename        = "${path.module}/../ansible/inventory/hosts.yml"
  file_permission = "0600"
  content = templatefile("${path.module}/hosts.yml.tftpl", {
    key         = pathexpand(var.ssh_key)
    bastion     = local.nat_ip_public
    nginx       = yandex_compute_instance.nginx.network_interface[0].ip_address
    backend_ips = local.backend_ips
    db          = local.db_ip
  })
}
