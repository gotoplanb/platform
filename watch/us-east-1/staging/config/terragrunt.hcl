# Secrets + AppConfig flags for watch / staging / us-east-1 (platform#5). Staging runs the
# release flag ON to exercise the new path before it reaches prod (ADR-003 both-branches).

include "root" {
  path = find_in_parent_folders("terragrunt.hcl")
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${get_repo_root()}//modules/secrets-appconfig"
}

inputs = {
  name   = "${local.env.project}-${local.env.env}"
  env    = local.env.env
  region = local.env.region

  flags = {
    new_triage_ui            = true # exercise the new UI in staging first
    auto_route_on_escalation = true
    devops_agent             = "off"
    handoff_brief            = true # ADR-040/042: reserve+fill the tier handoff card (on locally; must mirror in the cloud)
    # Staging mirrors the local flag set (watch local/flags) so the smoke suite exercises the same
    # paths. Safe here: WATCH_DELIVERY_MODE is local, so an auto-send lands in the outbox, not email.
    # Prod leaves these at their defaults (off) until each is chosen (ADR-051).
    rca_ai_draft          = true
    check_incident_bridge = true
    cadence_t1_nudge      = true
    cadence_t2_digest     = true
    update_email_drafts   = true
    update_email_autosend = true
  }

  tags = { env = local.env.env }
}
