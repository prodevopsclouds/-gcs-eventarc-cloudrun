
#Enable Required APIs

resource "google_project_service" "required_services" {
  for_each = toset([
    "run.googleapis.com",
    "eventarc.googleapis.com",
    "storage.googleapis.com",
    "pubsub.googleapis.com"
  ])

  service = each.key
}

#Create Storage Bucket


resource "google_storage_bucket" "upload_bucket" {
  name          = var.bucket_name
  location      = var.region
  force_destroy = true

  depends_on = [google_project_service.required_services]
}


#Create Service Account

resource "google_service_account" "eventarc_sa" {
  account_id   = "eventarc-trigger-sa"
  display_name = "Eventarc Trigger Service Account"
}

resource "google_project_iam_member" "run_invoker" {
  role   = "roles/run.invoker"
  member = "serviceAccount:${google_service_account.eventarc_sa.email}"
}

resource "google_project_iam_member" "eventarc_event_receiver" {
  role   = "roles/eventarc.eventReceiver"
  member = "serviceAccount:${google_service_account.eventarc_sa.email}"
}


resource "google_cloud_run_service" "processor" {
  name     = "file-processor"
  location = var.region

  template {
    spec {
      containers {
        image = "gcr.io/cloudrun/hello"
      }
    }
  }

  traffic {
    percent         = 100
    latest_revision = true
  }
}


resource "google_cloud_run_service_iam_member" "public" {
  service  = google_cloud_run_service.processor.name
  location = var.region
  role     = "roles/run.invoker"
  member   = "allUsers"
}


#Create Eventarc Trigger

resource "google_eventarc_trigger" "gcs_trigger" {
  name     = "gcs-upload-trigger"
  location = var.region

  matching_criteria {
    attribute = "type"
    value     = "google.cloud.storage.object.v1.finalized"
  }

  matching_criteria {
    attribute = "bucket"
    value     = google_storage_bucket.upload_bucket.name
  }

  destination {
    cloud_run_service {
      service = google_cloud_run_service.processor.name
      region  = var.region
    }
  }

  service_account = google_service_account.eventarc_sa.email

  depends_on = [
    google_project_service.required_services
  ]
}
