// Demo 8: guards that this PR does not follow yet. These keep their diagnostics with the flag on.

param name string
param sku 'Basic' | 'Standard' | 'Premium'

@description('Resource ID of a Log Analytics workspace. Leave it out to skip diagnostics.')
param logAnalyticsWorkspaceResourceId string?

// Limit 1: a guard behind a variable. A common way to give a condition a name.
var sendDiagnostics = !empty(logAnalyticsWorkspaceResourceId)

output workspaceName string = sendDiagnostics ? last(split(logAnalyticsWorkspaceResourceId, '/')) : 'none'

// Limit 2: an allow-list written with ||. The same check as sku != 'Basic' in tiers.bicep.
module topics './modules/topics.bicep' = if (sku == 'Standard' || sku == 'Premium') {
  params: {
    namespaceName: name
    sku: sku
    topicNames: ['orders']
  }
}
