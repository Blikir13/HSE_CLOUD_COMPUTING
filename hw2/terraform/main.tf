provider "yandex" {
  cloud_id  = var.cloud_id
  folder_id = var.folder_id
  zone      = var.zone
}

data "yandex_compute_image" "ubuntu" {
  folder_id = "standard-images"
  family    = "ubuntu-2404-lts"
}

locals {
  private_cidr = "10.68.1.0/24"
  nat_ip       = "10.68.0.5"
  nginx_ip     = "10.68.0.10"
  public_key   = trimspace(file(pathexpand("${var.ssh_key}.pub")))
  ssh_metadata = {
    ssh-keys  = "ubuntu:${local.public_key}"
    user-data = <<-YAML
      #cloud-config
      ssh_pwauth: false
      users:
        - name: ubuntu
          shell: /bin/bash
          sudo: ["ALL=(ALL) NOPASSWD:ALL"]
          ssh_authorized_keys:
            - ${jsonencode(local.public_key)}
    YAML
  }
}

resource "yandex_vpc_network" "net" {
  name = "hw2-network"
}

resource "yandex_vpc_subnet" "public" {
  name           = "hw2-public"
  network_id     = yandex_vpc_network.net.id
  zone           = var.zone
  v4_cidr_blocks = ["10.68.0.0/24"]
}

resource "yandex_vpc_route_table" "egress" {
  name       = "hw2-egress"
  network_id = yandex_vpc_network.net.id
  static_route {
    destination_prefix = "0.0.0.0/0"
    next_hop_address   = yandex_compute_instance.nat.network_interface[0].ip_address
  }
}

resource "yandex_vpc_subnet" "private" {
  name           = "hw2-private"
  network_id     = yandex_vpc_network.net.id
  zone           = var.zone
  v4_cidr_blocks = [local.private_cidr]
  route_table_id = yandex_vpc_route_table.egress.id
}

# Только у бастиона есть внешний SSH. Он принимает трафик приватной подсети для NAT.
resource "yandex_vpc_security_group" "nat" {
  name       = "hw2-nat-sg"
  network_id = yandex_vpc_network.net.id
  ingress {
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = [var.admin_cidr]
  }
  ingress {
    protocol       = "ANY"
    v4_cidr_blocks = [local.private_cidr]
  }
  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# Остальные машины получают одну общую группу для SSH с NAT и исходящих соединений.
resource "yandex_vpc_security_group" "management" {
  name       = "hw2-management"
  network_id = yandex_vpc_network.net.id
  ingress {
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = ["${local.nat_ip}/32"]
  }
  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_vpc_security_group" "nginx" {
  name       = "hw2-http"
  network_id = yandex_vpc_network.net.id
  ingress {
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_vpc_security_group" "backend" {
  name       = "hw2-logbroker"
  network_id = yandex_vpc_network.net.id
  ingress {
    protocol       = "TCP"
    port           = 8080
    v4_cidr_blocks = ["${local.nginx_ip}/32"]
  }
}

resource "yandex_vpc_security_group" "clickhouse" {
  name       = "hw2-clickhouse"
  network_id = yandex_vpc_network.net.id
  ingress {
    protocol       = "TCP"
    port           = 8123
    v4_cidr_blocks = [local.private_cidr]
  }
}

resource "yandex_vpc_address" "bastion" {
  external_ipv4_address {
    zone_id = var.zone
  }
}

resource "yandex_compute_instance" "nat" {
  name        = "nat-instance-ubuntu"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }

  scheduling_policy {
    preemptible = true
  }

  lifecycle {
    ignore_changes = [boot_disk[0].initialize_params[0].image_id]
  }

  boot_disk {
    auto_delete = true
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      type     = "network-hdd"
      size     = 15
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.public.id
    ip_address         = local.nat_ip
    nat_ip_address     = yandex_vpc_address.bastion.external_ipv4_address[0].address
    nat                = true
    security_group_ids = [yandex_vpc_security_group.nat.id]
  }

  metadata = merge(local.ssh_metadata, {
    user-data = templatefile("${path.module}/../cloud-init/nat.yaml", {
      public_key   = local.public_key
      private_cidr = local.private_cidr
    })
  })
}

resource "yandex_compute_instance" "nginx" {
  name        = "hw2-lb"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }

  scheduling_policy {
    preemptible = true
  }

  lifecycle {
    ignore_changes = [boot_disk[0].initialize_params[0].image_id]
  }

  boot_disk {
    auto_delete = true
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      type     = "network-hdd"
      size     = 15
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.public.id
    ip_address         = local.nginx_ip
    nat                = true
    security_group_ids = [yandex_vpc_security_group.management.id, yandex_vpc_security_group.nginx.id]
  }

  metadata = local.ssh_metadata
}

resource "yandex_compute_instance" "backend" {
  count       = var.backend_count
  name        = "hw2-app${count.index + 1}"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }

  scheduling_policy {
    preemptible = true
  }

  lifecycle {
    ignore_changes = [boot_disk[0].initialize_params[0].image_id]
  }

  boot_disk {
    auto_delete = true
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      type     = "network-hdd"
      size     = 15
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private.id
    ip_address         = cidrhost(local.private_cidr, 20 + count.index)
    nat                = false
    security_group_ids = [yandex_vpc_security_group.management.id, yandex_vpc_security_group.backend.id]
  }

  metadata = local.ssh_metadata
}

resource "yandex_compute_instance" "clickhouse" {
  name        = "hw2-db"
  platform_id = "standard-v3"
  zone        = var.zone

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }

  scheduling_policy {
    preemptible = true
  }

  lifecycle {
    ignore_changes = [boot_disk[0].initialize_params[0].image_id]
  }

  boot_disk {
    auto_delete = true
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      type     = "network-hdd"
      size     = 15
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private.id
    ip_address         = "10.68.1.10"
    nat                = false
    security_group_ids = [yandex_vpc_security_group.management.id, yandex_vpc_security_group.clickhouse.id]
  }

  metadata = local.ssh_metadata
}
