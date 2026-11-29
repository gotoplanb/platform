# Operations service (watch ADR-074, watch#81). Runs `manage.py operations_tick --loop`, the same
# command `make operations` runs locally: assessment automation, diagnostic runs, status-page
# captures, communication deadlines and auto-send, and the ADR-051 cadence (T1 nudges, T2 digest).
# Without it a cloud assessment stops at `signal_received`.
#
# Same image and containers as the app; only the command differs. It uses the APP's task role, not
# the worker's: the tick calls the same services the app does (Step Functions for a nudge escalation,
# email, the AI provider, SQS send), and the pipeline already holds PassRole for that role.
#
# A singleton. The sweep claims queued rows, so two copies could run one job twice: one task, and a
# rolling deploy stops the old task before starting the new one (min 0% / max 100%).

locals {
  operations_overrides = {
    (local.container_name) = { command = ["python", "manage.py", "operations_tick", "--loop"], portMappings = [] }
  }
  operations_container_definitions = [
    for c in local.container_definitions : merge(c, lookup(local.operations_overrides, c.name, {}))
  ]
}

resource "aws_ecs_task_definition" "operations" {
  count                    = var.enable_operations ? 1 : 0
  family                   = "${var.name}-operations"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.task_cpu
  memory                   = var.task_memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    cpu_architecture        = "X86_64"
    operating_system_family = "LINUX"
  }

  container_definitions = jsonencode(local.operations_container_definitions)
  tags                  = merge(var.tags, { Name = "${var.name}-operations" })
}

resource "aws_ecs_service" "operations" {
  count           = var.enable_operations ? 1 : 0
  name            = "${var.name}-operations"
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.operations[0].arn
  desired_count   = 1
  launch_type     = "FARGATE"

  # Singleton: never two ticks at once, even mid-deploy.
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100

  network_configuration {
    subnets          = local.service_subnets
    security_groups  = [var.app_sg_id]
    assign_public_ip = local.assign_public_ip
  }

  tags = merge(var.tags, { Name = "${var.name}-operations" })
}
