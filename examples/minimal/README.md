<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

The smallest valid call: one analyst written YAML file picked up from `functions/`. The canary
function looks for a file name that cannot exist, so a live apply exercises the full create,
update and delete lifecycle without any query depending on it. Needs Microsoft Graph's
`ThreatHunting.ReadWrite.All` on a Defender XDR tenant.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
module "hunting_functions" {
  source = "../.."

  # The smallest valid call: one analyst written YAML file picked up from the functions directory.
  # The canary function returns nothing by construction, so a live apply creates a function that
  # no query depends on.
  functions_dir = "${path.module}/functions"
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
| <a name="output_ids"></a> [ids](#output\_ids) | Function id to the id Graph returns. |
| <a name="output_names"></a> [names](#output\_names) | Function id to the name queries call it by. |
<!-- END_TF_DOCS -->
