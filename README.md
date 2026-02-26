# Azure Enterprise SaaS Platform — Production Infrastructure

> Fully automated, multi-environment Azure infrastructure for enterprise SaaS platforms: App Services, Functions, Service Bus, Cosmos DB, Azure SQL, Key Vault, and Application Insights — all managed through Terraform and deployed via Azure DevOps pipelines.

## Problem Statement

Enterprise SaaS platforms built on managed Azure services fail in predictable ways: environment drift makes UAT unreliable, secrets leak through hardcoded app settings, deployments cause downtime because there's no slot strategy, and incidents go undetected for hours because Application Insights was configured after the fact. The deeper issue is that infrastructure grows alongside the product without a coherent repeatability strategy — each environment becomes a snowflake, and the platform team spends more time firefighting than shipping.

## Solution Overview

This repository implements a complete Infrastructure-as-Code platform for a production-grade Azure SaaS deployment. All five environments (Dev, QA, UAT, Demo, Prod) are provisioned identically from the same Terraform modules. Secrets never appear in app settings — all configuration is resolved from Key Vault at runtime via managed identities. Zero-downtime deployments use Azure App Service staging slots with automated swap. Azure DevOps multi-stage pipelines enforce environment gates and manual approval for UAT → Demo → Production promotion.

## Architecture

```mermaid
flowchart TB
    subgraph Internet["🌐 Internet / Clients"]
        USERS["👥 Enterprise Users"]
        MOBILE["📱 Mobile Clients"]
    end

    subgraph APIM["🔀 Azure API Management"]
        APIM_GW["API Gateway\n(rate limiting, auth)"]
    end

    subgraph AppLayer["⚙️ Compute Layer — Azure App Services"]
        WEB["🌐 Web App\n(.NET / Angular)"]
        API["🔧 REST API\n(.NET Core)"]
        FUNC["⚡ Azure Functions\n(event processing)"]
        SLOTS["🔄 Staging Slots\n(zero-downtime swap)"]
    end

    subgraph Messaging["📨 Messaging — Azure Service Bus"]
        SB_NS["Service Bus Namespace\n(Standard)"]
        QUEUES["Queues\n(orders, notifications)"]
        TOPICS["Topics + Subscriptions\n(fanout events)"]
    end

    subgraph Data["🗄️ Data Layer"]
        COSMOS["🌍 Cosmos DB\n(multi-tenant NoSQL)"]
        SQL["🗃️ Azure SQL\n(relational, per-tenant schema)"]
        STORAGE["📦 Blob Storage\n(documents, uploads)"]
    end

    subgraph Security["🔒 Security"]
        KV["🔑 Key Vault\n(secrets, certs, connection strings)"]
        IDENTITY["🪪 Managed Identity\n(no credentials in code)"]
        AAD["👤 Azure AD\n(RBAC, app registrations)"]
    end

    subgraph Observability["📊 Observability"]
        AI["📈 Application Insights\n(distributed tracing)"]
        LA["📋 Log Analytics Workspace\n(centralized logs)"]
        ALERTS["🚨 Azure Monitor Alerts\n(action groups → PagerDuty)"]
    end

    USERS --> APIM_GW
    MOBILE --> APIM_GW
    APIM_GW --> WEB
    APIM_GW --> API
    API --> FUNC
    API --> SB_NS
    SB_NS --> QUEUES
    SB_NS --> TOPICS
    TOPICS --> FUNC
    API --> COSMOS
    API --> SQL
    FUNC --> COSMOS
    FUNC --> STORAGE
    WEB --> KV
    API --> KV
    FUNC --> KV
    KV --> IDENTITY
    IDENTITY --> AAD
    WEB --> AI
    API --> AI
    FUNC --> AI
    AI --> LA
    LA --> ALERTS
```

## Tech Stack

| Layer | Technology | Version |
|---|---|---|
| Cloud | Microsoft Azure | — |
| IaC | Terraform | ~> 1.7 |
| Azure Provider | azurerm | ~> 3.95 |
| Compute | Azure App Service (Premium v3) | — |
| Serverless | Azure Functions (Consumption / Premium) | — |
| Messaging | Azure Service Bus (Standard) | — |
| NoSQL | Azure Cosmos DB (SQL API) | — |
| Relational | Azure SQL Database (General Purpose) | — |
| Secrets | Azure Key Vault (Standard) | — |
| Identity | Azure AD Managed Identity | — |
| Observability | Application Insights + Log Analytics | — |
| CI/CD | Azure DevOps Pipelines | — |
| State Backend | Azure Storage Account (remote TF state) | — |

## Prerequisites

- [ ] Azure CLI installed (`az --version` ≥ 2.55)
- [ ] Terraform installed (`terraform --version` ≥ 1.7.0)
- [ ] Azure DevOps organization and project created
- [ ] Service Principal created with `Contributor` + `User Access Administrator` on target subscription
- [ ] Azure Storage Account created for Terraform remote state
- [ ] `az login` completed with appropriate tenant

## Quick Start

```bash
# Clone the repository
git clone https://github.com/NaumanMunir9/devops-azure-enterprise-saas-platform
cd devops-azure-enterprise-saas-platform

# Run prerequisites check
chmod +x scripts/prerequisites.sh && ./scripts/prerequisites.sh

# Initialize Terraform (target an environment)
cd terraform
terraform init \
  -backend-config="resource_group_name=rg-tfstate" \
  -backend-config="storage_account_name=<your_tfstate_account>" \
  -backend-config="container_name=tfstate" \
  -backend-config="key=dev.terraform.tfstate"

# Plan for dev environment
terraform plan -var="environment=dev" -var="location=canadacentral" -out=tfplan

# Apply
terraform apply tfplan
```

## Detailed Deployment Steps

### Step 1 — Bootstrap Remote State Infrastructure

Before using Terraform, create the state storage account (one-time, per subscription):

```bash
./scripts/prerequisites.sh
# This creates: resource group, storage account, and blob container for TF state
```

### Step 2 — Configure Service Principal Credentials

```bash
# Create service principal
az ad sp create-for-rbac \
  --name "sp-terraform-saas-platform" \
  --role "Contributor" \
  --scopes "/subscriptions/<subscription-id>"

# Store credentials in Azure DevOps pipeline variable group (do NOT store in .env files)
# ARM_CLIENT_ID, ARM_CLIENT_SECRET, ARM_SUBSCRIPTION_ID, ARM_TENANT_ID
```

### Step 3 — Initialize Terraform Per Environment

Each environment has its own state file. Use the environment-specific backend config:

```bash
cd terraform

# For dev
terraform init -backend-config="key=dev.terraform.tfstate" ...

# For prod
terraform init -backend-config="key=prod.terraform.tfstate" ...
```

### Step 4 — Review and Apply the Plan

```bash
terraform plan \
  -var="environment=prod" \
  -var="location=canadacentral" \
  -var="app_service_sku=P2v3" \
  -var="cosmos_consistency_level=Session" \
  -out=tfplan

terraform apply tfplan
```

### Step 5 — Configure Azure DevOps Variable Groups

In Azure DevOps, create a variable group named `saas-platform-{env}` containing:
- `ARM_CLIENT_ID` (secret)
- `ARM_CLIENT_SECRET` (secret)
- `ARM_SUBSCRIPTION_ID`
- `ARM_TENANT_ID`
- `TF_STATE_STORAGE_ACCOUNT`
- `TF_STATE_RESOURCE_GROUP`

### Step 6 — Import Pipelines into Azure DevOps

```bash
# Using Azure DevOps CLI
az devops configure --defaults organization=https://dev.azure.com/YOUR_ORG project=YOUR_PROJECT

# Create pipelines
az pipelines create --name "saas-build" --yaml-path azure-devops/pipelines/build.yml
az pipelines create --name "saas-deploy-dev" --yaml-path azure-devops/pipelines/deploy-dev.yml
az pipelines create --name "saas-deploy-staging" --yaml-path azure-devops/pipelines/deploy-staging.yml
az pipelines create --name "saas-deploy-prod" --yaml-path azure-devops/pipelines/deploy-prod.yml
```

### Step 7 — Configure Deployment Slots (Zero-Downtime)

App Service staging slots are created by Terraform automatically. After deployment to staging slot, swap is triggered by the pipeline:

```bash
# Manual slot swap (pipeline does this automatically)
az webapp deployment slot swap \
  --resource-group rg-saas-prod \
  --name app-saas-api-prod \
  --slot staging \
  --target-slot production
```

### Step 8 — Verify Application Insights

```bash
# Confirm all apps are sending telemetry
az monitor app-insights component show \
  --app ai-saas-platform-prod \
  --resource-group rg-saas-prod \
  --query "instrumentationKey"
```

### Step 9 — Validate Alerts

```bash
# List all alert rules in production
az monitor alert list \
  --resource-group rg-saas-prod \
  --query "[].{Name:name, Severity:severity, Enabled:enabled}"
```

## Configuration Reference

| Variable | Description | Default | Required |
|---|---|---|---|
| `environment` | Target environment: dev / qa / uat / demo / prod | — | Yes |
| `location` | Azure region | `canadacentral` | Yes |
| `resource_prefix` | Short prefix for all resource names | `saas` | Yes |
| `app_service_sku` | App Service Plan SKU (P1v3 / P2v3 / P3v3) | `P1v3` | No |
| `cosmos_consistency_level` | Cosmos DB consistency (Session / BoundedStaleness) | `Session` | No |
| `sql_sku` | Azure SQL SKU (GP_Gen5_2 / GP_Gen5_4) | `GP_Gen5_2` | No |
| `enable_multi_region` | Enable Cosmos geo-replication | `false` | No |
| `alert_email` | Email for monitoring action group | — | Yes |
| `key_vault_sku` | Key Vault SKU (standard / premium) | `standard` | No |

## Architecture Decisions

- **Why App Services over Kubernetes:** This platform is .NET + Functions on managed Azure compute — App Service Plan with Premium v3 gives auto-scaling, deployment slots, VNet integration, and managed TLS without cluster overhead. The right tool for the problem.
- **Why managed identity over service principal secrets:** App Settings referencing Key Vault secrets via managed identity means zero secret rotation risk. No credentials ever appear in configuration files or pipeline variables for application connections.
- **Why deployment slots over blue/green VMs:** App Service staging slots are atomic (traffic swap is near-instant), free on Premium plans, and allow smoke testing in the exact production configuration before traffic shifts.
- **Why Cosmos DB + SQL (not one or the other):** Multi-tenant SaaS has two patterns: tenant metadata and events (document model, Cosmos) and transactional business data (relational integrity, SQL). Forcing everything into one database type creates worse problems than managing both.
- **Why Log Analytics as the unified sink:** Forwarding all diagnostic logs (App Service, Functions, Service Bus, Cosmos, SQL) into a single Log Analytics workspace enables cross-service KQL queries for incident investigation. Application Insights is linked to the same workspace for end-to-end trace correlation.
- **Why five environments (Dev/QA/UAT/Demo/Prod):** Enterprise clients require Demo environments isolated from production. UAT gives the client's team a stable environment that doesn't get clobbered by QA runs. Terraform modules make this cost-free to reason about — all five use identical module calls with different variable inputs.

## Cost Estimate (Approximate — canadacentral)

| Resource | Dev/QA | UAT/Demo | Prod | Monthly Total |
|---|---|---|---|---|
| App Service Plan (P1v3 × 1) | ~$75/env | ~$75/env | P2v3 ~$150 | ~$450 |
| Azure Functions (Consumption) | ~$0-10 | ~$10 | ~$30-80 | ~$50-100 |
| Service Bus (Standard) | ~$10 | ~$10 | ~$25 | ~$55 |
| Cosmos DB (400 RU/s × 1) | ~$25 | ~$25 | ~$100-200 | ~$175-275 |
| Azure SQL (GP_Gen5_2) | ~$50 | ~$100 | ~$200 | ~$400 |
| Key Vault (Standard) | ~$5 | ~$5 | ~$5 | ~$25 |
| Application Insights + LA | included | included | ~$30-75 | ~$30-75 |
| Storage (state + blobs) | ~$5 | ~$5 | ~$15 | ~$25 |
| **Total** | | | | **~$1,210–$1,430/month** |

_All five environments running continuously. Dev/QA can be scheduled off-hours to reduce ~40% further._

## Environment Matrix

| Environment | Purpose | Deployment Gate | Terraform State |
|---|---|---|---|
| `dev` | Developer iteration | Auto on every PR merge | `dev.terraform.tfstate` |
| `qa` | QA automated tests | Auto on `develop` branch push | `qa.terraform.tfstate` |
| `uat` | Client acceptance testing | Manual approval required | `uat.terraform.tfstate` |
| `demo` | Sales / prospect demos | Manual approval required | `demo.terraform.tfstate` |
| `prod` | Live production | Manual approval + 2 sign-offs | `prod.terraform.tfstate` |

## Cleanup

```bash
# Destroy a specific environment (requires confirmation)
cd terraform
terraform destroy \
  -var="environment=dev" \
  -var="location=canadacentral"

# Or use the teardown script
chmod +x scripts/teardown.sh
./scripts/teardown.sh dev
```

> ⚠️ **Never run destroy against prod without notifying all stakeholders. The teardown script requires manual confirmation and will never auto-destroy prod.**

## Author

**Nauman Munir** — Senior DevOps & Cloud Engineer

- 🔗 [LinkedIn](https://www.linkedin.com/in/nauman-munir/)
- 💼 [Upwork](https://www.upwork.com/freelancers/~01bcb291153fc784dd?mp_source=share)
- 🐙 [GitHub](https://github.com/NaumanMunir9)

---
*Available for DevOps and Cloud Engineering engagements. Open to discussing your infrastructure challenges.*
