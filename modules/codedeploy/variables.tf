variable "name" {
  description = "Full CodeDeploy app + deployment-group name (e.g. watch-prod)."
  type        = string
}

variable "deploy_config_name" {
  type    = string
  default = "CodeDeployDefault.ECSLinear10PercentEvery1Minutes"
}

# A two-step canary instead of deploy_config_name (staging): shift canary_percentage of traffic, hold
# canary_interval_minutes with the rollback alarms watching, then shift the rest. Still a real weighted
# split, so staging proves the mechanism prod relies on, in a few minutes instead of ten. null = use
# deploy_config_name.
variable "canary_percentage" {
  type    = number
  default = null
}
variable "canary_interval_minutes" {
  type    = number
  default = 1
}

# How long the old (blue) task set is kept after a successful shift, for an instant rollback.
variable "termination_wait_minutes" {
  type    = number
  default = 5
}

variable "cluster_name" {
  type = string
}
variable "service_name" {
  type = string
}
variable "production_listener_arn" {
  type = string
}
variable "test_listener_arn" {
  type = string
}
variable "blue_target_group_name" {
  type = string
}
variable "green_target_group_name" {
  type = string
}
variable "rollback_alarm_names" {
  type    = list(string)
  default = []
}
variable "tags" {
  type    = map(string)
  default = {}
}

variable "permissions_boundary" {
  description = "Permissions boundary applied to every role this module creates (ADR-044). Empty = none, for estates that have not adopted the fence."
  type        = string
  default     = ""
}
