# Changelog

## Unreleased

- `image_retention_count` now has to be 1 or more: `0` would have told ECR to expire every image, including the one the service is running.
- The ECR rule that trims old images is described accurately: it counts all images, tagged or not.
- `terraform test`: plan-only checks that each role trusts only its own GitHub subject, that the deploy role reaches one ECS service and passes only the roles given, and that images stay immutable. No AWS account needed.
- Not sandbox-tested since 0.2.0; no resource arguments changed.

## 0.2.0 (2026-11-18)

- Graviton: the workflow takes `platform` (`linux/amd64` by default, or `linux/arm64`). arm64 images build on GitHub's arm64 runner, natively.
- Sandbox test: **passed 2026-11-18** (AWS ap-south-1: apply, re-plan with no changes, destroy, nothing left).

## 0.1.0 (2026-11-12)

- First release: an ECR repository with a lifecycle rule, and two GitHub OIDC roles. The push role builds and pushes from one branch. The deploy role deploys and rolls back one ECS service, only from an approved GitHub environment.
- A reusable workflow for build, approval, deploy and rollback. ECS's deployment circuit breaker returns the service to its last healthy version.
- Mandatory tags on everything: Project, Environment, Owner, CostCentre, ManagedBy, Kit.
- Sandbox test: **passed 2026-11-12** (AWS ap-south-1: apply, re-plan with no changes, destroy, nothing left).
