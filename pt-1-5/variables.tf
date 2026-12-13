# =============================================================================
# variables.tf - Variables de entrada del proyecto
# =============================================================================

variable "region" {
  description = "Región de AWS donde se desplegarán todos los recursos."
  type        = string
  default     = "us-west-2"
}

variable "project_name" {
  description = "Nombre del proyecto. Se usa como prefijo en los nombres y como tag."
  type        = string
  default     = "pt-1-5"
}

variable "instance_count" {
  description = "Número de instancias EC2 de cada tipo (públicas y privadas), repartidas entre las subredes. Por defecto 3 + 3 = 6 máquinas."
  type        = number
  default     = 3

  validation {
    condition     = var.instance_count >= 1
    error_message = "instance_count debe ser como mínimo 1."
  }
}

variable "subnet_count" {
  description = "Número de subredes de cada tipo (públicas y privadas)."
  type        = number
  default     = 2

  validation {
    condition     = var.subnet_count > 0 && var.subnet_count <= 8
    error_message = "subnet_count debe estar entre 1 y 8."
  }
}

variable "instance_type" {
  description = "Tipo de instancia EC2."
  type        = string
  default     = "t3.micro"
}

variable "instance_ami" {
  description = "ID de la AMI (imagen de AWS) para las instancias. Si se deja vacío, se usa la última Amazon Linux 2023 de la región."
  type        = string
  default     = ""

  validation {
    condition     = var.instance_ami == "" || can(regex("^ami-[0-9a-f]{8,17}$", var.instance_ami))
    error_message = "instance_ami debe estar vacío o tener el formato ami-xxxxxxxxxxxxxxxxx."
  }
}

variable "create_s3_bucket" {
  description = "Si es true, se crea el bucket S3 del proyecto; si es false, no se crea ninguno."
  type        = bool
  default     = true
}

variable "vpc_cidr" {
  description = "Bloque CIDR de la VPC (10.0.0.0/16 = máscara 255.255.0.0)."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr debe ser un bloque CIDR válido, por ejemplo 10.0.0.0/16."
  }
}

variable "my_ip" {
  description = "Bloque CIDR desde el que se permite la conexión SSH (IP del instituto o de casa, p. ej. 203.0.113.10/32). Por defecto, cualquier IP."
  type        = string
  default     = "0.0.0.0/0"

  validation {
    condition     = can(cidrhost(var.my_ip, 0))
    error_message = "my_ip debe ser un bloque CIDR válido, por ejemplo 203.0.113.10/32."
  }
}
