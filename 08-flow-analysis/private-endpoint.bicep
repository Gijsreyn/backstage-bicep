// Demo 8, scenario 2: a settings object with a switch.
// A storage account that is reachable over a private endpoint when the caller asks for one.
// The guard is a property of an object parameter: network.privateEndpoint.

param name string
param location string = resourceGroup().location

param network {
  @description('Close the public endpoint and create a private endpoint.')
  privateEndpoint: bool

  @description('Subnet for the private endpoint. Needed when privateEndpoint is true.')
  subnetResourceId: string?
}

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: name
  location: location
  kind: 'StorageV2'
  sku: { name: 'Standard_LRS' }
  properties: {
    publicNetworkAccess: network.privateEndpoint ? 'Disabled' : 'Enabled'
  }
}

resource endpoint 'Microsoft.Network/privateEndpoints@2024-01-01' = if (network.privateEndpoint && network.?subnetResourceId != null) {
  name: '${name}-pe'
  location: location
  properties: {
    subnet: { id: network.subnetResourceId }
    privateLinkServiceConnections: [
      {
        name: 'blob'
        properties: { privateLinkServiceId: storage.id, groupIds: ['blob'] }
      }
    ]
  }
}

// The IP address is what the DNS team asks for.
output privateIpAddress string = network.privateEndpoint && network.?subnetResourceId != null
  ? endpoint.properties.customDnsConfigs[0].ipAddresses[0]
  : ''
