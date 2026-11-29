output "ecr_repository_url" {
  description = "Shared ECR repo the task def pulls from (passed in; platform#20)."
  value       = var.image_repository_url
}

output "alb_dns_name" {
  description = "ALB DNS (the #13 DNS record points at this)."
  value       = aws_lb.this.dns_name
}

output "alb_arn" {
  value = aws_lb.this.arn
}

output "cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "service_name" {
  value = aws_ecs_service.this.name
}

output "task_definition_arn" {
  value = aws_ecs_task_definition.app.arn
}

# Blue/green wiring for the CodeDeploy deployment group (#10).
output "blue_target_group_name" {
  value = aws_lb_target_group.blue.name
}

output "green_target_group_name" {
  value = aws_lb_target_group.green.name
}

output "production_listener_arn" {
  description = "Active production listener: :443 when app_hostname set (#13), else :80."
  value       = var.app_hostname != "" ? aws_lb_listener.https[0].arn : aws_lb_listener.production[0].arn
}

output "test_listener_arn" {
  value = aws_lb_listener.test.arn
}

output "task_role_arn" {
  description = "Task role — #7/#8 attach Step Functions / SQS policies here."
  value       = aws_iam_role.task.arn
}

output "execution_role_arn" {
  value = aws_iam_role.execution.arn
}

output "https_listener_arn" {
  description = "ALB :443 production listener (#13); null until app_hostname is set."
  value       = var.app_hostname != "" ? aws_lb_listener.https[0].arn : null
}

# Async job queue (ADR-025); null when the worker is disabled.
output "jobs_queue_url" {
  value = var.enable_worker ? aws_sqs_queue.jobs[0].url : null
}

output "jobs_queue_arn" {
  value = var.enable_worker ? aws_sqs_queue.jobs[0].arn : null
}

output "worker_service_name" {
  value = var.enable_worker ? aws_ecs_service.worker[0].name : null
}

# The worker's OWN task role (ADR-025 splits them: the app only SENDs to SQS, the worker CONSUMES).
# The pipeline must be allowed to PassRole it to register the worker's task definition — passing only
# the app's roles fails with "The provided role does not have sufficient permissions to access ECS",
# which names neither IAM nor the role (platform#61).
output "worker_task_role_arn" {
  value = var.enable_worker ? aws_iam_role.worker_task[0].arn : null
}

# Operations loop (watch ADR-074); null when disabled. Deployed by the pipeline with the worker's
# imagedefinitions file (same container name, same image), under the app's task role.
output "operations_service_name" {
  value = var.enable_operations ? aws_ecs_service.operations[0].name : null
}
