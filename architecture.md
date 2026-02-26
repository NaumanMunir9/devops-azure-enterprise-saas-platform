# Architecture Diagrams — Azure Enterprise SaaS Platform

## 1. High-Level System Architecture

```mermaid
flowchart TB
    subgraph Clients["🌐 Clients"]
        WEB_CLIENT["🖥️ Web Browser"]
        MOBILE_CLIENT["📱 Mobile App"]
        B2B["🤝 B2B API Consumers"]
    end

    subgraph AzureEdge["🔀 Azure Edge & API Layer"]
        CDN["☁️ Azure Front Door / CDN"]
        APIM["🔀 API Management\n(rate limit, JWT auth, versioning)"]
    end

    subgraph Compute["⚙️ Compute — App Service Plan Premium v3"]
        WEB_APP["🌐 Web App\n(.NET / Angular frontend)"]
        API_APP["🔧 Core API\n(.NET Core microservices)"]
        FUNC_TRIGGER["⚡ Event-Triggered Functions\n(Service Bus triggers)"]
        FUNC_TIMER["⏰ Timer-Triggered Functions\n(scheduled jobs, reports)"]
        SLOTS["🔄 Staging Slots\n(zero-downtime swap)"]
    end

    subgraph Messaging["📨 Azure Service Bus"]
        NS["📬 Namespace (Standard)"]
        Q_ORDERS["📦 Queue: orders"]
        Q_NOTIF["🔔 Queue: notifications"]
        T_EVENTS["📡 Topic: domain-events\n(fanout to subscribers)"]
    end

    subgraph DataLayer["🗄️ Data Layer"]
        COSMOS["🌍 Cosmos DB\n(SQL API, multi-tenant partitioning)"]
        SQL_DB["🗃️ Azure SQL\n(relational, GP_Gen5)"]
        BLOB["📦 Blob Storage\n(documents, media uploads)"]
    end

    subgraph Security["🔒 Security & Identity"]
        KV["🔑 Key Vault\n(secrets, certs, conn strings)"]
        MIDID["🪪 User-Assigned Managed Identity"]
        AAD["👤 Azure AD\n(app registrations, RBAC)"]
        NSG["🛡️ NSG / VNet\n(service endpoint restrictions)"]
    end

    subgraph Observability["📊 Observability Stack"]
        AI["📈 Application Insights\n(traces, exceptions, perf)"]
        LA["📋 Log Analytics Workspace\n(all diagnostic logs)"]
        ALERTS["🚨 Azure Monitor Alerts"]
        DASH["📊 Azure Dashboard\n(per-environment)"]
        AG["📟 Action Group\n(email + webhook)"]
    end

    WEB_CLIENT --> CDN
    MOBILE_CLIENT --> APIM
    B2B --> APIM
    CDN --> WEB_APP
    APIM --> API_APP
    API_APP --> FUNC_TRIGGER
    API_APP --> NS
    NS --> Q_ORDERS
    NS --> Q_NOTIF
    NS --> T_EVENTS
    T_EVENTS --> FUNC_TRIGGER
    API_APP --> COSMOS
    API_APP --> SQL_DB
    FUNC_TRIGGER --> COSMOS
    FUNC_TIMER --> SQL_DB
    API_APP --> BLOB
    WEB_APP --> KV
    API_APP --> KV
    FUNC_TRIGGER --> KV
    KV --> MIDID
    MIDID --> AAD
    WEB_APP --> AI
    API_APP --> AI
    FUNC_TRIGGER --> AI
    FUNC_TIMER --> AI
    AI --> LA
    LA --> ALERTS
    ALERTS --> AG
    LA --> DASH
```

## 2. Kubernetes Namespace Layout — N/A (App Services platform)

_This platform uses Azure App Services and Functions (managed compute), not Kubernetes. Intentional: removes cluster management overhead for a .NET SaaS platform._

## 3. Multi-Environment Deployment Flow (Azure DevOps)

```mermaid
sequenceDiagram
    participant DEV as 👩‍💻 Developer
    participant PR as 📋 PR / Code Review
    participant BUILD as 🔨 Build Pipeline
    participant DEV_ENV as 🧪 Dev Environment
    participant QA_ENV as 🔬 QA Environment
    participant UAT_ENV as ✅ UAT Environment
    participant DEMO_ENV as 🎯 Demo Environment
    participant PROD_ENV as 🚀 Production

    DEV->>PR: Push feature branch
    PR->>BUILD: Merge to develop triggers build
    BUILD->>BUILD: dotnet build + test
    BUILD->>BUILD: Terraform validate + tfsec
    BUILD->>DEV_ENV: Auto-deploy to Dev
    DEV_ENV->>QA_ENV: Auto-promote on develop push
    QA_ENV->>QA_ENV: Automated test suite runs
    QA_ENV-->>DEV: Notify pass/fail
    DEV->>UAT_ENV: Manual approval gate required
    UAT_ENV-->>DEV: Client acceptance sign-off
    DEV->>DEMO_ENV: Manual approval gate required
    DEV->>PROD_ENV: Manual approval (2 sign-offs)
    PROD_ENV->>PROD_ENV: Deploy to staging slot
    PROD_ENV->>PROD_ENV: Smoke tests on staging slot
    PROD_ENV->>PROD_ENV: Atomic slot swap (zero-downtime)
    PROD_ENV-->>DEV: ✅ Deployment complete
```

## 4. Terraform Module Dependencies

```mermaid
flowchart LR
    subgraph Root["📁 Root Module"]
        ROOT["main.tf\nvariables.tf\nversions.tf\noutputs.tf"]
    end

    subgraph MOD_SECURITY["🔒 Module: security\n(Key Vault + Managed Identity + AAD)"]
        KV_MOD["Key Vault\nManaged Identity\nAAD App Registration\nRBAC assignments"]
    end

    subgraph MOD_DATA["🗄️ Module: data\n(Cosmos DB + SQL + Storage)"]
        DATA_MOD["Cosmos DB Account\nCosmos Database + Containers\nAzure SQL Server\nSQL Database\nBlob Storage\n→ conn strings → Key Vault"]
    end

    subgraph MOD_MESSAGING["📨 Module: messaging\n(Service Bus)"]
        MSG_MOD["Service Bus Namespace\nQueues (orders, notifications)\nTopics + Subscriptions\nSAS Policies\n→ conn strings → Key Vault"]
    end

    subgraph MOD_COMPUTE["⚙️ Module: app-services\n(App Service + Functions)"]
        COMP_MOD["App Service Plan (P1v3-P3v3)\nWeb App (.NET)\nCore API (.NET Core)\nFunction App (Consumption)\nStaging Slots\nKey Vault references\nApp Insights integration"]
    end

    subgraph MOD_OBS["📊 Module: observability\n(Monitoring)"]
        OBS_MOD["Log Analytics Workspace\nApplication Insights\nDiagnostic Settings\nMetric Alerts\nAction Groups\nAzure Dashboard"]
    end

    ROOT --> MOD_SECURITY
    ROOT --> MOD_OBS
    MOD_SECURITY --> MOD_DATA
    MOD_SECURITY --> MOD_MESSAGING
    MOD_SECURITY --> MOD_COMPUTE
    MOD_OBS --> MOD_COMPUTE
    MOD_DATA --> MOD_COMPUTE
    MOD_MESSAGING --> MOD_COMPUTE
```

## 5. Key Vault Secret Resolution Flow (Zero-Credential App Settings)

```mermaid
sequenceDiagram
    participant APP as ⚙️ App Service / Function
    participant MSI as 🪪 Managed Identity (system)
    participant AAD as 👤 Azure AD
    participant KV as 🔑 Key Vault
    participant CONFIG as 📋 App Configuration

    Note over APP,CONFIG: At app startup — no secrets in environment variables
    APP->>MSI: Request AAD token (MSI endpoint)
    MSI->>AAD: Exchange for access token
    AAD-->>MSI: Bearer token (Key Vault scope)
    MSI-->>APP: Access token

    APP->>CONFIG: Read App Setting: @Microsoft.KeyVault(SecretUri=...)
    CONFIG->>KV: Resolve secret using bearer token
    KV-->>CONFIG: Secret value (conn string, API key, etc.)
    CONFIG-->>APP: Resolved value injected as env var

    Note over APP: App runs — no credential ever touches disk or logs
```

## 6. Azure Service Bus Event Flow

```mermaid
flowchart LR
    subgraph Producers["📤 Event Producers"]
        API1["🔧 Core API\n(order created)"]
        API2["🔧 Core API\n(user registered)"]
        FUNC1["⚡ Function\n(scheduled batch)"]
    end

    subgraph ServiceBus["📨 Azure Service Bus Namespace"]
        subgraph Queues["📬 Point-to-Point Queues"]
            Q1["Queue: orders\n(at-least-once, 5min lock)"]
            Q2["Queue: notifications\n(email/push dispatch)"]
        end
        subgraph Topics["📡 Pub/Sub Topics"]
            T1["Topic: domain-events"]
            S1["Subscription: audit-log\n(filter: all)"]
            S2["Subscription: analytics\n(filter: completed)"]
            S3["Subscription: webhooks\n(filter: customer.*)")"]
        end
    end

    subgraph Consumers["📥 Event Consumers"]
        FUNC2["⚡ Function: order-processor"]
        FUNC3["⚡ Function: notification-sender"]
        FUNC4["⚡ Function: audit-logger"]
        FUNC5["⚡ Function: analytics-sink"]
    end

    API1 --> Q1
    API2 --> Q2
    API1 --> T1
    API2 --> T1
    FUNC1 --> T1
    Q1 --> FUNC2
    Q2 --> FUNC3
    T1 --> S1 --> FUNC4
    T1 --> S2 --> FUNC5
    T1 --> S3
```

## 7. Network Security Layers

```mermaid
flowchart TB
    subgraph PublicInternet["🌐 Public Internet"]
        USERS["Users / API Clients"]
    end

    subgraph AzureFrontDoor["☁️ Azure Front Door / CDN (Layer 7)"]
        AFD["WAF Policy\nGeo-filtering\nDDoS protection\nHTTPS only"]
    end

    subgraph VNet["🛡️ Virtual Network (10.0.0.0/16)"]
        subgraph AppSubnet["App Services Subnet (10.0.1.0/24)"]
            APPS["App Service Plan\n(VNet Integration)"]
        end
        subgraph DataSubnet["Data Subnet (10.0.2.0/24)"]
            SQL_PE["SQL Private Endpoint"]
            COSMOS_PE["Cosmos DB Private Endpoint"]
            KV_PE["Key Vault Private Endpoint"]
            SB_PE["Service Bus Private Endpoint"]
        end
        subgraph MgmtSubnet["Management Subnet (10.0.3.0/24)"]
            BASTION["Azure Bastion\n(no public SSH/RDP)"]
        end
        NSG1["🛡️ NSG: deny-all default\n+ allow-443-from-AFD\n+ allow-data-from-apps"]
    end

    USERS --> AFD
    AFD --> APPS
    APPS --> SQL_PE
    APPS --> COSMOS_PE
    APPS --> KV_PE
    APPS --> SB_PE
    NSG1 -. governs .-> AppSubnet
    NSG1 -. governs .-> DataSubnet
```
