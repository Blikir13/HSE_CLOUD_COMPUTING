terraform {
  required_version = ">= 1.5"

  required_providers {
    local = {
      source  = "registry.terraform.io/hashicorp/local"
      version = "~> 2.5"
    }
    yandex = {
      source  = "registry.terraform.io/yandex-cloud/yandex"
      version = "~> 0.140"
    }
  }
}
