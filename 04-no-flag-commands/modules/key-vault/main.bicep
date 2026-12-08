metadata name = 'Backstage key vault'
metadata description = 'A key vault that uses Azure RBAC and keeps deleted secrets for 90 days.'

@export()
@description('Who may reach the vault over the network.')
type networkAccess = 'Public' | 'Private'

@description('Name of the key vault. 3-24 characters.')
@minLength(3)
@maxLength(24)
param name string

@description('Azure region.')
param location string = resourceGroup().location

@description('Public keeps the public endpoint open. Private closes it.')
param access networkAccess = 'Private'

resource vault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: name
  location: location
  properties: {
    sku: { family: 'A', name: 'standard' }
    tenantId: tenant().tenantId
    enableRbacAuthorization: true
    softDeleteRetentionInDays: 90
    publicNetworkAccess: access == 'Public' ? 'Enabled' : 'Disabled'
  }
}

@description('URI of the key vault, for app settings.')
output uri string = vault.properties.vaultUri
