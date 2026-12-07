// Topics for a Service Bus namespace. The Basic tier has no topics, so this module does not accept it.

param namespaceName string
param sku 'Standard' | 'Premium'
param topicNames string[]

resource namespace 'Microsoft.ServiceBus/namespaces@2024-01-01' existing = {
  name: namespaceName
}

resource topic 'Microsoft.ServiceBus/namespaces/topics@2024-01-01' = [
  for topicName in topicNames: {
    parent: namespace
    name: topicName
    properties: {
      // Large messages are a Premium feature.
      maxMessageSizeInKilobytes: sku == 'Premium' ? 102400 : null
    }
  }
]

output topicIds string[] = [for (topicName, i) in topicNames: topic[i].id]
