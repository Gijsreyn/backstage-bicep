// Demo 8, scenario 1: optional diagnostics.
// A Key Vault that sends its audit logs to Log Analytics, but only when the caller passes a workspace.
// The guard is !empty(): the most common way to write "this parameter was given" in Bicep.

param name string
param location string = resourceGroup().location

@description('Resource ID of a Log Analytics workspace. Leave it out to skip diagnostics.')
param logAnalyticsWorkspaceResourceId string?

resource vault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: name
  location: location
  properties: {
    sku: { family: 'A', name: 'standard' }
    tenantId: tenant().tenantId
    enableRbacAuthorization: true
  }
}

resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(logAnalyticsWorkspaceResourceId)) {
  name: 'to-${last(split(logAnalyticsWorkspaceResourceId, '/'))}'
  scope: vault
  properties: {
    workspaceId: logAnalyticsWorkspaceResourceId
    logs: [{ categoryGroup: 'audit', enabled: true }]
  }
}

output workspaceName string = !empty(logAnalyticsWorkspaceResourceId)
  ? last(split(logAnalyticsWorkspaceResourceId, '/'))
  : 'none'
