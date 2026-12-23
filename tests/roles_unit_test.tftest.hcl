# Plan-only: nothing is created and no AWS call is made. The account id is overridden rather
# than looked up, and the provider gets dummy credentials, so this runs with no AWS access.
# Assertions read the policy statements as configured; the rendered JSON is not known until apply.
provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "mock_access_key"
  secret_key                  = "mock_secret_key"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

variables {
  project          = "acme"
  environment      = "production"
  owner            = "platform@acme.example"
  github_repo      = "acme/api"
  ecs_cluster_name = "acme-production"
  ecs_service_name = "api"
  pass_role_arns   = ["arn:aws:iam::123456789012:role/acme-api-task-execution"]
}

override_data {
  target          = data.aws_caller_identity.this
  override_during = plan
  values = {
    account_id = "123456789012"
  }
}

run "two_roles_each_trusting_one_subject" {
  command = plan

  assert {
    condition     = join(",", sort(keys(aws_iam_role.this))) == "deploy,push"
    error_message = "The kit should create exactly a push role and a deploy role."
  }

  assert {
    condition = anytrue([
      for c in data.aws_iam_policy_document.trust["push"].statement[0].condition :
      c.variable == "token.actions.githubusercontent.com:sub" && one(c.values) == "repo:acme/api:ref:refs/heads/main"
    ])
    error_message = "The push role must trust only pushes to the named branch of the named repository."
  }

  assert {
    condition = anytrue([
      for c in data.aws_iam_policy_document.trust["deploy"].statement[0].condition :
      c.variable == "token.actions.githubusercontent.com:sub" && one(c.values) == "repo:acme/api:environment:production"
    ])
    error_message = "The deploy role must trust only jobs in the approved GitHub environment."
  }
}

run "deploy_role_is_scoped_to_one_service_and_the_task_roles" {
  command = plan

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.deploy.statement :
      s.sid == "ThisServiceOnly" && one(s.resources) == "arn:aws:ecs:ap-south-1:123456789012:service/acme-production/api"
    ])
    error_message = "ecs:UpdateService must be limited to the one service named."
  }

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.deploy.statement :
      s.sid == "PassOnlyTheTaskRoles" && one(s.resources) == "arn:aws:iam::123456789012:role/acme-api-task-execution" && anytrue([
        for c in s.condition : c.variable == "iam:PassedToService" && one(c.values) == "ecs-tasks.amazonaws.com"
      ])
    ])
    error_message = "iam:PassRole must be limited to the roles given, and only for ECS tasks."
  }

  assert {
    condition = alltrue(flatten([
      for s in data.aws_iam_policy_document.push.statement : [for a in s.actions : startswith(a, "ecr:")]
    ]))
    error_message = "The push role must reach nothing outside ECR."
  }
}

run "images_are_immutable_and_scanned" {
  command = plan

  assert {
    condition     = aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE"
    error_message = "A tag must always mean the same image, or rollback is not trustworthy."
  }

  assert {
    condition     = aws_ecr_repository.this.force_delete == false
    error_message = "Destroy must refuse a repository that still holds images."
  }

  assert {
    condition     = one(aws_ecr_repository.this.image_scanning_configuration).scan_on_push == true
    error_message = "Images should be scanned on push."
  }
}

run "the_oidc_provider_can_be_reused" {
  command = plan

  variables {
    create_oidc_provider = false
  }

  override_data {
    target          = data.aws_iam_openid_connect_provider.github[0]
    override_during = plan
    values = {
      arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    }
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0
    error_message = "With create_oidc_provider = false the kit should look the provider up, not create one."
  }

  assert {
    condition     = output.oidc_provider_arn == "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    error_message = "The roles should trust the provider the account already has."
  }
}

run "rejects_keeping_no_images" {
  command = plan

  variables {
    image_retention_count = 0
  }

  expect_failures = [var.image_retention_count]
}
