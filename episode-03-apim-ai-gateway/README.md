# Episode 03 — Azure APIM as an Enterprise AI Gateway (Token Limits, UK Failover & Chargeback)

**Authored by Cloudmind Engineering (`Cloudmind Consultants Ltd`)**

Companion Bicep template, APIM XML policy, and FinOps KQL query for **Episode 03** on the [Cloudmind Consultants YouTube channel (`@CloudmindConsultants`)](https://www.youtube.com/@CloudmindConsultants).

---

## Architecture Highlights

1. **Zero-Key Gateway to Backend (`authentication-managed-identity`):**
   - Azure API Management acquires Entra ID tokens scoped to `https://cognitiveservices.azure.com` using its System-Assigned Managed Identity and holds **`Cognitive Services OpenAI User`** (`5e0bd9bd-7b93-4f28-af87-19fc36ad61bd`) on both UK backends (`disableLocalAuth: true`).
2. **Per-Department Token Governance (`azure-openai-token-limit`):**
   - Prevents a single runaway agent or noisy department (`dept-engineering`) from exhausting shared TPM quota for `dept-finance`, returning `HTTP 429 Too Many Requests` + `Retry-After` strictly to the offending caller.
3. **In-Boundary UK South ↔ UK West Failover (`circuitBreaker` + `Pool` + `<retry>`):**
   - `openai-uksouth-primary` (`Priority 1`) and `openai-ukwest-failover` (`Priority 2`) sit behind `uk-sovereign-openai-pool`.
   - Circuit breakers trip after 3 `429` or `500–503` failures in 1 minute (respecting `acceptRetryAfter: true`), while `<forward-request buffer-request-body="true" />` replays POST payloads transparently to UK West without ever leaving UK data residency.
4. **FinOps Chargeback (`azure-openai-emit-token-metric` + KQL):**
   - Emits `Prompt Tokens`, `Completion Tokens`, and `Total Tokens` to Application Insights tagged with `Department` and `Subscription ID` (see [`samples/finops-chargeback.kql`](./samples/finops-chargeback.kql)).
5. **Privacy-Safe Audit Logging (`applicationinsights` diagnostic):**
   - Sets `bytes: 0` on frontend and backend request/response bodies and `logClientIp: false` so unredacted PII prompts never land in logs.

---

## Quick Local Validation (`Azure CLI`)

```bash
# Validate Bicep and params compilation locally (no Azure deployment required)
az bicep build --file main.bicep --stdout > /dev/null
az bicep build-params --file main.bicepparam --stdout > /dev/null

# Preview deployment in UK South
az group create --name rg-cloudmind-ai-lab --location uksouth
az deployment group what-if \
  --resource-group rg-cloudmind-ai-lab \
  --template-file main.bicep \
  --parameters main.bicepparam
```

---

## Verify Token Limit Headers & Failover (`curl`)

```bash
curl -i -X POST "<apimGatewayUrl>/deployments/gpt-4o-mini/chat/completions?api-version=2024-10-21" \
  -H "Content-Type: application/json" \
  -H "api-key: <dept-engineering-subscription-key>" \
  -d '{"messages":[{"role":"user","content":"Ping UK AI Gateway"}]}'
```

Inspect returned headers on every response:
- `x-remaining-tokens`: Remaining department TPM allowance for the current window
- `x-tokens-consumed`: Tokens deducted from the caller's subscription bucket
- `Retry-After`: Emitted when `HTTP 429 Too Many Requests` is enforced cleanly at the gateway

---

- **Watch on YouTube:** [Cloudmind Consultants (`@CloudmindConsultants`)](https://www.youtube.com/@CloudmindConsultants)
- **Need an Enterprise Azure AI Gateway Build or ISO/IEC 42001 Readiness Audit?** [Cloudmind Consultants Ltd](https://cloudmindconsultants.co.uk/) (`contact@cloudmindconsultants.co.uk`)
