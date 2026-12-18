variable "folder_id" { type = string }
variable "cloud_id" { type = string }
variable "client_cidr" {
  type = string
  validation {
    condition     = can(cidrnetmask(var.client_cidr)) && endswith(var.client_cidr, "/32")
    error_message = "Укажите свой внешний IPv4 с маской /32."
  }
}
variable "ssh_public_key" { type = string }

variable "zone" {
  type    = string
  default = "ru-central1-a"
  validation {
    condition     = contains(["ru-central1-a", "ru-central1-d", "ru-central1-e"], var.zone)
    error_message = "Выбери ru-central1-a, ru-central1-d или ru-central1-e."
  }
}

variable "student_prefix" {
  type    = string
  default = "hw1-tf"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,56}[a-z0-9]$", var.student_prefix))
    error_message = "Префикс должен содержать 2–58 символов, начинаться со строчной латинской буквы и заканчиваться буквой или цифрой. Внутри допустимы также дефисы."
  }
}
