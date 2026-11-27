# Lab reaper: Cloud Scheduler runs a Cloud Run job every 10 minutes that deletes labs past
# their `ckne-expires` label (reaper.py). This replaces GitHub's scheduled workflows, which
# are best-effort (in practice `*/30` fired every ~8 hours) and would burn Actions minutes.
# Cost: within the free tiers (Cloud Scheduler: 3 free jobs, Cloud Run: ~20 s per run).

variable "region" {
  type    = string
  default = "europe-west1"
}

resource "google_project_service" "reaper_apis" {
  for_each           = toset(["run.googleapis.com", "cloudscheduler.googleapis.com"])
  service            = each.value
  disable_on_destroy = false
}

# identity of the job: read the Hetzner token, delete lab state objects
resource "google_service_account" "reaper" {
  account_id   = "ckne-lab-reaper"
  display_name = "ckne-prep lab reaper (Cloud Run job)"
}

resource "google_secret_manager_secret_iam_member" "reaper_hetzner" {
  secret_id = "projects/${data.google_project.this.number}/secrets/${var.secret_id}"
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.reaper.email}"
}

resource "google_storage_bucket_iam_member" "reaper_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.reaper.email}"
}

resource "google_cloud_run_v2_job" "reaper" {
  name                = "ckne-lab-reaper"
  location            = var.region
  deletion_protection = false

  template {
    task_count = 1
    template {
      service_account = google_service_account.reaper.email
      max_retries     = 0
      timeout         = "600s"
      containers {
        image   = "python:3.13-alpine"
        command = ["python3", "-c"]
        args    = [file("${path.module}/reaper.py")]
        env {
          name  = "STATE_BUCKET"
          value = google_storage_bucket.state.name
        }
        env {
          name = "HCLOUD_TOKEN"
          value_source {
            secret_key_ref {
              secret  = var.secret_id
              version = "latest"
            }
          }
        }
        resources {
          limits = { cpu = "1", memory = "512Mi" }
        }
      }
    }
  }
  depends_on = [google_project_service.reaper_apis, google_secret_manager_secret_iam_member.reaper_hetzner]
}

# identity Cloud Scheduler uses to start the job
resource "google_service_account" "reaper_trigger" {
  account_id   = "ckne-lab-reaper-trigger"
  display_name = "ckne-prep lab reaper trigger (Cloud Scheduler)"
}

resource "google_cloud_run_v2_job_iam_member" "reaper_trigger" {
  name     = google_cloud_run_v2_job.reaper.name
  location = var.region
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.reaper_trigger.email}"
}

resource "google_cloud_scheduler_job" "reaper" {
  name      = "ckne-lab-reaper"
  region    = var.region
  schedule  = "*/10 * * * *"
  time_zone = "Etc/UTC"
  http_target {
    http_method = "POST"
    uri         = "https://run.googleapis.com/v2/projects/${var.project}/locations/${var.region}/jobs/${google_cloud_run_v2_job.reaper.name}:run"
    oauth_token {
      service_account_email = google_service_account.reaper_trigger.email
    }
  }
  depends_on = [google_cloud_run_v2_job_iam_member.reaper_trigger]
}

output "reaper_logs" {
  value = "gcloud logging read 'resource.type=cloud_run_job AND resource.labels.job_name=ckne-lab-reaper' --project ${var.project} --freshness 1h --format 'value(textPayload)'"
}
