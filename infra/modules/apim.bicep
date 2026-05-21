@description('Name of the APIM instance.')
param name string

@description('Location.')
param location string

@description('Publisher email.')
param publisherEmail string = 'admin@contoso.com'

@description('Publisher name.')
param publisherName string = 'Contoso'

@description('SKU (Developer for dev/test, BasicV2 or StandardV2 for faster provisioning).')
@allowed([
  'Developer'
  'BasicV2'
  'StandardV2'
])
param sku string = 'BasicV2'

@description('Foundry endpoint (https://<name>.cognitiveservices.azure.com).')
param foundryEndpoint string

@description('Content Safety endpoint.')
param contentSafetyEndpoint string

resource apim 'Microsoft.ApiManagement/service@2024-06-01-preview' = {
  name: name
  location: location
  sku: {
    name: sku
    capacity: 1
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    publisherEmail: publisherEmail
    publisherName: publisherName
  }
}

resource foundryBackend 'Microsoft.ApiManagement/service/backends@2024-06-01-preview' = {
  parent: apim
  name: 'foundry-backend'
  properties: {
    url: foundryEndpoint
    protocol: 'http'
    credentials: {
      #disable-next-line BCP037
      managedIdentity: {
        resource: 'https://cognitiveservices.azure.com'
      }
    }
  }
}

resource contentSafetyBackend 'Microsoft.ApiManagement/service/backends@2024-06-01-preview' = {
  parent: apim
  name: 'content-safety-backend'
  properties: {
    url: contentSafetyEndpoint
    protocol: 'http'
    credentials: {
      #disable-next-line BCP037
      managedIdentity: {
        resource: 'https://cognitiveservices.azure.com'
      }
    }
  }
}

var guardedPolicyXml = '''
<policies>
  <inbound>
    <base />
    <llm-content-safety backend-id="content-safety-backend" shield-prompt="false">
      <categories output-type="FourSeverityLevels">
        <category name="Hate" threshold="2" />
        <category name="Violence" threshold="2" />
        <category name="SelfHarm" threshold="2" />
        <category name="Sexual" threshold="2" />
      </categories>
    </llm-content-safety>
    <set-backend-service backend-id="foundry-backend" />
    <authentication-managed-identity resource="https://cognitiveservices.azure.com" output-token-variable-name="msi-token" ignore-error="false" />
    <set-header name="Authorization" exists-action="override">
      <value>@("Bearer " + (string)context.Variables["msi-token"])</value>
    </set-header>
  </inbound>
  <backend><base /></backend>
  <outbound><base /></outbound>
  <on-error><base /></on-error>
</policies>
'''

var passthroughPolicyXml = '''
<policies>
  <inbound>
    <base />
    <set-backend-service backend-id="foundry-backend" />
    <authentication-managed-identity resource="https://cognitiveservices.azure.com" output-token-variable-name="msi-token" ignore-error="false" />
    <set-header name="Authorization" exists-action="override">
      <value>@("Bearer " + (string)context.Variables["msi-token"])</value>
    </set-header>
  </inbound>
  <backend><base /></backend>
  <outbound><base /></outbound>
  <on-error><base /></on-error>
</policies>
'''

resource guardedApi 'Microsoft.ApiManagement/service/apis@2024-06-01-preview' = {
  parent: apim
  name: 'foundry-guarded'
  properties: {
    displayName: 'Foundry (Guarded by Content Safety)'
    path: 'guarded'
    protocols: [ 'https' ]
    subscriptionRequired: true
    serviceUrl: foundryEndpoint
  }
}

resource guardedOp 'Microsoft.ApiManagement/service/apis/operations@2024-06-01-preview' = {
  parent: guardedApi
  name: 'chat-completions'
  properties: {
    displayName: 'Chat Completions'
    method: 'POST'
    urlTemplate: '/openai/deployments/{deploymentId}/chat/completions'
    templateParameters: [
      {
        name: 'deploymentId'
        type: 'string'
        required: true
      }
    ]
  }
}

resource guardedPolicy 'Microsoft.ApiManagement/service/apis/policies@2024-06-01-preview' = {
  parent: guardedApi
  name: 'policy'
  dependsOn: [
    foundryBackend
    contentSafetyBackend
  ]
  properties: {
    format: 'rawxml'
    value: guardedPolicyXml
  }
}

resource passthroughApi 'Microsoft.ApiManagement/service/apis@2024-06-01-preview' = {
  parent: apim
  name: 'foundry-passthrough'
  properties: {
    displayName: 'Foundry (Passthrough)'
    path: 'passthrough'
    protocols: [ 'https' ]
    subscriptionRequired: true
    serviceUrl: foundryEndpoint
  }
}

resource passthroughOp 'Microsoft.ApiManagement/service/apis/operations@2024-06-01-preview' = {
  parent: passthroughApi
  name: 'chat-completions'
  properties: {
    displayName: 'Chat Completions'
    method: 'POST'
    urlTemplate: '/openai/deployments/{deploymentId}/chat/completions'
    templateParameters: [
      {
        name: 'deploymentId'
        type: 'string'
        required: true
      }
    ]
  }
}

resource passthroughPolicy 'Microsoft.ApiManagement/service/apis/policies@2024-06-01-preview' = {
  parent: passthroughApi
  name: 'policy'
  dependsOn: [
    foundryBackend
  ]
  properties: {
    format: 'rawxml'
    value: passthroughPolicyXml
  }
}

resource product 'Microsoft.ApiManagement/service/products@2024-06-01-preview' = {
  parent: apim
  name: 'foundry-tests'
  properties: {
    displayName: 'Foundry Tests'
    description: 'Product grouping both guarded and passthrough APIs for repro tests.'
    subscriptionRequired: true
    approvalRequired: false
    state: 'published'
  }
}

resource productGuardedApi 'Microsoft.ApiManagement/service/products/apis@2024-06-01-preview' = {
  parent: product
  name: guardedApi.name
}

resource productPassthroughApi 'Microsoft.ApiManagement/service/products/apis@2024-06-01-preview' = {
  parent: product
  name: passthroughApi.name
}

resource apimSubscription 'Microsoft.ApiManagement/service/subscriptions@2024-06-01-preview' = {
  parent: apim
  name: 'foundry-tests-sub'
  properties: {
    displayName: 'Foundry Tests Subscription'
    scope: '/products/${product.name}'
    state: 'active'
  }
}

output apimName string = apim.name
output apimGatewayUrl string = apim.properties.gatewayUrl
output principalId string = apim.identity.principalId
output subscriptionId string = apimSubscription.name
#disable-next-line outputs-should-not-contain-secrets
output subscriptionKey string = apimSubscription.listSecrets(apim.apiVersion).primaryKey
