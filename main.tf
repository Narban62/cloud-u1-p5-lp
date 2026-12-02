#Terraforn no solo sirve para aprovsioner recurso de los vendors de nube
#configuracion del provedor
provider "aws" {
  region = var.region #region donde se desplegaran los recursos
}


# 2. Security Group para las INSTANCIAS EC2
resource "aws_security_group" "mi-sg-instancias-14" {
  name        = "mi-sg-instancias-terraform-14"
  description = "Security group para instancias EC2 con acceso a EFS"
  vpc_id      = "vpc-00344cfd6c2e4f068"
}

# 3. Security Group exclusivo para el EFS
resource "aws_security_group" "mi-sg-efs-14" {
  name        = "mi-sg-efs-terraform-14"
  description = "Permite trafico NFS desde las instancias EC2"
  vpc_id      = "vpc-00344cfd6c2e4f068"
}

#Reglas SG Instancias
#Entrada SSH
resource "aws_vpc_security_group_ingress_rule" "ingress_ssh_instancias" {
  security_group_id = aws_security_group.mi-sg-instancias-14.id
  ip_protocol = "tcp"
  from_port = 22
  to_port = 22
  cidr_ipv4 = "0.0.0.0/0"
}
 #Salida a EFS 2049
 resource "aws_vpc_security_group_egress_rule" "egress_instancias_efs" {
  security_group_id = aws_security_group.mi-sg-instancias-14.id
  ip_protocol = "tcp"
  from_port = 2049
  to_port = 2049
  #Destino
  referenced_security_group_id = aws_security_group.mi-sg-efs-14.id
 }
 #Salida a All trafic
resource "aws_vpc_security_group_egress_rule" "egress_internet" {
  security_group_id = aws_security_group.mi-sg-instancias-14.id
  ip_protocol = "-1"
  #Destino
  cidr_ipv4 = "0.0.0.0/0"
}

 #Reglas SG EFS
#Entrada a EFS 2049
 resource "aws_vpc_security_group_ingress_rule" "ingress_efs" {
  security_group_id = aws_security_group.mi-sg-efs-14.id
  ip_protocol = "tcp"
  from_port = 2049
  to_port = 2049
  #Origen
  referenced_security_group_id = aws_security_group.mi-sg-instancias-14.id
 }
# 4. Creación del sistema de archivos EFS
resource "aws_efs_file_system" "mi_efs" {
  creation_token = "efs-terraform-14"
  encrypted      = true

  tags = {
    Name = "EFS-Compartido-14"
  }
}

# 4.1 Mount Targets (puntos de montaje en las subredes de tu VPC)
resource "aws_efs_mount_target" "efs_mt_a" {
  file_system_id  = aws_efs_file_system.mi_efs.id
  subnet_id       = var.subnet_ids[0]
  security_groups = [aws_security_group.mi-sg-efs-14.id]
}

resource "aws_efs_mount_target" "efs_mt_b" {
  file_system_id  = aws_efs_file_system.mi_efs.id
  subnet_id       = var.subnet_ids[1]
  security_groups = [aws_security_group.mi-sg-efs-14.id]
}

# 5. Instancias EC2 con montaje automático de EFS al iniciar
resource "aws_instance" "mi_instancia_efs" {
  count                  = 2
  ami                    = var.ami_id
  instance_type          = var.instance_type
  key_name               = var.key_name
  subnet_id              = var.subnet_ids[count.index % length(var.subnet_ids)]
  vpc_security_group_ids = [aws_security_group.mi-sg-instancias-14.id]

  depends_on = [
    aws_efs_mount_target.efs_mt_a,
    aws_efs_mount_target.efs_mt_b
  ]

  tags = {
    Name = "Mi instancia EFS - ${count.index + 1}"
  }
}
