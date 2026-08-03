variable "environment" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "instance_type" {
  description = "EC2 instance size - deliberately a variable so dev can run cheaper/smaller instances than prod"
  type        = string
  default     = "t3.micro"
}

variable "instance_count" {
  type    = number
  default = 1
}

variable "ami_id" {
  type = string
}
