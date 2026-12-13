# =============================================================================
# main.tf - Recursos principales: red, instancias EC2 y bucket S3
# =============================================================================

# -----------------------------------------------------------------------------
# Valores comunes y fuentes de datos
# -----------------------------------------------------------------------------

locals {
  # Tags comunes a todos los recursos (el proveedor los aplica con default_tags).
  common_tags = {
    Project   = var.project_name
    ManagedBy = "Terraform"
    Practica  = "pt-1-5"
  }

  # Si el usuario no indica una AMI, se usa la última Amazon Linux 2023.
  instance_ami = var.instance_ami != "" ? var.instance_ami : data.aws_ami.amazon_linux.id
}

# Información de la cuenta AWS (necesaria para que el nombre del bucket S3 sea único).
data "aws_caller_identity" "current" {}

# Zonas de disponibilidad disponibles en la región configurada.
data "aws_availability_zones" "available" {
  state = "available"
}

# AMI más reciente de Amazon Linux 2023 (x86_64) en la región actual.
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------

# VPC principal del proyecto con el CIDR indicado en `vpc_cidr` (10.0.0.0/16).
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-vpc"
  })
}

# -----------------------------------------------------------------------------
# Subredes públicas (subnet_count unidades)
# -----------------------------------------------------------------------------

# Subredes públicas repartidas entre las zonas de disponibilidad.
# El CIDR de cada subred se calcula automáticamente a partir del CIDR de la VPC.
resource "aws_subnet" "public" {
  count = var.subnet_count

  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = data.aws_availability_zones.available.names[count.index % length(data.aws_availability_zones.available.names)]
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-public-${count.index + 1}"
    Type = "public"
  })
}

# -----------------------------------------------------------------------------
# Subredes privadas (subnet_count unidades)
# -----------------------------------------------------------------------------

# Subredes privadas: sus CIDR empiezan después de los CIDR públicos.
resource "aws_subnet" "private" {
  count = var.subnet_count

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, var.subnet_count + count.index)
  availability_zone = data.aws_availability_zones.available.names[count.index % length(data.aws_availability_zones.available.names)]

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-private-${count.index + 1}"
    Type = "private"
  })
}

# -----------------------------------------------------------------------------
# Internet Gateway y tablas de rutas
# -----------------------------------------------------------------------------

# Internet Gateway que conecta la VPC con Internet.
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-igw"
  })
}

# Tabla de rutas para las subredes públicas.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  # Todo el tráfico sale hacia Internet a través del IGW.
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-public-rt"
  })
}

# Asociación de cada subred pública con la tabla de rutas pública.
resource "aws_route_table_association" "public" {
  count = var.subnet_count

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Tabla de rutas para las subredes privadas.
# No tiene ruta por defecto a Internet: para darles salida haría falta un
# NAT Gateway (no se incluye para evitar costes adicionales en esta práctica).
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-private-rt"
  })
}

# Asociación de cada subred privada con la tabla de rutas privada.
resource "aws_route_table_association" "private" {
  count = var.subnet_count

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# -----------------------------------------------------------------------------
# Security Group
# -----------------------------------------------------------------------------

# Security Group común para las instancias públicas y privadas.
resource "aws_security_group" "web" {
  name        = "${var.project_name}-sg"
  description = "Security Group del proyecto ${var.project_name}"
  vpc_id      = aws_vpc.main.id

  # HTTP abierto a cualquier IP.
  ingress {
    description = "HTTP desde cualquier IP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # SSH solo desde el bloque CIDR indicado en `my_ip` (instituto o casa).
  ingress {
    description = "SSH solo desde my_ip"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  # ICMP (ping) solo desde dentro de la VPC.
  ingress {
    description = "ICMP solo desde dentro de la VPC"
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = [var.vpc_cidr]
  }

  # IMPORTANTE: requisito de la práctica. Esta regla permite TODO el tráfico
  # desde cualquier IP y, por tanto, hace redundantes las reglas anteriores
  # desde el punto de vista de la seguridad. En un entorno real no se debería
  # añadir una regla tan permisiva.
  ingress {
    description = "Permitir todo el trafico a cualquier IP (requisito de la practica)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Salida libre hacia cualquier destino.
  egress {
    description = "Salida libre"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-sg"
  })
}

# -----------------------------------------------------------------------------
# Instancias EC2 públicas
# -----------------------------------------------------------------------------

# Instancias públicas: `instance_count` instancias repartidas entre las subredes públicas.
resource "aws_instance" "public" {
  count = var.instance_count

  ami                         = local.instance_ami
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public[count.index % var.subnet_count].id
  vpc_security_group_ids      = [aws_security_group.web.id]
  associate_public_ip_address = true

  # Pequeña página web para comprobar que la instancia es accesible por HTTP.
  user_data = <<-EOF
    #!/bin/bash
    dnf install -y httpd
    systemctl enable --now httpd
    echo "<h1>Hola desde $(hostname -f)</h1>" > /var/www/html/index.html
  EOF

  # Es necesario que el IGW y las rutas públicas existan antes de crear las instancias.
  depends_on = [
    aws_internet_gateway.igw,
    aws_route_table_association.public,
  ]

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-public-${count.index + 1}"
    Type = "public"
  })
}

# -----------------------------------------------------------------------------
# Instancias EC2 privadas
# -----------------------------------------------------------------------------

# Instancias privadas: `instance_count` instancias repartidas entre las subredes privadas.
resource "aws_instance" "private" {
  count = var.instance_count

  ami                    = local.instance_ami
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private[count.index % var.subnet_count].id
  vpc_security_group_ids = [aws_security_group.web.id]

  # No se asigna IP pública (por defecto ya es false, pero lo dejamos explícito).
  associate_public_ip_address = false

  depends_on = [
    aws_route_table_association.private,
  ]

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-private-${count.index + 1}"
    Type = "private"
  })
}

# -----------------------------------------------------------------------------
# Bucket S3 condicional
# -----------------------------------------------------------------------------

# El bucket solo se crea si `create_s3_bucket` es true (count 0 o 1).
# Se usa awscc_s3_bucket (AWS Cloud Control) porque en AWS Academy el recurso
# aws_s3_bucket falla: al leer el bucket llama a GetBucketObjectLockConfiguration,
# una acción denegada por la política SCP de la cuenta de estudiante.
# El resultado es un bucket S3 real, gestionado igualmente por Terraform.
resource "awscc_s3_bucket" "this" {
  count = var.create_s3_bucket ? 1 : 0

  bucket_name = "${var.project_name}-${data.aws_caller_identity.current.account_id}-${var.region}"

  tags = [
    for key, value in merge(local.common_tags, { Name = "${var.project_name}-bucket" }) : {
      key   = key
      value = value
    }
  ]
}
