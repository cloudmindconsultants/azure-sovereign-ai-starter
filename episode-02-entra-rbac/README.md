# Episode 02 — Kill Azure OpenAI API Keys Forever (Entra ID RBAC, Managed Identity & Deny Policy)

**Authored by Cloudmind Engineering (`Cloudmind Consultants Ltd`)**

Companion Bicep template and SDK samples for **Episode 02** on the [Cloudmind Consultants YouTube channel (`@CloudmindConsultants`)](https://www.youtube.com/@CloudmindConsultants).

---

## What This Module Deploys

1. **User-Assigned Managed Identity (`id-cloudmind-ai-lab-uksouth`)** — decouples identity lifecycle from App Service, Container Apps, or AKS compute so blue/green replacements never drop RBAC permissions.
2. **Locked-Down Azure OpenAI Account (`Microsoft.CognitiveServices/accounts@2024-10-01`)**:
   - `customSubDomainName` set explicitly (mandatory for Microsoft Entra ID bearer token auth).
   - `disableLocalAuth: true` — permanently disables both primary and secondary API keys.
   - `publicNetworkAccess: 'Disabled'` — enforces Private Link isolation from Episode 01.
3. **Least-Privilege RBAC Assignment (`Microsoft.Authorization/roleAssignments`)**:
   - Assigns **`Cognitive Services OpenAI User`** (`5e0bd9bd-7b93-4f28-af87-19fc36ad61bd`) scoped strictly to the Azure OpenAI resource (never Subscription Contributor).
   - Sets `principalType: 'ServicePrincipal'` to prevent Entra ID replication race conditions during CI/CD deployments.
4. **Preventative Azure Policy Guardrail (`Microsoft.Authorization/policyAssignments`)**:
   - Assigns built-in Policy `71ef260a-8f18-47b7-abcb-62d0673d94dc` (*Azure AI Services resources should have key access disabled*) with `effect: 'Deny'`.

---

## Least-Privilege Role Matrix

| Role | Role Definition ID | Scope | Verdict |
| :--- | :--- | :--- | :--- |
| **Cognitive Services OpenAI User** | `5e0bd9bd-7b93-4f28-af87-19fc36ad61bd` | OpenAI account only | **Use for application Managed Identities** (inference calls only) |
| **Cognitive Services OpenAI Contributor** | `a001fd3d-188f-4b5d-821b-7da978bf7442` | OpenAI account | CI/CD deployment principals only (can manage model deployments) |
| **Cognitive Services Contributor** | `25fbc0a9-bd7c-42a3-aa1a-3b75d497ee68` | Resource group / account | **Avoid for apps** — can call `listKeys` or toggle `disableLocalAuth` |

---

## Quick Validation & Deployment (`Azure CLI`)

```bash
# 1. Validate Bicep compilation locally (no Azure deployment required)
az bicep build --file main.bicep --stdout > /dev/null
az bicep build-params --file main.bicepparam --stdout > /dev/null

# 2. Preview deployment in UK South
az group create --name rg-cloudmind-ai-lab --location uksouth
az deployment group what-if \
  --resource-group rg-cloudmind-ai-lab \
  --template-file main.bicep \
  --parameters main.bicepparam

# 3. Deploy
az deployment group create \
  --resource-group rg-cloudmind-ai-lab \
  --template-file main.bicep \
  --parameters main.bicepparam
```

---

## Verify API Keys Are Rejected

```bash
# Should fail with AuthenticationTypeDisabled
az cognitiveservices account keys list \
  --resource-group rg-cloudmind-ai-lab \
  --name <your-openai-account-name>

# Should return HTTP 401 PermissionDenied / local auth disabled
curl -i -X POST "https://<your-openai-account-name>.openai.azure.com/openai/deployments/<deployment>/chat/completions?api-version=2024-10-21" \
  -H "Content-Type: application/json" \
  -H "api-key: fake-key-test" \
  -d '{"messages":[{"role":"user","content":"ping"}]}'
```

---

## SDK Samples (Zero Keys in `.env`)

- Python: [`samples/chat_entra_auth.py`](./samples/chat_entra_auth.py) (`DefaultAzureCredential` + `get_bearer_token_provider`)
- TypeScript: [`samples/chat_entra_auth.ts`](./samples/chat_entra_auth.ts) (`DefaultAzureCredential` + `getBearerTokenProvider`)

Required environment variables:

```bash
AZURE_OPENAI_ENDPOINT="https://<your-openai-account-name>.openai.azure.com/"
AZURE_OPENAI_DEPLOYMENT="gpt-4o-mini"
# Set on Azure compute when using User-Assigned Managed Identity:
AZURE_CLIENT_ID="<managedIdentityClientId>"
```

---

- **Watch on YouTube:** [Cloudmind Consultants (`@CloudmindConsultants`)](https://www.youtube.com/@CloudmindConsultants)
- **Need an Enterprise Azure AI Architecture Build or ISO/IEC 42001 Readiness Audit?** [Cloudmind Consultants Ltd](https://cloudmindconsultants.co.uk/) (`contact@cloudmindconsultants.co.uk`)
