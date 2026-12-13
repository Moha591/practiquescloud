# =============================================================================
# outputs.tf - Valores de salida del proyecto
# =============================================================================

# IDs de las instancias públicas.
output "public_instance_ids" {
  description = "IDs de las instancias EC2 públicas."
  value       = aws_instance.public[*].id
}

# IPs públicas de las instancias públicas.
output "public_instance_public_ips" {
  description = "IPs públicas de las instancias EC2 públicas."
  value       = aws_instance.public[*].public_ip
}

# IPs privadas de las instancias públicas.
output "public_instance_private_ips" {
  description = "IPs privadas de las instancias EC2 públicas."
  value       = aws_instance.public[*].private_ip
}

# IDs de las instancias privadas.
output "private_instance_ids" {
  description = "IDs de las instancias EC2 privadas."
  value       = aws_instance.private[*].id
}

# IPs privadas de las instancias privadas (no tienen IP pública).
output "private_instance_private_ips" {
  description = "IPs privadas de las instancias EC2 privadas."
  value       = aws_instance.private[*].private_ip
}

# Resumen de cada instancia con sus datos principales.
output "instances" {
  description = "Resumen de todas las instancias creadas (públicas y privadas)."
  value = {
    public = [
      for i in aws_instance.public : {
        id         = i.id
        public_ip  = i.public_ip
        private_ip = i.private_ip
        subnet_id  = i.subnet_id
      }
    ]
    private = [
      for i in aws_instance.private : {
        id         = i.id
        private_ip = i.private_ip
        subnet_id  = i.subnet_id
      }
    ]
  }
}

# Nombre del bucket S3, solo si se ha creado.
output "s3_bucket_name" {
  description = "Nombre del bucket S3 creado, o mensaje si no se ha creado."
  value       = var.create_s3_bucket ? awscc_s3_bucket.this[0].bucket_name : "No se ha creado ningún bucket S3 (create_s3_bucket = false)"
}
