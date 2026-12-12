# Sovereign Azure AI Private Endpoint Starter (Bicep)

**Authored by Cloudmind Engineering (`Cloudmind Consultants Ltd`)**

A minimal, production-aligned Azure Bicep starter template that deploys a **locked-down Azure OpenAI account in UK South** with zero public internet exposure and zero static API keys.

---

## Why This Starter Exists

Most enterprise Azure OpenAI proof-of-concepts fail their first CISO or Data Protection Officer review for three avoidable reasons:

1. **Public endpoint left open** (`publicNetworkAccess: 'Enabled'`)
2. **Static API keys active** (`disableLocalAuth: false`), leading to shared `.env` secrets with no Entra ID audit trail
3. **Unlinked Private DNS**, causing internal VNet workloads to fail name resolution once public access is blocked

This starter eliminates all three out of the box.

---

## What It Deploys

- **Virtual Network (`10.20.0.0/16`)** restricted to `uksouth` or `ukwest`:
  - `snet-app-integration` (`10.20.1.0/24`) delegated to `Microsoft.Web/serverFarms`
  - `snet-private-endpoints` (`10.20.2.0/24`) with `privateEndpointNetworkPolicies: 'Disabled'`
- **Private DNS Zone (`privatelink.openai.azure.com`)** linked to the VNet (`registrationEnabled: false`)
- **Azure OpenAI Account (`Microsoft.CognitiveServices/accounts`, `kind: 'OpenAI'`)** configured with:
  - `publicNetworkAccess: 'Disabled'`
  - `disableLocalAuth: true` (Entra ID RBAC only — API keys disabled)
  - System-Assigned Managed Identity
- **Private Endpoint + Private DNS Zone Group** mapping the OpenAI subdomain directly to an RFC1918 private IP inside `snet-private-endpoints`

---

## Quick Deployment (`Azure CLI`)

```bash
# 1. Create a UK South resource group
az group create \
  --name rg-cloudmind-ai-lab \
  --location uksouth

# 2. Preview changes safely with what-if
az deployment group what-if \
  --resource-group rg-cloudmind-ai-lab \
  --template-file main.bicep \
  --parameters main.bicepparam

# 3. Deploy the sovereign AI foundation
az deployment group create \
  --resource-group rg-cloudmind-ai-lab \
  --template-file main.bicep \
  --parameters main.bicepparam
```

---

## YouTube Series Index

| Episode | Topic | Starter Folder |
| :--- | :--- | :--- |
| **Episode 01** | Why Your Azure OpenAI Deployment Is Still Exposed (UK South Private Endpoint & Private DNS) | [Root (`./main.bicep`)](./main.bicep) |
| **Episode 02** | Kill Azure OpenAI API Keys Forever: Entra ID RBAC, Managed Identity & Deny Policy | [`./episode-02-entra-rbac`](./episode-02-entra-rbac/README.md) |
| **Episode 03** | Azure APIM as an Enterprise AI Gateway: Token Limits, UK Failover & Chargeback | [`./episode-03-apim-ai-gateway`](./episode-03-apim-ai-gateway/README.md) |

---

## Architecture Walkthrough & Next Steps

- **Watch the Step-by-Step Walkthrough on YouTube:** [Cloudmind Consultants (`@CloudmindConsultants`)](https://www.youtube.com/@CloudmindConsultants)
- **Need an Enterprise Azure AI Build, Drawing Intelligence (ArchiveIQ™), or ISO/IEC 42001 Readiness Audit?** [Cloudmind Consultants Ltd](https://cloudmindconsultants.co.uk/) (`contact@cloudmindconsultants.co.uk`)
