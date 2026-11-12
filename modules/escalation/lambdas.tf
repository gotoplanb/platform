# The two decision Lambdas (ADR-010): record_token persists the task token + SLA deadline
# to Postgres (waitForTaskToken handler); commit is the SOLE writer of Transitions, calling
# incidents.services.escalate/resolve. Both django.setup() against RDS, so they run in the
# VPC. Code is a placeholder here — the pipeline (#10) ships the Django-bundled package and
# updates the function; lifecycle ignores the code so deploys aren't reverted.

data "archive_file" "placeholder" {
  type        = "zip"
  source_file = "${path.module}/placeholder/handler.py"
  output_path = "${path.module}/placeholder/handler.zip"
}

# ---- Lambda execution role --------------------------------------------------

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name                 = "${var.name}-escalation-lambda"
  assume_role_policy   = data.aws_iam_policy_document.lambda_assume.json
  permissions_boundary = var.permissions_boundary != "" ? var.permissions_boundary : null
  tags                 = var.tags
}

# ENI management for VPC access + CloudWatch Logs.
resource "aws_iam_role_policy_attachment" "lambda_vpc" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# Read the DB master secret + Django secret (the handler fetches at runtime) and decrypt.
resource "aws_iam_role_policy" "lambda_secrets" {
  name = "${var.name}-escalation-secrets"
  role = aws_iam_role.lambda.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = var.db_master_secret_arn
      },
      {
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:GetParameters"]
        Resource = var.django_secret_key_param_arn
      },
      {
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = [var.db_kms_key_arn]
      },
    ]
  })
}

# Flag reads (ADR-003): services.escalate/resolve evaluate flags (paging_enabled, handoff_brief)
# inside the commit Lambda, so the Lambda needs the same AppConfig read path the app's sidecar
# gives ECS — the AWS AppConfig Lambda extension serves localhost:2772 (watch#57).
resource "aws_iam_role_policy_attachment" "lambda_appconfig" {
  role       = aws_iam_role.lambda.name
  policy_arn = var.appconfig_read_policy_arn
}

locals {
  appconfig_path = "/applications/${var.appconfig_application_name}/environments/${var.appconfig_environment_name}/configurations/${var.appconfig_profile_name}"
  lambda_env = {
    DJANGO_SETTINGS_MODULE = "config.settings"
    POSTGRES_HOST          = var.db_address
    POSTGRES_PORT          = tostring(var.db_port)
    POSTGRES_DB            = var.db_name
    POSTGRES_USER          = var.db_username
    DB_MASTER_SECRET_ARN   = var.db_master_secret_arn
    DJANGO_SECRET_KEY_ARN  = var.django_secret_key_param_arn
    AWS_REGION_NAME        = var.region
    # Flags via the AppConfig extension layer (same provider + names as the app task).
    FLAGS_PROVIDER                        = "appconfig"
    APPCONFIG_AGENT_URL                   = "http://localhost:2772"
    APPCONFIG_APPLICATION                 = var.appconfig_application_name
    APPCONFIG_ENVIRONMENT                 = var.appconfig_environment_name
    APPCONFIG_PROFILE                     = var.appconfig_profile_name
    AWS_APPCONFIG_EXTENSION_PREFETCH_LIST = local.appconfig_path
  }
}

resource "aws_cloudwatch_log_group" "record_token" {
  name              = "/aws/lambda/${var.name}-record-token"
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

resource "aws_cloudwatch_log_group" "commit" {
  name              = "/aws/lambda/${var.name}-commit"
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

resource "aws_lambda_function" "record_token" {
  function_name = "${var.name}-record-token"
  role          = aws_iam_role.lambda.arn
  runtime       = "python3.12"
  handler       = "record_token.handler"
  memory_size   = var.lambda_memory
  timeout       = var.lambda_timeout

  layers           = [var.appconfig_extension_layer_arn]
  filename         = data.archive_file.placeholder.output_path
  source_code_hash = data.archive_file.placeholder.output_base64sha256

  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [var.app_sg_id]
  }

  environment {
    variables = local.lambda_env
  }

  depends_on = [aws_cloudwatch_log_group.record_token, aws_iam_role_policy_attachment.lambda_vpc, aws_iam_role_policy_attachment.lambda_appconfig]

  # The pipeline (#10) ships the real Django-bundled package; don't revert it.
  lifecycle {
    ignore_changes = [filename, source_code_hash, handler, runtime]
  }

  tags = merge(var.tags, { Name = "${var.name}-record-token" })
}

resource "aws_lambda_function" "commit" {
  function_name = "${var.name}-commit"
  role          = aws_iam_role.lambda.arn
  runtime       = "python3.12"
  handler       = "commit.handler"
  memory_size   = var.lambda_memory
  timeout       = var.lambda_timeout

  layers           = [var.appconfig_extension_layer_arn]
  filename         = data.archive_file.placeholder.output_path
  source_code_hash = data.archive_file.placeholder.output_base64sha256

  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [var.app_sg_id]
  }

  environment {
    variables = local.lambda_env
  }

  depends_on = [aws_cloudwatch_log_group.commit, aws_iam_role_policy_attachment.lambda_vpc, aws_iam_role_policy_attachment.lambda_appconfig]

  lifecycle {
    ignore_changes = [filename, source_code_hash, handler, runtime]
  }

  tags = merge(var.tags, { Name = "${var.name}-commit" })
}
