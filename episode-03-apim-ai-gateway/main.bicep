targetScope = 'resourceGroup'

@description('Primary sovereign Azure region (Priority 1 backend + APIM gateway).')
@allowed([
  'uksouth'
  'ukwest'
])
param primaryLocation string = 'uksouth'

@description('Secondary in-country UK failover region (Priority 2 backend).')
@allowed([
  'uksouth'
  'ukwest'
])
param failoverLocation string = 'ukwest'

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

@description('APIM publisher display name.')
param publisherName string = 'Cloudmind Engineering'

@description('APIM publisher notification email.')
param publisherEmail string = 'engineering@cloudmindconsultants.co.uk'

// Built-in Role: Cognitive Services OpenAI User (inference only)
var openAiUserRoleId = '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd'

var uniqueSuffix = take(uniqueString(resourceGroup().id, workloadName, environmentName), 6)
var logAnalyticsName = 'log-${workloadName}-${environmentName}-${primaryLocation}'
var appInsightsName = 'appi-${workloadName}-${environmentName}-${primaryLocation}'
var apimName = 'apim-${workloadName}-${environmentName}-${uniqueSuffix}'
var openAiPrimaryName = 'oai-${workloadName}-${primaryLocation}-${uniqueSuffix}'
var openAiSecondaryName = 'oai-${workloadName}-${failoverLocation}-${uniqueSuffix}'

var tags = {
  ManagedBy: 'Cloudmind-Engineering'
  Workload: workloadName
  Environment: environmentName
  DataResidency: 'UK-Sovereign'
}

// 1. Observability Workspace & Application Insights for FinOps Token Metrics
resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: logAnalyticsName
  location: primaryLocation
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
  }
}

resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: appInsightsName
  location: primaryLocation
  tags: tags
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: logAnalytics.id
  }
}

// 2. Dual Sovereign UK Azure OpenAI Accounts (Keys Disabled, Private Network Only)
resource ukSouthOpenAi 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: openAiPrimaryName
  location: primaryLocation
  tags: tags
  kind: 'OpenAI'
  sku: {
    name: 'S0'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    customSubDomainName: openAiPrimaryName
    publicNetworkAccess: 'Disabled'
    disableLocalAuth: true
  }
}

resource ukWestOpenAi 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: openAiSecondaryName
  location: failoverLocation
  tags: tags
  kind: 'OpenAI'
  sku: {
    name: 'S0'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    customSubDomainName: openAiSecondaryName
    publicNetworkAccess: 'Disabled'
    disableLocalAuth: true
  }
}

// 3. Azure API Management Enterprise AI Gateway (StandardV2 / VNet-ready)
resource apim 'Microsoft.ApiManagement/service@2024-05-01' = {
  name: apimName
  location: primaryLocation
  tags: tags
  sku: {
    name: 'StandardV2'
    capacity: 1
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    publisherName: publisherName
    publisherEmail: publisherEmail
  }
}

// 4. Zero-Key Entra ID RBAC: APIM Managed Identity -> OpenAI User across both UK regions
resource apimPrimaryRbac 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: ukSouthOpenAi
  name: guid(ukSouthOpenAi.id, apim.id, openAiUserRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', openAiUserRoleId)
    principalId: apim.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

resource apimFailoverRbac 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: ukWestOpenAi
  name: guid(ukWestOpenAi.id, apim.id, openAiUserRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', openAiUserRoleId)
    principalId: apim.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

// 5. Application Insights Logger for FinOps Token Metrics & Privacy-Safe Diagnostics
resource apimLogger 'Microsoft.ApiManagement/service/loggers@2024-05-01' = {
  parent: apim
  name: 'appinsights-ai-gateway'
  properties: {
    loggerType: 'applicationInsights'
    resourceId: appInsights.id
    credentials: {
      instrumentationKey: appInsights.properties.InstrumentationKey
    }
  }
}

// 6. Circuit-Breaker Backends + Priority Failover Pool (UK South Priority 1 -> UK West Priority 2)
resource ukSouthBackend 'Microsoft.ApiManagement/service/backends@2024-05-01' = {
  parent: apim
  name: 'openai-uksouth-primary'
  properties: {
    description: 'Primary sovereign Azure OpenAI backend in UK South'
    url: '${ukSouthOpenAi.properties.endpoint}openai'
    protocol: 'http'
    circuitBreaker: {
      rules: [
        {
          name: 'trip-on-429-or-5xx'
          failureCondition: {
            count: 3
            interval: 'PT1M'
            statusCodeRanges: [
              {
                min: 429
                max: 429
              }
              {
                min: 500
                max: 503
              }
            ]
          }
          tripDuration: 'PT1M'
          acceptRetryAfter: true
        }
      ]
    }
  }
}

resource ukWestBackend 'Microsoft.ApiManagement/service/backends@2024-05-01' = {
  parent: apim
  name: 'openai-ukwest-failover'
  properties: {
    description: 'Secondary in-boundary UK West failover backend'
    url: '${ukWestOpenAi.properties.endpoint}openai'
    protocol: 'http'
    circuitBreaker: {
      rules: [
        {
          name: 'trip-on-429-or-5xx'
          failureCondition: {
            count: 3
            interval: 'PT1M'
            statusCodeRanges: [
              {
                min: 429
                max: 429
              }
              {
                min: 500
                max: 503
              }
            ]
          }
          tripDuration: 'PT1M'
          acceptRetryAfter: true
        }
      ]
    }
  }
}

resource ukOpenAiPool 'Microsoft.ApiManagement/service/backends@2024-05-01' = {
  parent: apim
  name: 'uk-sovereign-openai-pool'
  properties: {
    description: 'In-country UK failover pool: UK South (Priority 1) -> UK West (Priority 2)'
    type: 'Pool'
    pool: {
      services: [
        {
          id: ukSouthBackend.id
          priority: 1
          weight: 1
        }
        {
          id: ukWestBackend.id
          priority: 2
          weight: 1
        }
      ]
    }
  }
}

// 7. Azure OpenAI Gateway API, Policy & Privacy-Safe Diagnostics (0-byte request/response body logging)
resource openAiApi 'Microsoft.ApiManagement/service/apis@2024-05-01' = {
  parent: apim
  name: 'azure-openai'
  properties: {
    displayName: 'Sovereign Azure OpenAI Gateway'
    path: 'openai'
    protocols: [
      'https'
    ]
    subscriptionRequired: true
    subscriptionKeyParameterNames: {
      header: 'api-key'
      query: 'subscription-key'
    }
  }
}

resource openAiWildcardOperation 'Microsoft.ApiManagement/service/apis/operations@2024-05-01' = {
  parent: openAiApi
  name: 'openai-post-wildcard'
  properties: {
    displayName: 'OpenAI Inference Proxy'
    method: 'POST'
    urlTemplate: '/*'
  }
}

resource openAiPolicy 'Microsoft.ApiManagement/service/apis/policies@2024-05-01' = {
  parent: openAiApi
  name: 'policy'
  dependsOn: [
    ukOpenAiPool
    apimLogger
  ]
  properties: {
    format: 'rawxml'
    value: loadTextContent('./policies/ai-gateway-policy.xml')
  }
}

resource openAiPrivacySafeDiag 'Microsoft.ApiManagement/service/apis/diagnostics@2024-05-01' = {
  parent: openAiApi
  name: 'applicationinsights'
  properties: {
    alwaysLog: 'allErrors'
    loggerId: apimLogger.id
    logClientIp: false
    sampling: {
      samplingType: 'fixed'
      percentage: 100
    }
    frontend: {
      request: {
        body: {
          bytes: 0
        }
      }
      response: {
        body: {
          bytes: 0
        }
      }
    }
    backend: {
      request: {
        body: {
          bytes: 0
        }
      }
      response: {
        body: {
          bytes: 0
        }
      }
    }
  }
}

// 8. Per-Department APIM Subscriptions for Isolated TPM Quotas & Chargeback Attribution
resource engineeringSub 'Microsoft.ApiManagement/service/subscriptions@2024-05-01' = {
  parent: apim
  name: 'dept-engineering'
  properties: {
    displayName: 'Department - Engineering'
    scope: openAiApi.id
    state: 'active'
  }
}

resource financeSub 'Microsoft.ApiManagement/service/subscriptions@2024-05-01' = {
  parent: apim
  name: 'dept-finance'
  properties: {
    displayName: 'Department - Finance'
    scope: openAiApi.id
    state: 'active'
  }
}

@description('APIM AI Gateway base URL for internal OpenAI clients.')
output apimGatewayUrl string = '${apim.properties.gatewayUrl}/openai'

@description('Primary UK South Azure OpenAI endpoint.')
output ukSouthEndpoint string = ukSouthOpenAi.properties.endpoint

@description('Secondary UK West failover Azure OpenAI endpoint.')
output ukWestEndpoint string = ukWestOpenAi.properties.endpoint

@description('Resource ID of the APIM UK failover backend pool.')
output backendPoolId string = ukOpenAiPool.id
