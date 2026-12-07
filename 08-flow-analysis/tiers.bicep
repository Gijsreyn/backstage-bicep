// Demo 8, scenario 4: a feature that only exists on some SKUs.
// A Service Bus namespace. Topics do not exist on the Basic tier, so the topics module only takes
// 'Standard' or 'Premium'. The guard is a comparison against a literal: sku != 'Basic'.

param name string
param location string = resourceGroup().location
param sku 'Basic' | 'Standard' | 'Premium'
param topicNames string[] = ['orders', 'invoices']

resource namespace 'Microsoft.ServiceBus/namespaces@2024-01-01' = {
  name: name
  location: location
  sku: { name: sku, tier: sku }
}

module topics './modules/topics.bicep' = if (sku != 'Basic') {
  params: {
    namespaceName: namespace.name
    sku: sku
    topicNames: topicNames
  }
}

output topicIds string[] = sku != 'Basic' ? topics.outputs.topicIds : []
