terraform {
  required_version = ">= 1.6"
  required_providers {
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.70"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }
}

locals {
  labs_dir   = abspath("${path.module}/../../..")
  common_dir = "${local.labs_dir}/common"
  q_dir      = "${local.labs_dir}/${var.question}"
  name       = "ckne-${var.question}-${random_id.suffix.hex}"
  labels     = { "ckne-lab" = var.question, "ckne-expires" = tostring(var.expires_at) }
  cp_ip      = "192.168.100.31"

  workers = [for i in range(var.workers) : {
    name = length(var.worker_names) > i ? var.worker_names[i] : "${var.hostname}-node${i + 1}"
    ip   = "192.168.100.${32 + i}"
  }]

  # Everything the VM needs is uploaded as a zip: common/ + this question's setup,
  # files/, grader and reference solution, plus the question text (questions/qNN-*.md).
  # The VM shows the task on login and keeps the spoilers in /root/ckne/.
  q_files = sort(concat(
    tolist(fileset(local.q_dir, "{setup.sh,pre-cilium.sh,lab.env,cilium-values.yaml,verify.sh,solution.sh}")),
    tolist(fileset(local.q_dir, "files/**")),
  ))
  questions_dir = "${local.labs_dir}/../questions"
  question_md   = one(fileset(local.questions_dir, "**/${var.question}-*.md"))

  common_files = [for f in fileset(local.common_dir, "**") : f if !strcontains(f, "__pycache__")]

  content_hash = sha1(join("", concat(
    [for f in local.common_files : filesha1("${local.common_dir}/${f}")],
    [for f in local.q_files : filesha1("${local.q_dir}/${f}")],
    [filesha1("${local.questions_dir}/${local.question_md}")],
  )))

  env_common = {
    LAB           = var.question
    CP_NAME       = var.hostname
    CP_IP         = local.cp_ip
    WORKERS       = var.workers
    WORKER_NAMES  = join(" ", [for w in local.workers : w.name])
    HOST_ALIASES  = join(" ", var.host_aliases)
    TERMINAL      = var.terminal ? 1 : 0
    KUBEADM_TOKEN = "${random_string.token_id.result}.${random_string.token_secret.result}"
  }
}

resource "random_id" "suffix" {
  byte_length = 3
}

resource "random_string" "token_id" {
  length  = 6
  upper   = false
  special = false
}

resource "random_string" "token_secret" {
  length  = 16
  upper   = false
  special = false
}

resource "tls_private_key" "ssh" {
  algorithm = "ED25519"
}

resource "local_sensitive_file" "ssh_key" {
  filename        = "${local.q_dir}/.lab/id_ed25519"
  content         = tls_private_key.ssh.private_key_openssh
  file_permission = "0600"
}

resource "hcloud_ssh_key" "lab" {
  name       = local.name
  public_key = tls_private_key.ssh.public_key_openssh
  labels     = local.labels
}

resource "hcloud_network" "lab" {
  name     = local.name
  ip_range = "192.168.100.0/24"
  labels   = local.labels
}

resource "hcloud_network_subnet" "lab" {
  network_id   = hcloud_network.lab.id
  type         = "cloud"
  network_zone = var.network_zone
  ip_range     = "192.168.100.0/24"
}

resource "hcloud_firewall" "lab" {
  name   = local.name
  labels = local.labels

  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "22"
    source_ips = var.allowed_cidrs
  }
  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "30000-32767"
    source_ips = var.allowed_cidrs
  }
  rule {
    direction  = "in"
    protocol   = "icmp"
    source_ips = var.allowed_cidrs
  }
}

data "archive_file" "bundle" {
  type        = "zip"
  output_path = "${local.q_dir}/.lab/bundle.zip"

  dynamic "source" {
    for_each = local.common_files
    content {
      content  = file("${local.common_dir}/${source.value}")
      filename = "common/${source.value}"
    }
  }
  dynamic "source" {
    for_each = local.q_files
    content {
      content  = file("${local.q_dir}/${source.value}")
      filename = "q/${source.value}"
    }
  }
  source {
    content  = file("${local.questions_dir}/${local.question_md}")
    filename = "q/question.md"
  }
}

# ---------------------------------------------------------------- servers

resource "hcloud_server" "cp" {
  name         = "${local.name}-${var.hostname}"
  server_type  = var.server_type
  image        = var.image
  location     = var.location
  ssh_keys     = [hcloud_ssh_key.lab.id]
  firewall_ids = [hcloud_firewall.lab.id]
  labels       = local.labels

  public_net {
    ipv4_enabled = true
    ipv6_enabled = true
  }

  network {
    network_id = hcloud_network.lab.id
    ip         = local.cp_ip
    alias_ips  = var.alias_ips
  }

  depends_on = [hcloud_network_subnet.lab]
}

resource "hcloud_server" "worker" {
  count        = var.workers
  name         = "${local.name}-${local.workers[count.index].name}"
  server_type  = var.server_type
  image        = var.image
  location     = var.location
  ssh_keys     = [hcloud_ssh_key.lab.id]
  firewall_ids = [hcloud_firewall.lab.id]
  labels       = local.labels

  public_net {
    ipv4_enabled = true
    ipv6_enabled = true
  }

  network {
    network_id = hcloud_network.lab.id
    ip         = local.workers[count.index].ip
    alias_ips  = []
  }

  depends_on = [hcloud_network_subnet.lab]
}

resource "hcloud_server" "terminal" {
  count        = var.terminal ? 1 : 0
  name         = "${local.name}-terminal"
  server_type  = var.terminal_server_type
  image        = var.image
  location     = var.location
  ssh_keys     = [hcloud_ssh_key.lab.id]
  firewall_ids = [hcloud_firewall.lab.id]
  labels       = local.labels

  public_net {
    ipv4_enabled = true
    ipv6_enabled = true
  }

  network {
    network_id = hcloud_network.lab.id
    ip         = "192.168.100.10"
    alias_ips  = []
  }

  depends_on = [hcloud_network_subnet.lab]
}

# ---------------------------------------------------------- provisioning

locals {
  nodes = merge(
    {
      cp = {
        host = hcloud_server.cp.ipv4_address
        env  = merge(local.env_common, { ROLE = "cp", NODE_NAME = var.hostname, NODE_IP = local.cp_ip, PUBLIC_IP = hcloud_server.cp.ipv4_address, ALIAS_IPS = join(" ", var.alias_ips) })
      }
    },
    { for i, w in local.workers : "worker${i + 1}" => {
      host = hcloud_server.worker[i].ipv4_address
      env  = merge(local.env_common, { ROLE = "worker", NODE_NAME = w.name, NODE_IP = w.ip, PUBLIC_IP = hcloud_server.worker[i].ipv4_address, ALIAS_IPS = "" })
    } },
    var.terminal ? {
      terminal = {
        host = hcloud_server.terminal[0].ipv4_address
        env  = merge(local.env_common, { ROLE = "terminal", NODE_NAME = "terminal", NODE_IP = "192.168.100.10", PUBLIC_IP = hcloud_server.terminal[0].ipv4_address, ALIAS_IPS = "" })
      }
    } : {}
  )
}

resource "terraform_data" "provision" {
  for_each         = local.nodes
  triggers_replace = [each.value.host, local.content_hash, sha1(join("", var.extra_ssh_keys))]

  connection {
    type        = "ssh"
    host        = each.value.host
    user        = "root"
    private_key = tls_private_key.ssh.private_key_openssh
    timeout     = "5m"
  }

  provisioner "remote-exec" {
    inline = [
      "cloud-init status --wait >/dev/null 2>&1 || true",
      "mkdir -p /opt/ckne /etc/ckne /var/lib/ckne",
    ]
  }

  provisioner "file" {
    source      = data.archive_file.bundle.output_path
    destination = "/opt/ckne/bundle.zip"
  }

  provisioner "file" {
    content     = join("\n", [for k, v in each.value.env : "${k}=\"${v}\""])
    destination = "/etc/ckne/env"
  }

  provisioner "file" {
    content     = tls_private_key.ssh.private_key_openssh
    destination = "/etc/ckne/id_ed25519"
  }

  provisioner "file" {
    content     = join("\n", concat(var.extra_ssh_keys, [""]))
    destination = "/etc/ckne/extra_authorized_keys"
  }

  provisioner "remote-exec" {
    inline = [
      "set -e",
      "chmod 600 /etc/ckne/id_ed25519",
      "grep -vxFf /root/.ssh/authorized_keys /etc/ckne/extra_authorized_keys | grep . >> /root/.ssh/authorized_keys || true",
      "rm -rf /opt/ckne/common /opt/ckne/q",
      "python3 -c 'import zipfile; zipfile.ZipFile(\"/opt/ckne/bundle.zip\").extractall(\"/opt/ckne\")'",
      "cp /opt/ckne/common/ckne-bootstrap.service /etc/systemd/system/ckne-bootstrap.service",
      "systemctl daemon-reload",
      "systemctl enable ckne-bootstrap.service >/dev/null 2>&1",
      "systemctl start --no-block ckne-bootstrap.service",
    ]
  }
}
