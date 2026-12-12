"""Azure OpenAI inference using Microsoft Entra ID RBAC (zero API keys)."""

import os
from azure.identity import DefaultAzureCredential, get_bearer_token_provider
from openai import AzureOpenAI

# Works locally via `az login` and in Azure via Managed Identity (`AZURE_CLIENT_ID` optional for UAMI)
credential = DefaultAzureCredential()
token_provider = get_bearer_token_provider(
    credential,
    "https://cognitiveservices.azure.com/.default",
)

client = AzureOpenAI(
    azure_endpoint=os.environ["AZURE_OPENAI_ENDPOINT"],
    azure_ad_token_provider=token_provider,
    api_version="2024-10-21",
)

response = client.chat.completions.create(
    model=os.environ["AZURE_OPENAI_DEPLOYMENT"],
    messages=[
        {"role": "system", "content": "You are a concise UK cloud engineering assistant."},
        {"role": "user", "content": "Summarise why disableLocalAuth improves ISO/IEC 42001 compliance."},
    ],
    temperature=0.2,
)

print(response.choices[0].message.content)
