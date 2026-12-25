variable "cloud_id" {
  description = "ID учебного облака Yandex Cloud"
}

variable "folder_id" {
  description = "ID персонального каталога"
}

variable "zone" {
  description = "Зона доступности (a/d/e)"
  default     = "ru-central1-a"

  validation {
    condition     = contains(["ru-central1-a", "ru-central1-d", "ru-central1-e"], var.zone)
    error_message = "Допустимые зоны: ru-central1-a, ru-central1-d, ru-central1-e."
  }
}

variable "student_prefix" {
  description = "Префикс имён ресурсов"
  default     = "kraev"
}

variable "ssh_public_key_path" {
  description = "Путь к публичному SSH-ключу"
  default     = "~/.ssh/id_ed25519.pub"
}

variable "backend_count" {
  description = "Число бэкендов Logbroker"
  default     = 2

  validation {
    condition     = var.backend_count >= 1 && var.backend_count <= 5
    error_message = "backend_count должен быть от 1 до 5."
  }
}

variable "backend_port" {
  description = "Порт приложения Logbroker на бэкендах"
  default     = 8080
}
