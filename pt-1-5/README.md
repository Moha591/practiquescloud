# Práctica Terraform 1-5 — VPC, EC2 y S3 en AWS

Despliegue de una infraestructura básica en AWS con Terraform: una VPC con
subredes públicas y privadas, instancias EC2, un Security Group y un bucket S3
opcional.

## Estructura del proyecto

```
pt-1-5/
├── assets/          # Diagramas y capturas (opcional)
├── README.md        # Este archivo
├── main.tf          # VPC, subredes, IGW, rutas, SG, EC2 y S3
├── variables.tf     # Variables de entrada
├── outputs.tf       # Valores de salida
├── provider.tf      # Configuración del proveedor AWS
└── .gitignore       # Excluye estado y credenciales del repositorio
```

## Diagrama de la infraestructura

```
                            Internet
                               │
                        ┌──────┴──────┐
                        │     IGW     │
                        └──────┬──────┘
                               │
        ┌──────────────────────┴──────────────────────┐
        │                     VPC                     │
        │                 10.0.0.0/16                │
        │                                             │
        │  Subred pública 1      Subred pública 2     │
        │  10.0.0.0/24           10.0.1.0/24          │
        │  ┌───────────┐         ┌───────────┐        │
        │  │ 2× EC2    │         │ 1× EC2    │        │
        │  │ públicas  │         │ pública   │        │
        │  └───────────┘         └───────────┘        │
        │                                             │
        │  Subred privada 1      Subred privada 2     │
        │  10.0.2.0/24           10.0.3.0/24          │
        │  ┌───────────┐         ┌───────────┐        │
        │  │ 2× EC2    │         │ 1× EC2    │        │
        │  │ privadas  │         │ privada   │        │
        │  └───────────┘         └───────────┘        │
        └─────────────────────────────────────────────┘
```

Con los valores por defecto (`instance_count = 3`, `subnet_count = 2`) se crean
**6 máquinas**: 3 públicas y 3 privadas, repartidas entre las 2 subredes de cada
tipo.

## Requisitos previos

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.5
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) configurada
- Credenciales de AWS con permisos para crear VPC, EC2 y S3

Comprueba las credenciales:

```bash
aws sts get-caller-identity
```

## Variables

| Variable           | Descripción                                                              | Valor por defecto |
| ------------------ | ------------------------------------------------------------------------ | ----------------- |
| `region`           | Región de AWS donde se despliega todo                                    | `us-east-1`       |
| `project_name`     | Nombre del proyecto (prefijo y tag)                                      | `pt-1-5`          |
| `instance_count`   | Número de instancias de cada tipo (públicas y privadas), repartidas entre las subredes | `3` |
| `subnet_count`     | Número de subredes de cada tipo (1–8)                                    | `2`               |
| `instance_type`    | Tipo de instancia EC2                                                    | `t3.micro`        |
| `instance_ami`     | ID de la AMI. Vacío = última Amazon Linux 2023 de la región              | `""`              |
| `create_s3_bucket` | Si es `true`, crea el bucket S3                                          | `true`            |
| `vpc_cidr`         | CIDR de la VPC (`10.0.0.0/16` = máscara `255.255.0.0`)                   | `10.0.0.0/16`     |
| `my_ip`            | CIDR desde el que se permite SSH. Por defecto, cualquier IP (`0.0.0.0/0`) | `0.0.0.0/0`       |

### Ejemplo de `terraform.tfvars`

```hcl
region           = "us-east-1"
project_name     = "pt-1-5"
my_ip            = "203.0.113.10/32" # cámbialo por tu IP pública
create_s3_bucket = true
# instance_count = 3               # 3 públicas + 3 privadas -> 6 EC2
# subnet_count   = 2               # 2 públicas + 2 privadas
```

> **Consejo:** para saber tu IP pública ejecuta
> `curl -s https://checkip.amazonaws.com` y añade `/32`.

## Pasos para desplegar

1. **Inicializar Terraform** (descarga el proveedor de AWS):

   ```bash
   terraform init
   ```

2. **Revisar el plan** (qué se creará, sin crear nada):

   ```bash
   terraform plan
   ```

3. **Aplicar la configuración**:

   ```bash
   terraform apply
   ```

   Escribe `yes` cuando lo pida.

4. **Consultar los outputs**:

   ```bash
   terraform output
   ```

5. **Destruir toda la infraestructura** al terminar (para evitar costes):

   ```bash
   terraform destroy
   ```

## ¿Qué se crea?

### Red

- **VPC** (`10.0.0.0/16`) con DNS habilitado.
- `subnet_count` **subredes públicas** (`10.0.0.0/24`, `10.0.1.0/24`, ...),
  con asignación automática de IP pública.
- `subnet_count` **subredes privadas** (`10.0.2.0/24`, `10.0.3.0/24`, ...),
  sin acceso directo a Internet.
- **Internet Gateway** asociado a las subredes públicas mediante una tabla de
  rutas.
- Tabla de rutas privada sin ruta por defecto (no hay NAT Gateway para evitar
  costes).

![VPC](assets/vpc.png)

![Subredes](assets/subnet.png)

![Tabla de rutas pública](assets/routeTable-publica.png)

![Tabla de rutas privada](assets/routeTable-privada.png)

### Seguridad

Security Group con estas reglas de entrada:

| Puerto / Protocolo | Origen         | Motivo                                    |
| ------------------ | -------------- | ----------------------------------------- |
| 80/TCP (HTTP)      | `0.0.0.0/0`    | Acceso web desde cualquier lugar          |
| 22/TCP (SSH)       | `var.my_ip`    | Acceso SSH solo desde tu red              |
| ICMP               | `var.vpc_cidr` | Ping solo desde dentro de la VPC          |
| Todos los puertos  | `0.0.0.0/0`    | Requisito de la práctica (muy permisivo)  |

Salida: todo el tráfico permitido.

![Reglas del Security Group](assets/securityGroup.png)

> ⚠️ La regla "todos los puertos desde cualquier IP" es un requisito del
> enunciado, pero anula el resto de restricciones. En un entorno real no debería
> utilizarse.

### Instancias EC2

- `instance_count` instancias **públicas**, distribuidas entre las subredes
  públicas, con IP pública y un pequeño servidor Apache con una página de prueba.
- `instance_count` instancias **privadas**, distribuidas entre las subredes
  privadas, sin IP pública.

![Instancias EC2](assets/instancia.png)

### Bucket S3 (condicional)

- Se crea solo si `create_s3_bucket = true`.
- El nombre es `<project_name>-<account_id>-<region>` para garantizar que sea
  único.
- Se gestiona con `awscc_s3_bucket` (AWS Cloud Control) en lugar de
  `aws_s3_bucket`: en AWS Academy, el recurso clásico falla porque su lectura
  requiere `s3:GetBucketObjectLockConfiguration`, una acción denegada por la
  política SCP de la cuenta de estudiante. El bucket resultante es un bucket S3
  normal.
- Si le subes objetos, vacíalo antes de ejecutar `terraform destroy`.

![Bucket S3](assets/s3.png)

## Outputs

| Output                         | Descripción                                       |
| ------------------------------ | ------------------------------------------------- |
| `public_instance_ids`          | IDs de las instancias públicas                    |
| `public_instance_public_ips`   | IPs públicas de las instancias públicas           |
| `public_instance_private_ips`  | IPs privadas de las instancias públicas           |
| `private_instance_ids`         | IDs de las instancias privadas                    |
| `private_instance_private_ips` | IPs privadas de las instancias privadas           |
| `instances`                    | Resumen completo de todas las instancias          |
| `s3_bucket_name`               | Nombre del bucket S3 (o mensaje si no se creó)    |

## Cómo probarlo

- **HTTP:** abre `http://<IP_PUBLICA>` en el navegador; deberías ver el mensaje
  `Hola desde ...`.
- **SSH:** `ssh ec2-user@<IP_PUBLICA>` (solo funciona si tu IP está dentro de
  `my_ip`).
- **Ping desde dentro de la VPC:** desde una instancia pública hacia una privada:
  `ping <IP_PRIVADA>`.

## Limitaciones conocidas

- Las instancias privadas no tienen salida a Internet porque no hay NAT Gateway.
  Para acceder a ellas por SSH haría falta un **bastion host** (una instancia
  pública) o **AWS Systems Manager Session Manager**.
- Las credenciales de AWS nunca deben subirse al repositorio. Usa
  `~/.aws/credentials`, variables de entorno o un rol de IAM.
- El archivo `terraform.tfstate` puede contener información sensible: no lo subas
  al repositorio (ya está incluido en `.gitignore`).

## Limpieza

```bash
terraform destroy
```

Comprueba en la consola de AWS que no quede ningún recurso abierto
(especialmente el bucket S3 y las instancias EC2).
