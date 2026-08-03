# ------------------------------------------------------------------
# Reusable "application" module - a security group + N EC2 instances.
# The same module is stamped out per environment via the environments/
# directory, with environment-specific sizing/counts passed in as
# variables. This is the core "factory" pattern: one source of truth
# for HOW an app tier is built, reused everywhere it's deployed.
# ------------------------------------------------------------------

resource "aws_security_group" "app" {
  name        = "${var.environment}-app-sg"
  description = "Allows inbound HTTP from the internet (demo purposes - front this with an ALB in real use)"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Environment = var.environment }
}

resource "aws_instance" "app" {
  count                  = var.instance_count
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.public_subnet_ids[count.index % length(var.public_subnet_ids)]
  vpc_security_group_ids = [aws_security_group.app.id]

  tags = {
    Name        = "${var.environment}-app-${count.index + 1}"
    Environment = var.environment
    ManagedBy   = "terraform-infra-factory"
  }
}
