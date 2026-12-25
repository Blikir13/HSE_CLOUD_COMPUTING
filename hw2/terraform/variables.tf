variable "cloud_id" { type = string }

variable "folder_id" { type = string }

variable "admin_cidr" {
  type = string
  validation {
    condition     = var.admin_cidr == "0.0.0.0/0" || (can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32"))
    error_message = "Для SSH на бастион укажите IPv4 с маской /32 или 0.0.0.0/0 для доступа со всех IPv4."
  }
}

variable "zone" {
  type    = string
  default = "ru-central1-a"
  validation {
    condition     = contains(["ru-central1-a", "ru-central1-d"], var.zone)
    error_message = "Допустимы зоны a и d."
  }
}

variable "backend_count" {
  type    = number
  default = 2
  validation {
    condition     = floor(var.backend_count) == var.backend_count && var.backend_count >= 2 && var.backend_count <= 230
    error_message = "Число бэкендов от 2 до 230 в пределах подсети."
  }
}

variable "ssh_key" {
  type    = string
  default = "~/.ssh/yc_hw1"
}
