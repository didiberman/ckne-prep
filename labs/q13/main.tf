# Q13 - externalTrafficPolicy Local + ClientIP affinity
# Usage: ../lab up q13   (or: terraform init && terraform apply)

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
  question      = "q13"
  hostname      = "ckne8532"
  workers       = 1
  terminal      = true
  location      = var.location
  server_type   = var.server_type
  allowed_cidrs = var.allowed_cidrs
}

output "lab" {
  value = module.lab
}
