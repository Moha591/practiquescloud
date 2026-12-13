# =============================================================================
# provider.tf - Configuración de los proveedores AWS y versiones de Terraform
# =============================================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    # Proveedor de AWS Cloud Control, necesario para el bucket S3 (ver main.tf).
    awscc = {
      source  = "hashicorp/awscc"
      version = "~> 1.0"
    }
  }
}

# Proveedor AWS: la región se define con la variable `region`.
# Las credenciales se leen de ~/.aws/credentials (perfil "default").
provider "aws" {
  region = var.region

  # Tags comunes aplicados automáticamente a todos los recursos compatibles.
  default_tags {
    tags = local.common_tags
  }
}

# Proveedor de Cloud Control, usado para crear el bucket S3 sin la llamada a
# GetBucketObjectLockConfiguration que AWS Academy bloquea.
provider "awscc" {
  region = var.region
}
