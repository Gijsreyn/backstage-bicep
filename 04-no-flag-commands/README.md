# Demo 4: commands without a flag

Two commands you can use without turning on a feature flag:

- **`bicep doc generate`** writes a README for a Bicep module, from the module itself. On main it is no longer experimental ([PR #20631](https://github.com/Azure/bicep/pull/20631)).
- **`bicep snapshot`** predicts what a deployment creates and shows the difference with a saved baseline. No Azure login.

> [!INFO]
> On main the command is `bicep doc`. Stable v0.49.2 only knows the old name `bicep docs`, marked as experimental. Main still accepts `bicep docs`, with a warning that it has been renamed.
> Use the standalone `bicep` CLI: `snapshot` does not work through `az bicep`.

## Why `bicep doc` is helpful

Module READMEs go out of date. Somebody adds a parameter or changes an allowed value, and the README in the same folder still describes last year's module.

`bicep doc generate` reads the README from what is already in the module: `metadata`, `@description()`, `@allowed()`, `@minLength()`, exported types and outputs. When a module changes, you run the command again and the README follows. That makes three things possible:

| Situation                              | What you do                                                    |
|----------------------------------------|----------------------------------------------------------------|
| One module, while you work on it       | `bicep doc generate ./main.bicep --stdout` to read it back     |
| A module library with many modules     | `--pattern` writes a README beside every module in one run     |
| A pull request that changes a module   | Regenerate in the pipeline and fail when the README is stale   |

## Run it

You need the Bicep CLI from main. The output below is from `0.50.12 (d1b3f4fa08)`. On stable v0.49.2, write `bicep docs` instead of `bicep doc`: the rest works the same.

### 1. One module

```powershell
cd 04-no-flag-commands
bicep doc generate ./modules/storage/main.bicep --stdout
```

```text
# Backstage storage account

A storage account with secure defaults: TLS 1.2, HTTPS only, no public blob access.

## Navigation

- [Resource Types](#resource-types)
- [Usage Examples](#usage-examples)
- [Parameters](#parameters)
- [Outputs](#outputs)
...
```

Further down are the parameters with their descriptions, defaults, allowed values and length limits, and the outputs. Without `--stdout` the command writes `README.md` next to the module.

**Usage examples come for free.** `modules/storage/examples/main.bicep` is a normal Bicep file that uses the module. `bicep doc` finds files in the `examples` and `tests` folders of a module and puts them in the README, with their `metadata name` and `metadata description`:

```text
## Usage Examples

### Example 1: _Zone-redundant storage_

A storage account that survives the loss of one availability zone.
```

Because the example is real Bicep, it compiles. An example in a README that you type by hand does not.

### 2. The whole library

```powershell
bicep doc generate --pattern './modules/*/main.bicep'
```

```text
.\modules\key-vault\README.md
.\modules\storage\README.md
```

One README per module, beside the module. The key vault README also has an "Exported Types" section for `networkAccess`, because the module exports that type.

**Use one `*`, not `**`.** With `./modules/**/main.bicep`, the pattern also matches `examples/main.bicep`, and the example gets a README of its own:

```text
.\modules\key-vault\README.md
.\modules\storage\README.md
.\modules\storage\examples\README.md
```

To keep the module folders clean, add `--outdir docs`: the READMEs then go to `docs/key-vault/README.md` and `docs/storage/README.md`.

### 3. Fail a pull request when the README is stale

Commit the generated READMEs. In the pipeline, generate them again and check that nothing changed:

```yaml
- name: Module READMEs are up to date
  run: |
    bicep doc generate --pattern './modules/*/main.bicep'
    git diff --exit-code -- '*.md'
```

When somebody changes a description or an allowed value and forgets the README, `git diff --exit-code` returns 1 and the job fails. The diff in the log shows what changed.

This was checked locally with `git`: no change gives exit code 0, a changed `@description()` gives exit code 1. The pipeline step itself was not run.

### 4. Your own template (optional)

The built-in template is complete but long. A team usually wants its own layout: an owner, a support channel, fewer details. `templates/readme.scriban` is a short [Scriban](https://github.com/scriban/scriban) template, and `templates/bicepconfig.json` points to it.

```powershell
bicep doc generate ./modules/storage/main.bicep --stdout `
  --config ./templates/bicepconfig.json `
  --custom-template-value owner="Platform team" `
  --custom-template-value support="#platform-help"
```

```text
# Backstage storage account

A storage account with secure defaults: TLS 1.2, HTTPS only, no public blob access.

| Owner | Support |
| :-- | :-- |
| Platform team | #platform-help |

## Parameters

- `location`: Azure region.
- `name` (required): Name of the storage account. 3-24 lowercase letters and numbers.
- `skuName`: Storage SKU.

## Examples

- Zone-redundant storage: A storage account that survives the loss of one availability zone.
```

In a real repository, put the `documentation` settings in the `bicepconfig.json` at the root, so you do not need `--config`. The values for `custom.owner` and `custom.support` can also come from a JSON file with `--custom-template-value-file-path`.

### 5. Snapshot

Save a baseline once:

```powershell
bicep snapshot main.bicepparam --mode overwrite
```

Change `skuName` in `main.bicepparam` to `'Standard_ZRS'`, then compare:

```powershell
bicep snapshot main.bicepparam --mode validate
```

```text
Snapshot validation failed. Expected no changes, but found the following:
...
    ~ sku.name: "Standard_LRS" => "Standard_ZRS"
```

Exit code 1, and no call to Azure. Change `skuName` back afterwards.

## Files

| File                                 | What it is                                                        |
|--------------------------------------|-------------------------------------------------------------------|
| `main.bicep`, `main.bicepparam`      | The deployment for `bicep snapshot`                               |
| `modules/storage/main.bicep`         | A module with descriptions, allowed values and length limits      |
| `modules/storage/examples/main.bicep`| A usage example that `bicep doc` puts in the README               |
| `modules/key-vault/main.bicep`       | A second module, with an exported type, for `--pattern`           |
| `templates/readme.scriban`           | A short custom template with an owner and a support channel       |
| `templates/bicepconfig.json`         | Points `bicep doc` to the custom template. Used with `--config`   |

## Watch out

- **`bicep doc` or `bicep docs`.** Main has `doc`, stable v0.49.2 only `docs`. Check with `bicep --help`.
- **Generated files.** Step 2 writes READMEs into `modules`. In this demo repo they are in `.gitignore`. In your own repository you commit them, for the check in step 3.
- **Nearest `bicepconfig.json` wins.** A module folder with its own `bicepconfig.json` does not get the `documentation` settings from the root. Its README then uses the built-in template.
- **Line endings.** The command writes `\n`. On Windows, Git may warn that it converts these to CRLF. The check in step 3 still works.

## More

- [DEMO-RUNBOOK.md](../DEMO-RUNBOOK.md), "Demo 4": the on-stage script.
- [Generate module documentation](https://github.com/Azure/bicep/blob/main/docs/docs-commands.md): every option, the configuration and the template model.
