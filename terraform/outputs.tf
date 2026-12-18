locals {
  public_ip   = yandex_compute_instance.lab.network_interface[0].nat_ip_address
  ssh_options = "-i ~/.ssh/yc_hw1 -o IdentitiesOnly=yes"
}

output "internal_ip" {
  value = yandex_compute_instance.lab.network_interface[0].ip_address
}
output "public_ip" {
  value = local.public_ip
}
output "ssh_command" {
  value = "ssh ${local.ssh_options} ubuntu@${local.public_ip}"
}
output "ssh_tunnel" {
  value = "ssh ${local.ssh_options} -o ExitOnForwardFailure=yes -N -L 127.0.0.1:18080:127.0.0.1:8080 ubuntu@${local.public_ip}"
}
output "code_server_url" {
  value = "http://127.0.0.1:18080/"
}
