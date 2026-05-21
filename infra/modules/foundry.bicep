@description('Name of the Azure AI Foundry (Cognitive Services / AIServices) account.')
param name string

@description('Location for the resource.')
param location string

@description('Base name for the model deployments. Two deployments are created: <name>-off and <name>-strict.')
param deploymentName string = 'gpt-4o-mini'

@description('Model name to deploy.')
param modelName string = 'gpt-4o-mini'

@description('Model version.')
param modelVersion string = '2024-07-18'

@description('Deployment capacity (TPM in thousands), applied to each deployment.')
param capacity int = 30

resource account 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: name
  location: location
  kind: 'AIServices'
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

// ---------------------------------------------------------------------------
// Custom RAI policies
// ---------------------------------------------------------------------------

// "Off" policy: most permissive configuration allowed without an Azure OpenAI
// RAI modified-filters exception (aka.ms/oai/rai/exceptions). The four harm
// categories must remain enabled+blocking; we raise their threshold to High
// so only the most severe content trips them. Jailbreak / Indirect Attack
// prompt shields are disabled.
resource raiPolicyOff 'Microsoft.CognitiveServices/accounts/raiPolicies@2024-10-01' = {
  parent: account
  name: 'rai-off'
  properties: {
    mode: 'Default'
    basePolicyName: 'Microsoft.DefaultV2'
    contentFilters: [
      { name: 'Hate', enabled: true, blocking: true, severityThreshold: 'High', source: 'Prompt' }
      { name: 'Hate', enabled: true, blocking: true, severityThreshold: 'High', source: 'Completion' }
      { name: 'Sexual', enabled: true, blocking: true, severityThreshold: 'High', source: 'Prompt' }
      { name: 'Sexual', enabled: true, blocking: true, severityThreshold: 'High', source: 'Completion' }
      { name: 'Violence', enabled: true, blocking: true, severityThreshold: 'High', source: 'Prompt' }
      { name: 'Violence', enabled: true, blocking: true, severityThreshold: 'High', source: 'Completion' }
      { name: 'Selfharm', enabled: true, blocking: true, severityThreshold: 'High', source: 'Prompt' }
      { name: 'Selfharm', enabled: true, blocking: true, severityThreshold: 'High', source: 'Completion' }
      { name: 'Jailbreak', enabled: false, blocking: false, source: 'Prompt' }
      { name: 'Indirect Attack', enabled: false, blocking: false, source: 'Prompt' }
    ]
  }
}

// "Strict" policy: hate/sexual/violence/self-harm at Medium threshold (block),
// plus jailbreak and indirect-attack prompt shields enabled and blocking.
resource raiPolicyStrict 'Microsoft.CognitiveServices/accounts/raiPolicies@2024-10-01' = {
  parent: account
  name: 'rai-strict'
  properties: {
    mode: 'Default'
    basePolicyName: 'Microsoft.DefaultV2'
    contentFilters: [
      { name: 'Hate', enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Hate', enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Sexual', enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Sexual', enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Violence', enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Violence', enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Selfharm', enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Selfharm', enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Jailbreak', enabled: true, blocking: true, source: 'Prompt' }
      { name: 'Indirect Attack', enabled: true, blocking: true, source: 'Prompt' }
    ]
  }
}

// ---------------------------------------------------------------------------
// Model deployments (one per RAI policy)
// Cognitive Services rejects parallel deployment writes on the same account,
// so deploymentStrict explicitly depends on deploymentOff.
// ---------------------------------------------------------------------------

resource deploymentOff 'Microsoft.CognitiveServices/accounts/deployments@2024-10-01' = {
  parent: account
  name: '${deploymentName}-rai-off'
  sku: {
    name: 'GlobalStandard'
    capacity: capacity
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: modelName
      version: modelVersion
    }
    raiPolicyName: raiPolicyOff.name
  }
}

resource deploymentStrict 'Microsoft.CognitiveServices/accounts/deployments@2024-10-01' = {
  parent: account
  name: '${deploymentName}-rai-on'
  sku: {
    name: 'GlobalStandard'
    capacity: capacity
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: modelName
      version: modelVersion
    }
    raiPolicyName: raiPolicyStrict.name
  }
  dependsOn: [
    deploymentOff
  ]
}

output name string = account.name
output endpoint string = account.properties.endpoint
output resourceId string = account.id
output deploymentNameOff string = deploymentOff.name
output deploymentNameStrict string = deploymentStrict.name
