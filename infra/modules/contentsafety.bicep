@description('Name of the Content Safety account.')
param name string

@description('Location for the resource.')
param location string

resource account 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: name
  location: location
  kind: 'ContentSafety'
  sku: {
    name: 'S0'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    customSubDomainName: name
    publicNetworkAccess: 'Enabled'
    disableLocalAuth: false
  }
}

output name string = account.name
output endpoint string = account.properties.endpoint
output resourceId string = account.id
