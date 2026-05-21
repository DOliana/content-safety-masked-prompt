targetScope = 'subscription'

@description('Name of the azd environment; used to compose resource names.')
param environmentName string

@minLength(1)
@description('Primary location for all resources.')
param location string

@description('Resource group name. Leave empty to default to "rg-<environmentName>".')
param resourceGroupName string = ''

@description('Model deployment name for the Foundry gpt-4o-mini deployment.')
param modelDeploymentName string = 'gpt-4o-mini'

@description('APIM SKU. BasicV2 provisions in minutes; Developer takes ~30-45 min.')
@allowed([
  'Developer'
  'BasicV2'
  'StandardV2'
])
param apimSku string = 'BasicV2'

var abbrs = loadJsonContent('./abbreviations.json')
var resourceToken = uniqueString(subscription().id, environmentName, location)
var tags = {
  'azd-env-name': environmentName
}

var rgName = empty(resourceGroupName) ? '${environmentName}-rg' : resourceGroupName

resource rg 'Microsoft.Resources/resourceGroups@2023-07-01' = {
  name: rgName
  location: location
  tags: tags
}

module foundry 'modules/foundry.bicep' = {
  scope: rg
  name: 'foundry'
  params: {
    name: '${abbrs.cognitiveServicesAccounts}aif-${resourceToken}'
    location: location
    deploymentName: modelDeploymentName
    modelName: 'gpt-4o-mini'
    modelVersion: '2024-07-18'
  }
}

module contentSafety 'modules/contentsafety.bicep' = {
  scope: rg
  name: 'contentSafety'
  params: {
    name: '${abbrs.cognitiveServicesAccounts}cs-${resourceToken}'
    location: location
  }
}

module apim 'modules/apim.bicep' = {
  scope: rg
  name: 'apim'
  params: {
    name: '${abbrs.apiManagementService}${resourceToken}'
    location: location
    sku: apimSku
    foundryEndpoint: foundry.outputs.endpoint
    contentSafetyEndpoint: contentSafety.outputs.endpoint
  }
}

module foundryRoleAssignment 'modules/role-assignment.bicep' = {
  scope: rg
  name: 'foundryRoleAssignment'
  params: {
    accountName: foundry.outputs.name
    principalId: apim.outputs.principalId
  }
}

module contentSafetyRoleAssignment 'modules/role-assignment.bicep' = {
  scope: rg
  name: 'contentSafetyRoleAssignment'
  params: {
    accountName: contentSafety.outputs.name
    principalId: apim.outputs.principalId
  }
}

// Outputs (consumed by notebooks via `azd env get-values` → .env)
output AZURE_LOCATION string = location
output AZURE_RESOURCE_GROUP string = rg.name

output AZURE_FOUNDRY_ENDPOINT string = foundry.outputs.endpoint
// Default deployment used by notebooks: the strict-filter one.
output AZURE_FOUNDRY_DEPLOYMENT string = foundry.outputs.deploymentNameStrict
output AZURE_FOUNDRY_DEPLOYMENT_OFF string = foundry.outputs.deploymentNameOff
output AZURE_FOUNDRY_DEPLOYMENT_STRICT string = foundry.outputs.deploymentNameStrict
output AZURE_FOUNDRY_API_VERSION string = '2024-10-21'

output AZURE_CONTENT_SAFETY_ENDPOINT string = contentSafety.outputs.endpoint

output AZURE_APIM_GATEWAY_URL string = apim.outputs.apimGatewayUrl
#disable-next-line outputs-should-not-contain-secrets
output AZURE_APIM_SUBSCRIPTION_KEY string = apim.outputs.subscriptionKey
output AZURE_APIM_GUARDED_PATH string = 'guarded'
output AZURE_APIM_PASSTHROUGH_PATH string = 'passthrough'
