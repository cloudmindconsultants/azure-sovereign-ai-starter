import { DefaultAzureCredential, getBearerTokenProvider } from "@azure/identity";
import { AzureOpenAI } from "openai";

// Works locally via `az login` and in Azure via User-Assigned Managed Identity (`AZURE_CLIENT_ID`)
const credential = new DefaultAzureCredential();
const scope = "https://cognitiveservices.azure.com/.default";
const azureADTokenProvider = getBearerTokenProvider(credential, scope);

const client = new AzureOpenAI({
  endpoint: process.env.AZURE_OPENAI_ENDPOINT!,
  azureADTokenProvider,
  apiVersion: "2024-10-21",
});

async function main(): Promise<void> {
  const response = await client.chat.completions.create({
    model: process.env.AZURE_OPENAI_DEPLOYMENT!,
    messages: [
      { role: "system", content: "You are a concise UK cloud engineering assistant." },
      { role: "user", content: "Summarise why Entra ID RBAC eliminates static AI key sprawl." },
    ],
    temperature: 0.2,
  });

  console.log(response.choices[0]?.message?.content);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
