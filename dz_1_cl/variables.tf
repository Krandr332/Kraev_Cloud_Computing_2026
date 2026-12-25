variable "cloud_id" {
  description = "ID учебного облака (Cloud)"
  type        = string
}

variable "folder_id" {
  description = "ID персонального каталога (Folder)"
  type        = string
}

variable "zone" {
  description = "Зона доступности"
  type        = string
  default     = "ru-central1-a"

  validation {
    condition     = contains(["ru-central1-a", "ru-central1-d", "ru-central1-e"], var.zone)
    error_message = "Только зоны a, d, e!"
  }
}

variable "student_prefix" {
  description = "Префикс имён ресурсов (фамилия)"
  type        = string
  default     = "kraev"
}

variable "service_port" {
  description = "Порт приложения (code-server)"
  type        = number
  default     = 8080
}

variable "ssh_public_key_path" {
  description = "Путь к публичному SSH-ключу"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "code_server_password" {
  description = "Пароль code-server — только в terraform.tfvars, не коммитить"
  type        = string
  sensitive   = true
}
