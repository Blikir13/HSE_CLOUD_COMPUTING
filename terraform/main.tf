provider "yandex" {
  cloud_id  = var.cloud_id
  folder_id = var.folder_id
  zone      = var.zone
}

data "yandex_compute_image" "ubuntu" {
  family    = "ubuntu-2404-lts"
  folder_id = "standard-images"
}

resource "yandex_vpc_network" "lab" {
  name = var.student_prefix
}

resource "yandex_vpc_subnet" "lab" {
  name           = "${var.student_prefix}-sub"
  zone           = var.zone
  network_id     = yandex_vpc_network.lab.id
  v4_cidr_blocks = ["10.67.0.0/24"]
}

resource "yandex_vpc_security_group" "lab" {
  name       = "${var.student_prefix}-sg"
  network_id = yandex_vpc_network.lab.id
  dynamic "ingress" {
    for_each = [22, 8080]
    content {
      protocol       = "TCP"
      port           = ingress.value
      v4_cidr_blocks = [var.client_cidr]
    }
  }
  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_compute_instance" "lab" {
  name        = "${var.student_prefix}-vm"
  platform_id = "standard-v3"
  zone        = var.zone
  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }
  scheduling_policy { preemptible = true }
  boot_disk {
    auto_delete = true
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      type     = "network-hdd"
      size     = 15
    }
  }
  network_interface {
    subnet_id          = yandex_vpc_subnet.lab.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.lab.id]
  }
  metadata = {
    user-data = templatefile("${path.module}/cloud-init.yaml", {
      ssh_public_key = trimspace(var.ssh_public_key)
      installer      = chomp(file("${path.module}/install.sh"))
    })
  }
}
