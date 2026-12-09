# Lambda with its npm dependencies bundled into the function zip.
# `terraform apply` is the only command: it runs `npm ci` itself.

locals {
  name = "lambda-npm-deps"
  src_hash = sha256(join("", concat(
    [filesha256("${path.module}/package-lock.json")],
    [for f in sort(fileset("${path.module}/function", "**")) : filesha256("${path.module}/function/${f}")],
  )))
}

# archive_file reads at plan time, before any provisioner runs, so the zip is
# built here and keyed on the source hash instead.
resource "terraform_data" "build" {
  triggers_replace = [local.src_hash]

  provisioner "local-exec" {
    working_dir = path.module
    command     = <<-EOT
      set -e
      rm -rf build && mkdir -p build/function
      cp -R function/. package.json package-lock.json build/function/
      npm ci --omit=dev --prefix build/function
      cd build/function && zip -qr ../function.zip .
    EOT
  }
}

resource "aws_iam_role" "lambda" {
  name = "${local.name}-lambda"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.name}"
  retention_in_days = 14
}

resource "aws_lambda_function" "this" {
  function_name    = local.name
  role             = aws_iam_role.lambda.arn
  runtime          = "nodejs22.x"
  architectures    = ["arm64"]
  handler          = "index.handler"
  filename         = "${path.module}/build/function.zip"
  source_code_hash = local.src_hash
  timeout          = 10

  depends_on = [terraform_data.build, aws_cloudwatch_log_group.lambda]
}

output "function_name" {
  value = aws_lambda_function.this.function_name
}
