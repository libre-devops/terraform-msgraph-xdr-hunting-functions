<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Every input of the module: two YAML files, one taking its folder from the directory (`endpoint`)
and one setting its own (`identity/kerberos`), a function written in HCL with a parameter default,
retries and timeouts. Run it with `just e2e complete`, which applies the stack then always destroys
it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
module "hunting_functions" {
  source = "../.."

  # Every input exercised. Files in functions/ take their path from their folder (endpoint) unless
  # they set one (identity/kerberos); the HCL function shows the input a calling stack generates
  # functions through, in the same shape as a file.
  functions_dir = "${path.module}/functions"

  functions = {
    "ldo-sign-ins-for-user" = {
      name        = "LdoSignInsForUser"
      description = "Entra ID sign-ins for one user over a window, newest first."
      path        = "identity"
      parameters = [
        { name = "upn", type = "string" },
        { name = "lookback", type = "timespan", default = "7d" },
      ]
      body     = <<-KQL
        EntraIdSignInEvents
        | where Timestamp > ago(lookback) and AccountUpn =~ upn
        | project Timestamp, AccountUpn, Application, IPAddress, Country, ErrorCode
        | order by Timestamp desc
      KQL
      metadata = { owner = "soc-engineering" }
    }
    "ldo-incidents-by-status" = {
      name        = "LdoIncidentsByStatus"
      description = "Microsoft Sentinel incidents, counted by status and severity."
      path        = "triage"
      body        = "SecurityIncident | summarize arg_max(TimeGenerated, Status, Severity) by IncidentNumber | summarize Incidents = count() by Status, Severity"
    }
  }

  # Tables beyond advanced hunting's own.
  additional_tables     = ["SecurityIncident"]
  graph_save_workaround = true

  api_version               = "beta"
  retry_error_message_regex = ["TooManyRequests"]

  timeouts = {
    create = "5m"
    delete = "5m"
    read   = "2m"
    update = "5m"
  }
}
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_hunting_functions"></a> [hunting\_functions](#module\_hunting\_functions) | ../.. | n/a |

## Resources

No resources.

## Inputs

No inputs.

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_functions"></a> [functions](#output\_functions) | Every function the module manages, with its name, folder, parameters and source. |
| <a name="output_ids"></a> [ids](#output\_ids) | Function id to the id Graph returns. |
| <a name="output_resource_ids"></a> [resource\_ids](#output\_resource\_ids) | Function id to the resource id Graph generates. |
<!-- END_TF_DOCS -->
