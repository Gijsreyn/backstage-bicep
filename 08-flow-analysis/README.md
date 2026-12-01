# Demo 8: guards that Bicep understands

Try an open pull request on the Bicep repo: [PR #20611](https://github.com/Azure/bicep/pull/20611) extends the experimental feature `conditionalFlowAnalysis`. With the flag on, Bicep reads the condition around an expression and uses it to work out what a value can be inside it. After `if (!empty(workspaceId))`, the workspace ID is a `string` and no longer a `string | null`.

> [!INFO]
> The PR is open and not reviewed yet (checked 30 Nov 2026). It is not on main and not in any release or nightly. You need the build of the PR itself.
> The first half of the feature, [PR #20531](https://github.com/Azure/bicep/pull/20531), merged on 25 Nov and is in the nightly. Step 3 shows how far that one gets you.
> Compile only: no Azure login, nothing is deployed.

## Why this is helpful

You check a value, and Bicep still warns about it on the next line:

```bicep
param logAnalyticsWorkspaceResourceId string?

resource diagnostics '...' = if (!empty(logAnalyticsWorkspaceResourceId)) {
  name: 'to-${last(split(logAnalyticsWorkspaceResourceId, '/'))}' // BCP321: may be null
}
```

The code is correct. Today you have three ways to get rid of the warning, and each one costs you something:

| What you write today             | What it costs                                                                                          |
|----------------------------------|--------------------------------------------------------------------------------------------------------|
| `workspaceResourceId!`           | You tell the compiler to stop checking. The `!` stays when somebody later changes or removes the guard |
| `any(sku)`                       | Type checking is off for that value. A typo in an allowed value now passes                             |
| `#disable-next-line`, or nothing | Warnings you ignore every day. The one that matters sits between them                                  |

There is a fourth cost that is easy to miss: correct code and broken code get the same warning, so the warning tells you nothing. Step 5 shows that.

## Four cases from real templates

Each scenario is a file in this folder. None of them is specific to the resource in the example.

| File                     | The case                                                                                    | The guard                                                      | Where else you have this                                                  |
|--------------------------|---------------------------------------------------------------------------------------------|----------------------------------------------------------------|---------------------------------------------------------------------------|
| `diagnostics.bicep`      | Something optional. A Key Vault sends audit logs to Log Analytics when you pass a workspace | `!empty(logAnalyticsWorkspaceResourceId)`                      | Optional subnet, Key Vault, identity or DNS zone IDs                      |
| `private-endpoint.bicep` | A settings object with a switch. A storage account gets a private endpoint when asked       | `network.privateEndpoint && network.?subnetResourceId != null` | Every module that takes `backup`, `monitoring` or `network` as one object |
| `encryption.bicep`       | Either-or settings. A Microsoft-managed key, or your own key from Key Vault                 | `encryption.keySource == 'Microsoft.Keyvault'`                 | System or user-assigned identity, public or internal ingress              |
| `tiers.bicep`            | A feature that only some SKUs have. Service Bus topics do not exist on Basic                | `sku != 'Basic'`                                               | Premium-only features, resources that only `prod` gets                    |

## Run it

You need PowerShell 7 and the GitHub CLI (`gh auth login` done).

Install the build of the PR next to your normal Bicep. `-Branch` does not work here, because the live tests fail on the branch and the installer only takes green builds. Use the run ID:

```powershell
iex "& { $(irm https://aka.ms/bicep/nightly-cli.ps1) } -RunId 46312882456 -BinaryPath $HOME\.bicep-flow"
Set-Alias bicep-flow "$HOME\.bicep-flow\bicep.exe"
bicep-flow --version
```

Expected: `Bicep CLI version 0.49.66 (e164b3121b)`. The alias only lives in the current terminal. It is a different build than `bicep-pr` from Demo 7, so both can stay installed.

### 1. Today: four correct files, eleven complaints

`bicepconfig.json` starts with the flag off.

```powershell
cd 08-flow-analysis
./show-diagnostics.ps1
```

```text
Bicep 0.49.66 (e164b3121b), conditionalFlowAnalysis: off

File                   Errors Warnings Codes
----                   ------ -------- -----
diagnostics.bicep           0        2 BCP321 x2
private-endpoint.bicep      0        2 BCP318, use-safe-access
encryption.bicep            0        5 BCP187 x5
tiers.bicep                 1        1 BCP036, BCP318
```

`show-diagnostics.ps1` lints each file and counts what Bicep reports. Add `-Detailed` to read the messages, and `-File tiers.bicep` to look at one file.

Ten warnings and one error, on code that does what it should. `tiers.bicep` does not compile at all: the caller's `sku` can be `'Basic'`, and the topics module does not take that value. Bicep does not see that the module only runs when `sku != 'Basic'`.

### 2. Turn the flag on

In `bicepconfig.json`, set `conditionalFlowAnalysis` to `true` and run the script again:

```text
Bicep 0.49.66 (e164b3121b), conditionalFlowAnalysis: on

File                   Errors Warnings Codes
----                   ------ -------- -----
diagnostics.bicep           0        0
private-endpoint.bicep      0        0
encryption.bicep            0        0
tiers.bicep                 0        0
```

The Bicep files did not change. What Bicep now knows, per scenario:

**`diagnostics.bicep`: something optional.** A value that is not empty is not null. Inside `if (!empty(x))` and in the true branch of `!empty(x) ? ... : ...`, a `string?` is a `string`.

```bicep
resource diagnostics '...' = if (!empty(logAnalyticsWorkspaceResourceId)) {
  name: 'to-${last(split(logAnalyticsWorkspaceResourceId, '/'))}' // was BCP321
```

**`private-endpoint.bicep`: a settings object with a switch.** The guard can be a property of an object, not only a parameter of its own. The output repeats the condition of the resource, so Bicep knows the private endpoint exists there.

```bicep
resource endpoint '...' = if (network.privateEndpoint && network.?subnetResourceId != null) {
  properties: {
    subnet: { id: network.subnetResourceId } // was use-safe-access

output privateIpAddress string = network.privateEndpoint && network.?subnetResourceId != null
  ? endpoint.properties.customDnsConfigs[0].ipAddresses[0] // was BCP318
  : ''
```

**`encryption.bicep`: either-or settings.** A check on the discriminator picks the member of the union. After `encryption.keySource == 'Microsoft.Keyvault'`, the properties `keyVaultUri`, `keyName` and `identityResourceId` exist.

```bicep
identity: encryption.keySource == 'Microsoft.Keyvault'
  ? { type: 'UserAssigned', userAssignedIdentities: { '${encryption.identityResourceId}': {} } } // was BCP187
  : { type: 'None' }
```

**`tiers.bicep`: a feature that only some SKUs have.** A comparison takes values out of a union. Inside `if (sku != 'Basic')`, `sku` has the type `'Premium' | 'Standard'`, which is what the module asks for. An error became valid code.

```bicep
module topics './modules/topics.bicep' = if (sku != 'Basic') {
  params: {
    sku: sku // was error BCP036

output topicIds string[] = sku != 'Basic' ? topics.outputs.topicIds : [] // was BCP318
```

The same works the other way around. For `param environment 'dev' | 'test' | 'prod'`, the guard `environment != 'dev' && environment != 'test'` proves that a resource with `if (environment == 'prod')` is deployed.

### 3. What you already have without the PR

Run the same files, flag on, with other builds. Pass the CLI with `-Bicep`:

| Build                                         | Flag on gives you | What is left                                                    |
|-----------------------------------------------|-------------------|-----------------------------------------------------------------|
| Stable `0.49.2`                               | Nothing           | The flag is not known and is ignored without a message          |
| Nightly `0.49.60` (run 45710333592, Demo 1)   | 2 of 11 gone      | `!empty()`, the settings object, the union and the SKU error    |
| PR build `0.49.66`                            | 11 of 11 gone     | Nothing                                                         |

The nightly has the first half of the feature: null checks with `!= null`, and guards that repeat a condition on a parameter. That removes one warning in `private-endpoint.bicep` and one in `tiers.bicep`. None of the four files comes out clean without this PR.

One thing to know about stable: it reports 6 diagnostics for these files, not 11. Stable does not check property access on a tagged union at all. `encryption.keyVaultUrl`, with a typo, compiles without a message. Main does check it, and warns on every access, also the correct ones. So the five `BCP187` warnings are on their way to you with or without this PR, and this PR is what makes the correct ones go away.

### 4. What you deploy does not change

The flag changes what the compiler says, not what it writes. With the flag off:

```powershell
$off = bicep-flow build encryption.bicep --stdout | Out-String
```

Set the flag to `true`:

```powershell
$on = bicep-flow build encryption.bicep --stdout | Out-String
$on -eq $off
```

Expected: `True`. The two templates are the same, byte for byte. That makes this a cheap flag to try on your own repository: the worst outcome is a different list of warnings.

### 5. What breaks: a wrong guard is now an error

`inverted-guard.bicep` has the optional workspace from scenario 1 with both guards the wrong way around. It reads the workspace ID exactly when there is none.

```powershell
./show-diagnostics.ps1 -File inverted-guard.bicep -Detailed
```

Flag off:

```text
inverted-guard.bicep(9,16) Warning BCP321: Expected a value of type "string" but the provided value is of type "null | string".
inverted-guard.bicep(14,16) Warning BCP321: Expected a value of type "string" but the provided value is of type "null | string".
```

That is the same warning, with the same text, as the correct code in `diagnostics.bicep` gets today. You cannot tell the bug from the false alarm.

Flag on:

```text
inverted-guard.bicep(9,16) Error BCP070: Argument of type "null" is not assignable to parameter of type "string".
inverted-guard.bicep(14,16) Warning BCP321: Expected a value of type "string" but the provided value is of type "null | string".
```

- **Line 9** is inside `x == null ? ... `. Bicep now knows the value is `null` there, and passing `null` to `split()` is an error. The build fails.
- **Line 14** is inside `empty(x) ? ...`. It stays a warning: an empty value can be `null`, but it can also be `''`. Bicep only concludes what the guard proves.

So turning the flag on can fail a build that passes today. It fails on code that would fail at deployment anyway, as soon as somebody leaves the parameter out.

### 6. What still warns

`limits.bicep` has two guards that this PR does not follow yet:

```powershell
./show-diagnostics.ps1 -File limits.bicep -Detailed
```

```text
limits.bicep(12,60) Warning BCP321: Expected a value of type "string" but the provided value is of type "null | string".
limits.bicep(18,10) Error BCP036: The property "sku" expected a value of type "'Premium' | 'Standard'" but the provided value is of type "'Basic' | 'Premium' | 'Standard'".
```

The output is the same with the flag off and on.

- **A guard behind a variable.** `var sendDiagnostics = !empty(x)` followed by `sendDiagnostics ? ... : ...` does not narrow `x`. Write the check out where you use it.
- **An allow-list with `||`.** `if (sku == 'Standard' || sku == 'Premium')` does not narrow `sku`. `if (sku != 'Basic')` does, see `tiers.bicep`.

The PR lists more: `=~`, `contains()`, `length()` and indexes such as `items[0]` are not followed either.

### 7. In the editor (optional)

The PR also changes hover and completions. This needs the VS Code extension from the same run:

```powershell
iex "& { $(irm https://aka.ms/bicep/nightly-vsix.ps1) } -RunId 46312882456"
```

Reload the window, set the flag to `true` and open `encryption.bicep`. According to the PR:

- Hover shows the narrowed type at a guarded reference. Try `encryption` inside the `'Microsoft.Keyvault'` branch, and `sku` inside the module in `tiers.bicep`.
- Typing `encryption.` inside that branch offers `keyVaultUri`, `keyName` and `identityResourceId`. Outside a guard it only offers `keySource`.

This step was not checked for this demo. The CLI steps above were. Roll back by reinstalling the Bicep extension from the Marketplace.

## Feedback worth giving on the PR

Found while building this demo, on build `0.49.66 (e164b3121b)`:

1. **Sample 2 in the PR description is not free of diagnostics.** The description says each sample compiles with no diagnostics. Sample 2 still gives `use-safe-access` on `network.bastionSubnetPrefix != null` in the resource condition. Writing `network.?bastionSubnetPrefix` fixes it, which is what `private-endpoint.bicep` does.
2. **Reading a property in the wrong branch is only a warning.** In `encryption.bicep`, change the last line to `encryption.keySource == 'Microsoft.Storage' ? encryption.keyName : ...`. You get `BCP187`, a warning that ends with "although it might still be valid. If this is a resource type definition inaccuracy, report it". For a type you wrote yourself, behind a guard that proves the property is not there, that text is wrong. The same mistake with a null check is an error (step 5).
3. **The allow-list is the safer way to write a SKU check, and it is the one that does not work.** `sku == 'Standard' || sku == 'Premium'` keeps working when a fourth SKU is added. `sku != 'Basic'` lets the new one through. The PR lists `||` as not covered yet. Say how much of your code is written that way.
4. **Guards behind a variable.** Same: listed as not covered. If your modules name their conditions (`var deployDiagnostics = ...`), say so on the PR. That is how the next half gets its priority.

## Files

| File                     | What it is                                                        |
|--------------------------|-------------------------------------------------------------------|
| `bicepconfig.json`       | The `conditionalFlowAnalysis` flag. Starts as `false`             |
| `diagnostics.bicep`      | Scenario 1: optional diagnostics, an `!empty()` guard             |
| `private-endpoint.bicep` | Scenario 2: a settings object, a guard on a property              |
| `encryption.bicep`       | Scenario 3: a tagged union, a guard on the discriminator          |
| `tiers.bicep`            | Scenario 4: a union of SKU names, a guard that takes one out      |
| `modules/topics.bicep`   | The module for scenario 4. Takes `'Standard'` or `'Premium'` only |
| `inverted-guard.bicep`   | Two wrong guards. One becomes an error with the flag on           |
| `limits.bicep`           | Two guards the PR does not follow yet                             |
| `show-diagnostics.ps1`   | Lints the files and counts the diagnostics per file               |

## Watch out

- **Use the PR build.** Stable ignores the flag without a message. `show-diagnostics.ps1` uses `bicep-flow` when that command exists, otherwise `bicep`, and warns when the flag is on but the CLI does not know it. The nightly knows the flag and only does part of it: check the version in the first line of the output.
- **VS Code shows the "before".** With the Marketplace extension the squiggles stay, whatever the flag says. That is the stable language server, not the PR.
- **The declared types do not change.** `param sku` is still `'Basic' | 'Standard' | 'Premium'` everywhere outside the guard. Only references inside a guarded place are narrowed.
- **Do not delete your `!` operators yet.** The flag is experimental and the PR is not merged. Try it on a branch.
- Set the flag back to `false` when you are done.

## More

- [DEMO-RUNBOOK.md](../DEMO-RUNBOOK.md), "Demo 8": the on-stage script.
- [Issue #16564](https://github.com/Azure/bicep/issues/16564) and [issue #11293](https://github.com/Azure/bicep/issues/11293): the two requests this PR closes.
- The PR adds a section on `conditionalFlowAnalysis` to `docs/experimental-features.md` in the Bicep repo, with the full list of guards and limits.
- [Tagged union data type](https://learn.microsoft.com/azure/azure-resource-manager/bicep/data-types#tagged-union-data-type) in the Bicep docs.
