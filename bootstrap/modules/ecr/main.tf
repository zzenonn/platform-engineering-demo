# ECR repository for the Backstage image (consumed by U5 hosting).
# Image build/push is done via a CodeBuild project (host-agnostic — no Docker needed
# on the operator's machine at `terraform apply` time).

resource "aws_ecr_repository" "backstage" {
  name                 = var.repository_name
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = var.tags
}

resource "aws_ecr_lifecycle_policy" "backstage" {
  repository = aws_ecr_repository.backstage.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}

# NOTE: the image-build CodeBuild project is defined here but its buildspec
# (docker build of backstage/ + push to ECR) is wired in main composition so it
# can reference the network + role. See modules/pipeline-provisioner for the
# CodeBuild pattern reused here. For U4 we expose the repo URL; U5 ensures an
# image exists before the ECS service starts.
