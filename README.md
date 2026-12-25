<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform MSGraph XDR Hunting Functions

Microsoft Defender XDR **saved advanced hunting functions as code**: one YAML file per function,
every field checked at plan time, deployed through the Microsoft Graph
`security/huntingSavedFunctions` API with the
[Microsoft/msgraph](https://registry.terraform.io/providers/Microsoft/msgraph/latest) provider.

[![CI](https://github.com/libre-devops/terraform-msgraph-xdr-hunting-functions/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-msgraph-xdr-hunting-functions/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-msgraph-xdr-hunting-functions?sort=semver&label=release)](https://github.com/libre-devops/terraform-msgraph-xdr-hunting-functions/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-msgraph-xdr-hunting-functions)](./LICENSE)

---

A saved function is KQL that every analyst in the tenant can call by name, from a hunt or a query:
the logic written once, reviewed once, and fixed in one place. This module treats them the way
[terraform-msgraph-xdr-custom-detection-rules](https://github.com/libre-devops/terraform-msgraph-xdr-custom-detection-rules)
treats detection rules: one file, one function, one diff in review.

---

## Saved functions as code

Every `*.yaml` or `*.yml` file under the directory you pass as `functions_dir` becomes one saved
function:

```
functions/
  endpoint/
    process-events-on-device.yaml
  identity/
    kerberos/
      service-tickets-for-account.yaml
```

The file name is the function's **id**, fixed for its life, and the folders between the directory
and the file are its **path**, the folder the Defender portal shows it in. A file can set either
itself. A function file looks like this:

```yaml
# yaml-language-server: $schema=https://raw.githubusercontent.com/libre-devops/terraform-msgraph-xdr-hunting-functions/main/schema/hunting-function.schema.json
name: ProcessEventsOnDevice      # what queries call it by
description: >-
  Process events on one device over a window, newest first, with the columns a triage needs.
parameters:                      # optional, in the order queries pass them
  - name: device
    type: string
  - name: lookback
    type: timespan
    default: 1d                  # optional
body: |
  DeviceProcessEvents
  | where Timestamp > ago(lookback) and DeviceName =~ device
  | project Timestamp, DeviceName, AccountName, FileName, ProcessCommandLine
  | order by Timestamp desc
metadata:                        # optional, your own notes: in the outputs, never sent to Graph
  owner: soc-engineering
  review_by: "2027-06-30"
```

A query then calls it like a table: `ProcessEventsOnDevice("ws-0142", 2d)`.

The same shape works in HCL through `functions`, for functions a calling stack generates. Files and
HCL functions deploy together, through one set of checks.

## Every problem named, in one plan

The plan fails with every problem in every file at once, each naming the file:

- a file that is not YAML, or not a mapping
- a key the schema does not have, at the top or in a parameter
- an id Graph would refuse (it must start with a letter and hold only letters, numbers, dashes and
  underscores, at most 100 characters), or one used by two functions
- a missing name, a name Kusto cannot call without quoting, a name two functions share, or the name
  of an advanced hunting table or built-in function, which the saved function would hide
- a missing or empty body
- parameters that are not a list, a parameter without a Kusto name, a type that is not a Kusto
  scalar type, a text default without KQL's quotes, or a parameter declared twice

A function without a description deploys, with a warning: an analyst browsing the portal cannot
tell what it returns.

## Before you use it

- **The API is beta, and new.** Saved functions first appeared in Microsoft's Graph documentation
  in December 2026. `api_version` moves to `v1.0` when Microsoft promotes it.
- **The module adds lines above your KQL,** so that Graph beta saves it. You will see them in the
  portal. See [what the beta API does](#what-the-beta-api-does).
- **Every function is shared with the organisation.** Graph requires that of an application, and
  a function's sharing cannot change after it is created.
- **Last write wins.** Graph keeps no version on a function, so a change made in the portal is
  overwritten by the next apply, and the next plan shows it as a change to undo.
- **Changing an id makes a new function.** Renaming a file, or setting `id`, deletes the old
  function and creates the new one, and queries calling the function by name keep working only if
  the name stays the same.
- **Destroy deletes.** Removing a file, or destroying the stack, deletes the function from the
  tenant, and every query that calls it stops working.
- **Permission:** the identity Terraform runs as needs Microsoft Graph's
  `ThreatHunting.ReadWrite.All`, and, signed in as a person, Defender access to advanced hunting.

## What the beta API does

Found by saving, running and deleting functions on a live tenant on 22 December 2026, signed in as an
application. Each is a fault in Graph beta, and may be fixed without notice.

| What Graph does | What the module does |
| --------------- | -------------------- |
| Refuses a function that names a table, with `400 Bad Request` and no reason. Microsoft's own [example](https://learn.microsoft.com/en-us/graph/api/security-post-huntingsavedfunctions?view=graph-rest-beta) is refused | Adds `let DeviceFileEvents = table('DeviceFileEvents');` above the KQL for each table, which Graph accepts |
| Refuses a function that uses one of its own parameters, the same way | Adds `let DeviceFileEvents = union isfuzzy=true table('LdoNoSuchTable'), table('DeviceFileEvents');` instead. The table that does not exist makes Graph accept a name it cannot place, and is left out when the function runs |
| Refuses a text default without KQL's quotes | Fails the plan. Write `default: "'x'"` |
| Refuses a `null` path | Sends an empty one, which clears the folder |

Your KQL is not changed, and the functions return the same results. Three things still fail, and the
only sign is the `400`:

- **A table the module does not know.** List Microsoft Sentinel and custom tables in
  `additional_tables`.
- **A parameter used outside a query on a table,** such as `let d = tolower(device);` or
  `print device`. Use it inside the query: `| where DeviceName == tolower(device)`.
- **A call to another saved function, or `invoke FileProfile()`.**

In a function with parameters, Graph does not notice a misspelt column when it saves. The function
fails when it is run, so run it once after a change. `graph_save_workaround = false` sends the KQL as
you wrote it.

## Usage

```hcl
module "hunting_functions" {
  source = "libre-devops/xdr-hunting-functions/msgraph"

  functions_dir = "${path.module}/functions"
}
```

## Checking the files before Terraform

The schema in [`schema/hunting-function.schema.json`](./schema/hunting-function.schema.json) lets
an editor flag a mistake as the analyst types, and lets CI check the files before a plan.
[ldo](https://github.com/libre-devops/ldo-cli) and
[LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers) do the same
checks, so use whichever your team runs:

| Check | ldo | LibreDevOpsHelpers |
| ----- | --- | ------------------ |
| YAML that Terraform reads as meant, and fits the schema | `ldo yaml check functions/ --schema schema/hunting-function.schema.json --strict` | `Test-LdoYaml -Path ./functions -SchemaPath ./schema/hunting-function.schema.json` |
| The body parses as KQL | | `Test-LdoKqlSyntax -Query (ConvertFrom-LdoYaml -Path ./functions/endpoint/process-events-on-device.yaml).body` |

`just functions` runs all of them over the examples, as CI does on Linux and Windows.

## Examples

- [`examples/minimal`](./examples/minimal) - one YAML file, a canary function that returns nothing.
- [`examples/complete`](./examples/complete) - every input: files in folders, a path set in a file,
  an HCL function with a parameter default, retries and timeouts.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just functions` (the example function files), `just schema-coverage` (every provider argument and
block exposed; needs uv), `just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, and
`just docs`. `just e2e` applies an example then always destroys it, defaulting to `minimal`, so
nothing is left behind. Releasing is also `just`: `just increment-release [patch|minor|major]`
bumps, tags, and publishes a GitHub release, and the Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_msgraph"></a> [msgraph](#provider\_msgraph) | >= 0.6.0, < 1.0.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [msgraph_resource.this](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/resource) | resource |
| [terraform_data.schema_guard](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_additional_tables"></a> [additional\_tables](#input\_additional\_tables) | Tables your functions query that are not advanced hunting's own, such as Microsoft Sentinel's<br/>SecurityIncident or a custom table. Graph refuses a function that names a table the module does not<br/>know, because graph\_save\_workaround then adds no line for it. | `list(string)` | `[]` | no |
| <a name="input_api_version"></a> [api\_version](#input\_api\_version) | Microsoft Graph API version for every saved function call. Saved hunting functions are beta only,<br/>so the default is beta; move to v1.0 when Microsoft promotes the API. | `string` | `"beta"` | no |
| <a name="input_functions"></a> [functions](#input\_functions) | Saved functions written in HCL, keyed by function id, in the same shape as the YAML files (name,<br/>description, path, parameters, body, metadata). The YAML directory is the analyst's path; this<br/>input is for functions a calling stack generates. Checked by the same rules as the files. | `any` | `{}` | no |
| <a name="input_functions_dir"></a> [functions\_dir](#input\_functions\_dir) | Directory of saved functions, one *.yaml or *.yml file per function. The file name is the<br/>function's id unless the file sets id, and the folders between this directory and the file are its<br/>path (the folder the Defender portal shows it in) unless the file sets path. Every file is checked<br/>at plan time, and the plan names each file that fails. Null reads no directory. | `string` | `null` | no |
| <a name="input_graph_save_workaround"></a> [graph\_save\_workaround](#input\_graph\_save\_workaround) | Puts a let line above each function's KQL for every table it uses, so that Graph beta saves it. Graph<br/>otherwise refuses any function that uses a table or a parameter. The KQL itself is not changed. Set<br/>false once Microsoft fixes this. | `bool` | `true` | no |
| <a name="input_retry_error_message_regex"></a> [retry\_error\_message\_regex](#input\_retry\_error\_message\_regex) | Regular expressions for errors from Graph to retry on, beyond the ones the provider always retries<br/>(408, 429 and 5xx). Null or an empty list retries only those. Each is looked for in the status, the<br/>error code and the message of an answer that failed, such as "does not exist". One that fits a 404<br/>makes a refresh of something deleted outside Terraform wait until the read timeout. | `list(string)` | `null` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for each saved function's create, read, update and delete, as Go durations such as 5m. Unset keys use the provider's defaults. | <pre>object({<br/>    create = optional(string)<br/>    delete = optional(string)<br/>    read   = optional(string)<br/>    update = optional(string)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_functions"></a> [functions](#output\_functions) | Every saved function this module manages, by id: its Kusto name, the folder it is shown in, its parameters, where it came from (functions\_dir or functions) and the file, and the analyst's own metadata, if it has any. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of function id to the id Graph returns (the caller's id, so normally the same). |
| <a name="output_names"></a> [names](#output\_names) | Map of function id to the name queries call it by. |
| <a name="output_resource_ids"></a> [resource\_ids](#output\_resource\_ids) | Map of function id to the resource id Graph generates for it, distinct from the caller's id. |
<!-- END_TF_DOCS -->
