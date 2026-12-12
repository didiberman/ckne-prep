# Isovalent task A-02 - Repair a Service (targetPort)
# Usage: ../lab up a02   (or: terraform init && terraform apply)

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

variable "extra_ssh_keys" {
  type    = list(string)
  default = []
}

variable "expires_at" {
  type    = number
  default = 0
}

module "lab" {
  source         = "../terraform/modules/lab"
  question       = "a02"
  hostname       = "ckne-taska-02"
  host_aliases   = ["ckne-taskA-02"]
  location       = var.location
  server_type    = var.server_type
  allowed_cidrs  = var.allowed_cidrs
  extra_ssh_keys = var.extra_ssh_keys
  expires_at     = var.expires_at
}

output "lab" {
  value     = module.lab
  sensitive = true
}
