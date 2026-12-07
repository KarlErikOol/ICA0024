# Helper for the integration test: GET a URL, retrying until it answers.

terraform {
  required_providers {
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
  }
}

variable "url" {
  type = string
}

# A fresh probe needs about a minute to install Docker and start Smokeping, so
# keep retrying for up to 5 minutes before failing.
data "http" "page" {
  url = var.url

  retry {
    attempts     = 30
    min_delay_ms = 10000
    max_delay_ms = 10000
  }
}

output "status_code" {
  value = data.http.page.status_code
}

output "body" {
  value = data.http.page.response_body
}
