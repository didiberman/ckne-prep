variable "question" {
  description = "Question id, e.g. q05. Must match the labs/<question> directory."
  type        = string
  validation {
    condition     = can(regex("^[qa][0-9]{2}$", var.question))
    error_message = "question must look like q01..q20 (simulator) or a01..a09 (Isovalent tasks)."
  }
}

variable "hostname" {
  description = "Hostname of the control-plane node as used in the simulator (e.g. ckne8532)."
  type        = string
}

variable "workers" {
  description = "Number of worker nodes (named <hostname>-node1, -node2, ...)."
  type        = number
  default     = 0
}

variable "worker_names" {
  description = "Optional worker hostnames (default <hostname>-node1, -node2, ...)."
  type        = list(string)
  default     = []
}

variable "host_aliases" {
  description = "Extra /etc/hosts names for the control-plane node (e.g. the exam's ssh target)."
  type        = list(string)
  default     = []
}

variable "terminal" {
  description = "Create an extra 'main terminal' VM outside the cluster (192.168.100.10)."
  type        = bool
  default     = false
}

variable "alias_ips" {
  description = "Secondary private IPs routed to (and configured on enp0s8 of) the control-plane node."
  type        = list(string)
  default     = []
}

variable "server_type" {
  description = "Hetzner server type for cluster nodes."
  type        = string
  default     = "cx33"
}

variable "terminal_server_type" {
  description = "Hetzner server type for the terminal VM."
  type        = string
  default     = "cx23"
}

variable "location" {
  description = "Hetzner location."
  type        = string
  default     = "hel1"
}

variable "network_zone" {
  description = "Hetzner network zone matching the location."
  type        = string
  default     = "eu-central"
}

variable "image" {
  description = "OS image."
  type        = string
  default     = "ubuntu-24.04"
}

variable "allowed_cidrs" {
  description = "Source CIDRs allowed to reach SSH and NodePorts (the ./lab script passes your current public IP)."
  type        = list(string)
  default     = ["0.0.0.0/0", "::/0"]
}

variable "extra_ssh_keys" {
  description = "Additional public keys allowed to SSH as root on every node (e.g. your GitHub keys)."
  type        = list(string)
  default     = []
}

variable "expires_at" {
  description = "Unix time after which the reaper workflow may destroy this lab (0 = never). Stored as a server label."
  type        = number
  default     = 0
}
