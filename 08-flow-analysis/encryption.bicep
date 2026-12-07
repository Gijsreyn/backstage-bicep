// Demo 8, scenario 3: either-or settings as a tagged union.
// A storage account encrypted with a Microsoft-managed key, or with your own key from Key Vault.
// The union makes it impossible to pass half of a customer-managed key configuration.

@discriminator('keySource')
type encryptionConfig = {
  keySource: 'Microsoft.Storage'
} | {
  keySource: 'Microsoft.Keyvault'
  keyVaultUri: string
  keyName: string

  @description('User-assigned identity that may read the key.')
  identityResourceId: string
}

param name string
param location string = resourceGroup().location
param encryption encryptionConfig = { keySource: 'Microsoft.Storage' }

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: name
  location: location
  kind: 'StorageV2'
  sku: { name: 'Standard_LRS' }
  identity: encryption.keySource == 'Microsoft.Keyvault'
    ? { type: 'UserAssigned', userAssignedIdentities: { '${encryption.identityResourceId}': {} } }
    : { type: 'None' }
  properties: {
    encryption: encryption.keySource == 'Microsoft.Keyvault'
      ? {
          keySource: 'Microsoft.Keyvault'
          keyvaultproperties: { keyvaulturi: encryption.keyVaultUri, keyname: encryption.keyName }
          identity: { userAssignedIdentity: encryption.identityResourceId }
        }
      : { keySource: 'Microsoft.Storage' }
  }
}

output keyName string = encryption.keySource == 'Microsoft.Keyvault' ? encryption.keyName : 'Microsoft-managed'
