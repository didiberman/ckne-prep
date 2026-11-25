# GitHub Actions -> GCP via OIDC (Workload Identity Federation). No JSON keys anywhere.
# The CI identity may only: read the Hetzner token secret, and read/write lab Terraform state.
#
#   terraform init && terraform apply
#   then set the outputs as GitHub repository *variables*:
#     gh variable set GCP_WIF_PROVIDER       --body "$(terraform output -raw workload_identity_provider)"
#     gh variable set GCP_CI_SERVICE_ACCOUNT --body "$(terraform output -raw service_account)"
#     gh variable set CKNE_STATE_BUCKET      --body "$(terraform output -raw state_bucket)"

terraform {
  required_version = ">= 1.6"
  # state lives in the bucket this config creates (bootstrapped with local state first)
  backend "gcs" {
    bucket = "didiberman-ckne-labs-tfstate"
    prefix = "ci/gcp-oidc"
  }
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

variable "project" {
  type    = string
  default = "didiberman"
}

variable "github_repo" {
  description = "owner/name of the repository allowed to authenticate"
  type        = string
  default     = "didiberman/ckne-prep"
}

variable "secret_id" {
  type    = string
  default = "hetzner_key"
}

provider "google" {
  project = var.project
}

data "google_project" "this" {}

resource "google_project_service" "apis" {
  for_each           = toset(["iam.googleapis.com", "iamcredentials.googleapis.com", "sts.googleapis.com", "secretmanager.googleapis.com", "storage.googleapis.com"])
  service            = each.value
  disable_on_destroy = false
}

resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "github-ckne-prep"
  display_name              = "GitHub ckne-prep"
  depends_on                = [google_project_service.apis]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub OIDC"
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }
  # only this repository can ever exchange tokens
  attribute_condition = "assertion.repository == \"${var.github_repo}\""
  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account" "ci" {
  account_id   = "ckne-labs-ci"
  display_name = "ckne-prep lab e2e tests (GitHub Actions)"
}

resource "google_service_account_iam_member" "wif" {
  service_account_id = google_service_account.ci.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repo}"
}

# least privilege: read access to this one secret only
resource "google_secret_manager_secret_iam_member" "hetzner" {
  secret_id = "projects/${data.google_project.this.number}/secrets/${var.secret_id}"
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.ci.email}"
}

# needed when the client bills API calls to this project (GOOGLE_CLOUD_QUOTA_PROJECT)
resource "google_project_iam_member" "ci_usage" {
  project = var.project
  role    = "roles/serviceusage.serviceUsageConsumer"
  member  = "serviceAccount:${google_service_account.ci.email}"
}

# Terraform state of the labs, so a lab created in GitHub Actions can be used/destroyed from a laptop
resource "google_storage_bucket" "state" {
  name                        = "${var.project}-ckne-labs-tfstate"
  location                    = "EU"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false
  versioning {
    enabled = true
  }
  lifecycle_rule {
    condition {
      num_newer_versions = 10
    }
    action {
      type = "Delete"
    }
  }
  depends_on = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "ci_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.ci.email}"
}

output "state_bucket" {
  value = google_storage_bucket.state.name
}

output "workload_identity_provider" {
  value = google_iam_workload_identity_pool_provider.github.name
}

output "service_account" {
  value = google_service_account.ci.email
}
