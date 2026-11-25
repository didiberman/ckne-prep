output "question" {
  value = var.question
}

output "hostname" {
  value = var.hostname
}

output "cp_ip" {
  description = "Public IPv4 of the control-plane node (ssh root@<ip>)."
  value       = hcloud_server.cp.ipv4_address
}

output "worker_ips" {
  value = { for i, w in local.workers : w.name => hcloud_server.worker[i].ipv4_address }
}

output "terminal_ip" {
  value = var.terminal ? hcloud_server.terminal[0].ipv4_address : null
}

output "ssh_key_path" {
  value = local_sensitive_file.ssh_key.filename
}

output "ssh_command" {
  value = "ssh -i ${local_sensitive_file.ssh_key.filename} root@${hcloud_server.cp.ipv4_address}"
}

output "ssh_private_key" {
  description = "Generated lab key (lets ./lab ssh work for labs created elsewhere, e.g. in GitHub Actions)."
  value       = tls_private_key.ssh.private_key_openssh
  sensitive   = true
}

output "expires_at" {
  value = var.expires_at
}
