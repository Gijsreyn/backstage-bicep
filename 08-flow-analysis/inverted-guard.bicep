// Demo 8: the same optional workspace as diagnostics.bicep, with the guards the wrong way around.
// The kind of bug you get from copying a line and flipping the wrong half.

@description('Resource ID of a Log Analytics workspace. Leave it out to skip diagnostics.')
param logAnalyticsWorkspaceResourceId string?

// Bug 1: reads the workspace when it is null.
output fromNullCheck string = logAnalyticsWorkspaceResourceId == null
  ? last(split(logAnalyticsWorkspaceResourceId, '/'))
  : 'none'

// Bug 2: reads the workspace when it is empty, and null counts as empty.
output fromEmptyCheck string = empty(logAnalyticsWorkspaceResourceId)
  ? last(split(logAnalyticsWorkspaceResourceId, '/'))
  : 'none'
