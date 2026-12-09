# Configuración del proveedor AWS
provider "aws" {
  region = var.region
}

# 1. Security Group para las instancias EC2
resource "aws_security_group" "mi-sg-ec2" {
  name        = "mi-sg-ec2-terraform"
  description = "Security group para instancias EC2 con ELB"
  vpc_id      = "vpc-00344cfd6c2e4f068"
}

# 2. Security Group exclusivo para el ALB
resource "aws_security_group" "mi-sg-elb" {
  name        = "mi-sg-elb-terraform"
  description = "Security group para ELB"
  vpc_id      = "vpc-00344cfd6c2e4f068"
}

# Reglas de entrada y salida del Security Group de EC2
resource "aws_vpc_security_group_ingress_rule" "http_ingress_ec2" {
  security_group_id            = aws_security_group.mi-sg-ec2.id
  referenced_security_group_id = aws_security_group.mi-sg-elb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_egress_rule" "internet_egress_ec2" {
  security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# Reglas de entrada y salida del Security Group del ALB
resource "aws_vpc_security_group_ingress_rule" "http_ingress_elb" {
  security_group_id = aws_security_group.mi-sg-elb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "http_egress_elb" {
  security_group_id            = aws_security_group.mi-sg-elb.id
  referenced_security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

# 3. Instancias EC2
resource "aws_instance" "mi-instancia-ec2" {
  count                         = 3
  ami                           = var.ami_id
  instance_type                 = var.instance_type
  key_name                      = var.key_name
  vpc_security_group_ids        = [aws_security_group.mi-sg-ec2.id]
  associate_public_ip_address   = true
  user_data_replace_on_change   = true

  tags = {
    Name = "Mi instancia ELB - ${count.index + 1}"
  }

  user_data = <<-EOF
    #!/bin/bash
    set -euxo pipefail

    dnf install -y httpd
    systemctl enable --now httpd

    IP=$(hostname -I | xargs)
    USUARIO=$(whoami)
    HOSTNAME=$(hostname)
    FECHA=$(date)

    cat > /var/www/html/index.html <<HTML
    <!DOCTYPE html>
    <html lang="es">
    <head>
      <meta charset="UTF-8">
      <title>Mi primera instancia EC2</title>
    </head>
    <body>
      <h1>Bienvenidos a AWS</h1>
      <p>IP: $IP</p>
      <p>Usuario: $USUARIO</p>
      <p>Hostname: $HOSTNAME</p>
      <p>Fecha: $FECHA</p>
    </body>
    </html>
    HTML

    systemctl restart httpd
  EOF
}

# 4. Application Load Balancer
resource "aws_lb" "mi-alb" {
  name               = "mi-alb-terraform"
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"
  security_groups    = [aws_security_group.mi-sg-elb.id]
  subnets            = var.subnet_ids
}

# 5. Target Group
resource "aws_lb_target_group" "mi-target-group" {
  name                         = "mi-target-group-terraform"
  port                         = 80
  protocol                     = "HTTP"
  protocol_version             = "HTTP1"
  target_type                  = "instance"
  vpc_id                       = "vpc-00344cfd6c2e4f068"
  load_balancing_algorithm_type = "round_robin"

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = "traffic-port"
    path                = "/"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 3
    unhealthy_threshold = 3
    matcher             = "200"
  }

  tags = {
    Name = "mi-target-group-terraform"
  }
}

# 6. Asociar instancias al Target Group
resource "aws_lb_target_group_attachment" "mi-target-group-attachment" {
  count            = length(aws_instance.mi-instancia-ec2)
  target_group_arn = aws_lb_target_group.mi-target-group.arn
  target_id        = aws_instance.mi-instancia-ec2[count.index].id
  port             = 80
}

# 7. Listener HTTP en puerto 80
resource "aws_lb_listener" "mi-listener" {
  load_balancer_arn = aws_lb.mi-alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.mi-target-group.arn
  }
}