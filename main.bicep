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

var uniqueSuffix = take(uniqueString(resourceGroup().id, workloadName, environmentName), 6)
var vnetName = 'vnet-${workloadName}-${environmentName}-${location}'
var openAiName = 'oai-${workloadName}-${environmentName}-${uniqueSuffix}'
var privateEndpointName = 'pe-${openAiName}'

var tags = {
  ManagedBy: 'Cloudmind-Engineering'
  Workload: workloadName
  Environment: environmentName
  DataResidency: 'UK-Sovereign'
}

resource vnet 'Microsoft.Network/virtualNetworks@2023-11-01' = {
  name: vnetName
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.20.0.0/16'
      ]
    }
    subnets: [
      {
        name: 'snet-app-integration'
        properties: {
          addressPrefix: '10.20.1.0/24'
          delegations: [
            {
              name: 'delegation-appservice'
              properties: {
                serviceName: 'Microsoft.Web/serverFarms'
              }
            }
          ]
        }
      }
      {
        name: 'snet-private-endpoints'
        properties: {
          addressPrefix: '10.20.2.0/24'
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
    ]
  }
}

resource privateDnsZone 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: 'privatelink.openai.azure.com'
  location: 'global'
  tags: tags
}

resource privateDnsZoneLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: privateDnsZone
  name: 'link-${vnetName}'
  location: 'global'
  properties: {
    virtualNetwork: {
      id: vnet.id
    }
    registrationEnabled: false
  }
}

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
    customSubDomainName: openAiName
    publicNetworkAccess: 'Disabled'
    disableLocalAuth: true
  }
}

resource openAiPrivateEndpoint 'Microsoft.Network/privateEndpoints@2023-11-01' = {
  name: privateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: {
      id: vnet.properties.subnets[1].id
    }
    privateLinkServiceConnections: [
      {
        name: 'plsc-${openAiName}'
        properties: {
          privateLinkServiceId: openAiAccount.id
          groupIds: [
            'account'
          ]
        }
      }
    ]
  }
}

resource openAiPrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-11-01' = {
  parent: openAiPrivateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'privatelink-openai-azure-com'
        properties: {
          privateDnsZoneId: privateDnsZone.id
        }
      }
    ]
  }
}

@description('Private-only Azure OpenAI endpoint FQDN.')
output openAiEndpoint string = openAiAccount.properties.endpoint

@description('Resource ID of the locked-down Azure OpenAI account.')
output openAiResourceId string = openAiAccount.id

@description('Resource ID of the Azure OpenAI Private Endpoint.')
output privateEndpointId string = openAiPrivateEndpoint.id

@description('Resource ID of the Sovereign AI Virtual Network.')
output virtualNetworkId string = vnet.id
