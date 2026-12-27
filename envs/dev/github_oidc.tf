data "aws_caller_identity" "gh" {}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "github_deploy" {
  name = "rp-cloudship-dev-github-deploy"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:pratikghag9-sketch@270581334/rp-nutrition-backend@1334070299:ref:refs/heads/main"
        }
      }
    }]
  })
}

locals {
  gh_acct = data.aws_caller_identity.gh.account_id
}

resource "aws_iam_role_policy" "github_deploy" {
  name = "push-and-deploy"
  role = aws_iam_role.github_deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken", "ecs:DescribeTaskDefinition", "ecs:RegisterTaskDefinition"]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:DescribeImages", "ecr:DescribeImageScanFindings"]
        Resource = "arn:aws:ecr:ap-south-1:${local.gh_acct}:repository/rp-nutrition-app"
      },
      {
        Effect   = "Allow"
        Action   = ["ecs:DescribeServices", "ecs:UpdateService"]
        Resource = "arn:aws:ecs:ap-south-1:${local.gh_acct}:service/rp-cloudship-dev-cluster/rp-cloudship-dev-svc"
      },
      {
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = [
          "arn:aws:iam::${local.gh_acct}:role/rp-cloudship-dev-ecs-exec-role",
          "arn:aws:iam::${local.gh_acct}:role/rp-cloudship-dev-ecs-task-role"
        ]
      }
    ]
  })
}
