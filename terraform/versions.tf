terraform {
  required_version = ">= 1.5"

  required_providers {
    yandex = {
      source  = "registry.terraform.io/yandex-cloud/yandex"
      version = "~> 0.140"
    }
  }
}

