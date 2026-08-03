# Project 8: The Automated Infrastructure Factory

Reusable Terraform modules stamped out consistently across dev, staging, and production — automatically planned on every pull request and applied on every merge, so environments never drift from each other or from what was reviewed in code.

![Architecture Diagram](diagrams/architecture.svg)

---

## Table of Contents
- [Overview](#overview)
- [Problem Statement](#problem-statement)
- [The "Factory" Pattern](#the-factory-pattern)
- [Architecture](#architecture)
- [AWS Services Used](#aws-services-used)
- [Repository Structure](#repository-structure)
- [Prerequisites](#prerequisites)
- [Step-by-Step Deployment Guide](#step-by-step-deployment-guide)
- [How Plan-on-PR / Apply-on-Merge Works](#how-plan-on-pr--apply-on-merge-works)
- [Testing the Factory](#testing-the-factory)
- [IAM & Security Design](#iam--security-design)
- [What You'll Learn](#what-youll-learn)
- [Possible Extensions](#possible-extensions)
- [Cleanup](#cleanup)
- [License](#license)

---

## Overview

Instead of writing separate, hand-maintained Terraform for dev, staging, and production (which inevitably drift apart over time), this project defines the infrastructure **once**, as reusable modules, and each environment simply calls those modules with different-sized variables. A CodeBuild-based pipeline automatically runs `terraform plan` on every pull request (so reviewers see exactly what will change, with zero risk of it actually changing anything yet) and `terraform apply` across all three environments in order the moment that PR merges to `main`.

## Problem Statement

Copy-pasted Terraform across environment folders is a maintenance trap: a fix applied to "dev" often quietly never makes it to "prod," and nobody notices until an outage reveals the two environments were never actually the same shape. Manually running `terraform apply` from someone's laptop is also a classic source of "works on my machine" infrastructure drift and unreviewed changes. This project fixes both: one source of truth (the modules), applied identically everywhere, entirely through pipeline automation.

## The "Factory" Pattern

```
modules/vpc, modules/ec2-app          ← the "blueprint" (written once)
        │
        ├── environments/dev/main.tf      ← calls the blueprint, small sizing
        ├── environments/staging/main.tf  ← calls the blueprint, medium sizing
        └── environments/prod/main.tf     ← calls the blueprint, full sizing
```
Every environment is structurally identical (same VPC design, same security group rules, same resource relationships) — only the *variables* (instance size/count, CIDR range, AZ count) differ. This is what makes it a "factory": one design, many identical products off the same line.

## Architecture

```
Developer opens PR → CodeBuild (buildspec-plan.yml) → terraform plan (read-only, shown in PR)
Developer merges PR → CodeBuild (buildspec-apply.yml) → terraform apply: dev → staging → prod, in order
```

See [`diagrams/architecture.svg`](diagrams/architecture.svg) for the visual version.

## AWS Services Used

| Service | Role in this project |
|---|---|
| **AWS CodeBuild** | Runs Terraform (`plan` on PRs, `apply` on merges) via GitHub webhooks |
| **Amazon S3** | Terraform remote state backend (versioned, one state file per environment) |
| **Amazon EC2 / VPC** | The actual infrastructure the factory produces |
| **AWS IAM** | Execution role for CodeBuild, tightened with a permissions boundary |

## Repository Structure

```
.
├── README.md
├── modules/
│   ├── vpc/
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   └── ec2-app/
│       ├── main.tf
│       ├── variables.tf
│       └── outputs.tf
├── environments/
│   ├── dev/main.tf
│   ├── staging/main.tf
│   └── prod/main.tf
├── pipeline/
│   ├── buildspec-plan.yml           # Runs on pull requests
│   ├── buildspec-apply.yml          # Runs on merge to main
│   ├── codebuild-terraform-role-policy.json
│   ├── permissions-boundary-example.json
│   └── deploy.sh
└── diagrams/
    └── architecture.svg
```

## Prerequisites

- An AWS account with permissions for CodeBuild, S3, EC2/VPC, and IAM
- [Terraform](https://developer.hashicorp.com/terraform/install) v1.8+ (for local testing before relying on the pipeline)
- [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html), configured
- A GitHub repository containing this code, with a CodeBuild GitHub App connection authorized

## Step-by-Step Deployment Guide

1. Clone this repository and push it to your own GitHub account:
   ```bash
   git clone https://github.com/Maarioon/automated-infrastructure-factory.git
   ```
2. Replace every `ami-REPLACE_WITH_CURRENT_AMAZON_LINUX_2023_AMI` placeholder in `environments/*/main.tf` with the current AMI ID for your region.
3. Run the pipeline setup script:
   ```bash
   chmod +x pipeline/deploy.sh
   ./pipeline/deploy.sh
   ```
   This creates the Terraform state bucket, the permissions-boundary-scoped IAM role, and both CodeBuild projects.
4. In the CodeBuild Console, add webhooks: one on `infra-factory-plan` filtered to pull request events, one on `infra-factory-apply` filtered to pushes on `main`.
5. Update the `bucket` value inside the `backend "s3"` block in every `environments/*/main.tf` file to match your actual state bucket name, then commit and open a PR to trigger your first plan.

## How Plan-on-PR / Apply-on-Merge Works

- **On pull request**: CodeBuild runs [`pipeline/buildspec-plan.yml`](pipeline/buildspec-plan.yml), which only ever calls `terraform plan` — this is inherently read-only against real infrastructure; it cannot modify anything, only show what a merge *would* change.
- **On merge to `main`**: CodeBuild runs [`pipeline/buildspec-apply.yml`](pipeline/buildspec-apply.yml), which loops through `dev`, then `staging`, then `prod`, running `terraform apply -auto-approve` in each. Because the exact same module code was already shown in the plan output during PR review, there's no gap between "what was reviewed" and "what gets deployed."

## Testing the Factory

1. Make a small, visible change to `modules/ec2-app/main.tf` (e.g., add a new tag) and open a PR.
2. Confirm the `infra-factory-plan` build runs automatically and its plan output shows the tag change proposed across all three environments' EC2 instances (since all three call the same module).
3. Merge the PR and confirm `infra-factory-apply` runs and applies the change to `dev`, `staging`, and `prod` in sequence.

## IAM & Security Design

- The CodeBuild Terraform execution role uses a broad `ec2:*` permission because it must be able to provision arbitrary new infrastructure whose exact ARNs don't exist yet — this is documented directly in the policy file as a deliberate trade-off, not an oversight.
- That broad role is deliberately **capped by an IAM Permissions Boundary** ([`pipeline/permissions-boundary-example.json`](pipeline/permissions-boundary-example.json)), which explicitly denies the highest-risk actions (creating IAM users/access keys, touching AWS Organizations) no matter what the role's regular policy grants — meaning even a future overly-broad policy change on this role can't escalate into those specific actions.
- Terraform state is stored in a **versioned** S3 bucket, so a bad apply's state can be recovered/inspected after the fact.

## What You'll Learn

- Structuring Terraform as reusable modules rather than copy-pasted environment folders
- The "plan on PR, apply on merge" GitOps pattern for infrastructure
- Using IAM Permissions Boundaries to safely cap an otherwise-necessarily-broad automation role
- Managing multiple Terraform state files (one per environment) with a shared S3 backend

## Possible Extensions

- Add **Terraform workspaces** as an alternative to separate environment directories, and compare the trade-offs
- Add **tflint** and **checkov** (or similar) static analysis steps to the plan buildspec, failing the PR check on policy violations
- Add **Slack notifications** posting the plan output directly into the PR or a channel
- Add **DynamoDB state locking** alongside the S3 backend to prevent concurrent applies from corrupting state
- Extend the module set with an **RDS module** and **ALB module** for a fuller "factory catalog"

## Cleanup

```bash
cd environments/prod && terraform destroy && cd ../..
cd environments/staging && terraform destroy && cd ../..
cd environments/dev && terraform destroy && cd ../..

aws codebuild delete-project --name infra-factory-plan
aws codebuild delete-project --name infra-factory-apply
aws iam delete-role-policy --role-name InfraFactoryTerraformRole --policy-name TerraformExecutionPolicy
aws iam delete-role --role-name InfraFactoryTerraformRole
aws s3 rm s3://YOUR_TF_STATE_BUCKET --recursive
aws s3api delete-bucket --bucket YOUR_TF_STATE_BUCKET
```

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE) for details.
