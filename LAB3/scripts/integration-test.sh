#!/usr/bin/env bash
# Integration test: deploy a real probe from the module, check that its web UI
# answers over HTTP, then destroy it (terraform test cleans up after itself).
# Needs AWS credentials (export AWS_PROFILE=...), takes about 3 minutes and
# costs a few cents. Not run in CI, which has no AWS credentials.
# Usage: ./scripts/integration-test.sh [extra terraform test args, e.g. -verbose]
set -euo pipefail
cd "$(dirname "$0")/../modules/smokeping-probe"

# Only this laptop's current public IP may open the test probe's web UI.
admin_cidr="$(curl -fsS https://checkip.amazonaws.com)/32"
echo "Integration test: probe karool-lab3-itest, web UI allowed from ${admin_cidr}"

terraform init -input=false -test-directory=integration >/dev/null
terraform test -test-directory=integration -var "allowed_web_cidrs=[\"${admin_cidr}\"]" "$@"
