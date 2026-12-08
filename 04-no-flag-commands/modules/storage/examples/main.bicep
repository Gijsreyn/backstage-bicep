metadata name = 'Zone-redundant storage'
metadata description = 'A storage account that survives the loss of one availability zone.'

module storage '../main.bicep' = {
  params: {
    name: 'stbackstagezrs'
    skuName: 'Standard_ZRS'
  }
}
