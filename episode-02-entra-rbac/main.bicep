targetScope = 'resourceGroup'

@description('Primary sovereign Azure region for deployment.')
@allowed([
  'uksouth'
  'ukwest'
])
param location string = 'uksouth'

@description('Short workload identifier used in resource naming.')
@minLength(3)
@maxLength(16)
param workloadName string = 'cloudmind-ai'

@description('Environment suffix (e.g. lab, dev, prod).')
@allowed([
  'lab'
  'dev'
  'test'
  'prod'
])
param environmentName string = 'lab'

@description('Assign the built-in Azure Policy to deny deployments where local authentication (API keys) remains enabled.')
param assignDenyPolicy bool = true

// Built-in Role: Cognitive Services OpenAI User (inference only, zero key/model management)
var openAiUserRoleId = '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd'

// Built-in Policy: Azure AI Services resources should have key access disabled (disable local authentication)
var disableLocalAuthPolicyId = '/providers/Microsoft.Authorization/policyDefinitions/71ef260a-8f18-47b7-abcb-62d0673d94dc'

var uniqueSuffix = take(uniqueString(resourceGroup().id, workloadName, environmentName), 6)
var identityName = 'id-${workloadName}-${environmentName}-${location}'
var openAiName = 'oai-${workloadName}-${environmentName}-${uniqueSuffix}'

var tags = {
  ManagedBy: 'Cloudmind-Engineering'
  Workload: workloadName
  Environment: environmentName
  DataResidency: 'UK-Sovereign'
}

// 1. User-Assigned Managed Identity for your application workload
resource appIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: identityName
  location: location
  tags: tags
}

// 2. Azure OpenAI Account with API keys permanently disabled and private networking enforced
resource openAiAccount 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: openAiName
  location: location
  tags: tags
  kind: 'OpenAI'
  sku: {
    name: 'S0'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    // customSubDomainName is mandatory for Microsoft Entra ID token authentication
    customSubDomainName: openAiName
    publicNetworkAccess: 'Disabled'
    disableLocalAuth: true
  }
}

// 3. Least-Privilege RBAC: Cognitive Services OpenAI User scoped strictly to this account
resource openAiUserAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: openAiAccount
  name: guid(openAiAccount.id, appIdentity.id, openAiUserRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', openAiUserRoleId)
    principalId: appIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

// 4. Guardrail Policy: Deny any future deployment in this resource group that leaves local auth enabled
resource denyLocalAuthPolicy 'Microsoft.Authorization/policyAssignments@2024-04-01' = if (assignDenyPolicy) {
  name: 'deny-ai-local-auth-${workloadName}'
  properties: {
    displayName: 'Deny Azure AI Services local authentication (API keys)'
    policyDefinitionId: disableLocalAuthPolicyId
    enforcementMode: 'Default'
    parameters: {
      effect: {
        value: 'Deny'
      }
    }
  }
}

@description('Custom-subdomain Azure OpenAI endpoint required for Entra ID authentication.')
output openAiEndpoint string = openAiAccount.properties.endpoint

@description('Resource ID of the locked-down Azure OpenAI account.')
output openAiResourceId string = openAiAccount.id

@description('Client ID of the User-Assigned Managed Identity (set as AZURE_CLIENT_ID on compute).')
output managedIdentityClientId string = appIdentity.properties.clientId

@description('Principal (Object) ID of the User-Assigned Managed Identity.')
output managedIdentityPrincipalId string = appIdentity.properties.principalId

@description('Resource ID of the least-privilege Cognitive Services OpenAI User assignment.')
output roleAssignmentId string = openAiUserAssignment.id
