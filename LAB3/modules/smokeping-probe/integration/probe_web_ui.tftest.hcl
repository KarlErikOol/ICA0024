# Integration test: deploys a REAL probe from this module in AWS, checks that
# its web UI answers over HTTP, then terraform test destroys it again.
#
# Needs AWS credentials and costs a few cents, so it is not part of CI (CI runs
# the mocked unit tests in tests/). Run it with LAB3/scripts/integration-test.sh,
# which passes your current IP as allowed_web_cidrs.

provider "aws" {
  region = "eu-north-1"
}

variables {
  name    = "karool-lab3-itest"
  targets = { cloudflare = { host = "1.1.1.1" } }
  tags = {
    Owner   = "karool"
    Project = "karool-lab3"
    Purpose = "integration-test"
  }
  # allowed_web_cidrs comes from the command line: -var 'allowed_web_cidrs=[...]'
}

run "deploy_probe" {
  command = apply

  assert {
    condition     = output.public_ip != null && output.public_ip != ""
    error_message = "The probe must get a public IP, or nobody can reach its web UI."
  }
}

run "web_ui_answers" {
  # A helper module that only fetches a URL (with retries while the instance
  # installs Docker and starts Smokeping).
  module {
    source = "./integration/http_get"
  }

  variables {
    url = run.deploy_probe.url
  }

  assert {
    condition     = output.status_code == 200
    error_message = "The Smokeping web UI must answer with HTTP 200."
  }

  assert {
    condition     = strcontains(output.body, "Latency from karool-lab3-itest")
    error_message = "The page must show this probe's title, i.e. the config the module rendered."
  }
}
