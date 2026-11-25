# Q16 - NetworkPolicy for a team CoreDNS
# Usage: ../lab up q16   (or: terraform init && terraform apply)

variable "location" {
  type    = string
  default = "hel1"
}

variable "server_type" {
  type    = string
  default = "cx33"
}

variable "allowed_cidrs" {
  type    = list(string)
  default = ["0.0.0.0/0", "::/0"]
}

module "lab" {
  source        = "../terraform/modules/lab"
  question      = "q16"
  hostname      = "ckne5291"
  location      = var.location
  server_type   = var.server_type
  allowed_cidrs = var.allowed_cidrs
}

output "lab" {
  value = module.lab
}
