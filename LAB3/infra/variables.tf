# No default: scripts/deploy.sh passes your current public IP as /32.
variable "admin_cidr" {
  type        = string
  description = "IPv4 CIDR allowed to open both Smokeping web UIs, e.g. 203.0.113.10/32."

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && can(regex("^[0-9.]+/[0-9]+$", var.admin_cidr))
    error_message = "admin_cidr must be a valid IPv4 CIDR, e.g. 203.0.113.10/32."
  }
}

# Same type as the module's targets input: a map keyed by target name. Keys are
# Smokeping section names, so only letters, digits and underscores
# (^[A-Za-z0-9_]+$). Smokeping lists them in key (alphabetical) order.

variable "estonia_targets" {
  type = map(object({
    host   = string
    probe  = optional(string, "FPing")
    lookup = optional(string)
  }))
  description = "Estonian services measured by the karool-lab3-estonia probe."
  default = {
    taltech                = { host = "www.taltech.ee" }
    err                    = { host = "www.err.ee" }
    neti                   = { host = "www.neti.ee" }
    eesti                  = { host = "www.eesti.ee" }
    dns_cloudflare_taltech = { host = "1.1.1.1", probe = "DNS", lookup = "taltech.ee" }
  }
}

variable "global_targets" {
  type = map(object({
    host   = string
    probe  = optional(string, "FPing")
    lookup = optional(string)
  }))
  description = "Global services measured by the karool-lab3-global probe."
  default = {
    cloudflare        = { host = "1.1.1.1" }
    google_dns        = { host = "8.8.8.8" }
    github            = { host = "github.com" }
    wikipedia         = { host = "www.wikipedia.org" }
    dns_google_github = { host = "8.8.8.8", probe = "DNS", lookup = "github.com" }
  }
}

# Off by default: an alarm that notifies nobody is worse than no alarm, because
# it looks like monitoring. To turn alerts on, give a real address you can
# confirm, without committing it (the repo is public):
#   TF_VAR_alert_email=you@example.org ./scripts/deploy.sh
# or alert_email = "..." in infra/terraform.tfvars (git-ignored).
variable "alert_email" {
  type        = string
  default     = null
  description = "Where status-check alerts go (passed to both probes). null (default) creates no alert resources."
}
