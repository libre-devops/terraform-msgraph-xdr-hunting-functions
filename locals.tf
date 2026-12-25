# -------------------------------------------------------------------------------------------------
# The function pipeline: gather the YAML files and the HCL functions, check every field against what
# Graph's huntingSavedFunction accepts, and turn the snake_case authoring shape into the camelCase
# request body. Every problem in every file is collected into schema_violations, which the guard in
# main.tf fails the plan on, so an analyst sees them all in one run.
# -------------------------------------------------------------------------------------------------

locals {
  # ---- allowed shapes (snake_case, the authoring schema) ----------------------------------------
  top_keys       = ["id", "name", "description", "path", "parameters", "body", "metadata"]
  parameter_keys = ["name", "type", "default"]

  # Kusto scalar types, in the spellings Kusto accepts in a function's signature. Graph's cslType
  # takes the type as Kusto writes it.
  parameter_types = ["bool", "boolean", "date", "datetime", "decimal", "double", "dynamic", "guid", "int", "long", "real", "string", "time", "timespan"]

  # Graph's rule for the caller-provided id, and the names Kusto can call without quoting.
  id_pattern         = "^[A-Za-z][A-Za-z0-9_-]{0,99}$"
  identifier_pattern = "^[A-Za-z_][A-Za-z0-9_]*$"

  # Advanced hunting's own tables and built-in functions. A saved function with one of these names
  # would hide the table or function from every query and rule that uses it, so the plan refuses it.
  table_names = [
    "AADSignInEventsBeta", "AADSpnSignInEventsBeta", "AIAgentsInfo", "AgentsInfo", "AlertEvidence",
    "AlertInfo", "BehaviorEntities", "BehaviorInfo", "CallActivityEvents", "CampaignInfo",
    "CloudAppEvents", "CloudAuditEvents", "CloudDnsEvents", "CloudKeyVaultEvents",
    "CloudPolicyEnforcementEvents", "CloudProcessEvents", "CloudStorageAggregatedEvents",
    "DataSecurityBehaviors", "DataSecurityEvents", "DeviceBaselineComplianceAssessment",
    "DeviceBaselineComplianceAssessmentKB", "DeviceBaselineComplianceProfiles", "DeviceEvents",
    "DeviceFileCertificateInfo", "DeviceFileEvents", "DeviceImageLoadEvents", "DeviceInfo",
    "DeviceLogonEvents", "DeviceNetworkEvents", "DeviceNetworkInfo", "DeviceProcessEvents",
    "DeviceRegistryEvents", "DeviceTvmBrowserExtensions", "DeviceTvmBrowserExtensionsKB",
    "DeviceTvmCertificateInfo", "DeviceTvmHardwareFirmware", "DeviceTvmInfoGathering",
    "DeviceTvmInfoGatheringKB", "DeviceTvmSecureConfigurationAssessment",
    "DeviceTvmSecureConfigurationAssessmentKB", "DeviceTvmSoftwareEvidenceBeta",
    "DeviceTvmSoftwareInventory", "DeviceTvmSoftwareVulnerabilities",
    "DeviceTvmSoftwareVulnerabilitiesKB", "DisruptionAndResponseEvents", "EmailAttachmentInfo",
    "EmailEvents", "EmailPostDeliveryEvents", "EmailUrlInfo", "EntraIdSignInEvents",
    "EntraIdSpnSignInEvents", "ExposureGraphEdges", "ExposureGraphNodes",
    "FileMaliciousContentInfo", "GraphAPIAuditEvents", "IdentityAccountInfo",
    "IdentityDirectoryEvents", "IdentityEvents", "IdentityInfo", "IdentityLogonEvents",
    "IdentityQueryEvents", "MessageContents", "MessageEvents", "MessagePostDeliveryEvents",
    "MessageUrlInfo", "OAuthAppInfo", "UrlClickEvents",
  ]
  reserved_names = concat(local.table_names, ["AssignedIPAddresses", "DeviceFromIP", "FileProfile", "SeenBy"])
}

# ---- gather -------------------------------------------------------------------------------------
locals {
  dir_files = var.functions_dir != null ? fileset(var.functions_dir, "**/*.{yaml,yml}") : toset([])

  # A file that is not YAML, or not a mapping, keeps a marker string so the checks below can name it.
  file_functions = [
    for f in local.dir_files : {
      file   = f
      source = "functions_dir"
      folder = join("/", slice(split("/", f), 0, length(split("/", f)) - 1))
      stem   = trimsuffix(trimsuffix(basename(f), ".yaml"), ".yml")
      raw    = try(yamldecode(file("${var.functions_dir}/${f}")), "__YAML_PARSE_ERROR__")
    }
  ]

  all_functions = concat(
    [
      for f in local.file_functions : {
        key    = try(tostring(f.raw.id), f.stem)
        file   = f.file
        source = f.source
        folder = f.folder
        raw    = f.raw
      }
    ],
    [
      for k, v in var.functions : {
        key    = k
        file   = "functions[\"${k}\"]"
        source = "functions"
        folder = ""
        raw    = v
      }
    ],
  )

  # Grouped by id, so two functions claiming one id are reported rather than one silently winning.
  functions_by_key = { for f in local.all_functions : f.key => f... }
  functions        = { for k, fs in local.functions_by_key : k => fs[0] }

  # Grouped by name, the identifier queries call: two functions with one name would shadow each other.
  keys_by_name = {
    for k, f in local.functions : try(tostring(f.raw.name), "") => k... if try(tostring(f.raw.name), "") != ""
  }
}

# ---- check ---------------------------------------------------------------------------------------
locals {
  parameter_violations = {
    for k, f in local.functions : k => flatten([
      for i, p in try(concat(f.raw.parameters, []), []) : compact([
        can(keys(p)) ? "" : "${f.file}: parameters[${i}] must be a mapping with name and type",
        can(keys(p)) && length(setsubtract(try(keys(p), []), local.parameter_keys)) > 0 ? "${f.file}: parameters[${i}] has unknown key(s) ${join(", ", sort(setsubtract(try(keys(p), []), local.parameter_keys)))}; allowed: ${join(", ", local.parameter_keys)}" : "",
        can(keys(p)) && !can(regex(local.identifier_pattern, p.name)) ? "${f.file}: parameters[${i}].name must be a Kusto name: letters, numbers and underscores, not starting with a number" : "",
        can(keys(p)) && !contains(local.parameter_types, try(lower(tostring(p.type)), "")) ? "${f.file}: parameters[${i}].type must be a Kusto scalar type, one of ${join(", ", local.parameter_types)}" : "",
        can(keys(p)) && try(lower(tostring(p.type)), "") == "string" && try(p.default, null) != null && !can(regex("^(\".*\"|'.*')$", tostring(p.default))) ? "${f.file}: parameters[${i}].default is text, so give it KQL's own quotes, such as \"'x'\" in YAML; Graph refuses it bare" : "",
        can(keys(p)) && try(p.default, null) != null && !can(tostring(p.default)) ? "${f.file}: parameters[${i}].default must be a single value, written as the function's signature would write it" : "",
      ])
    ])
  }

  function_violations = {
    for k, f in local.functions : k => !can(keys(f.raw)) ? ["${f.file}: not readable as a YAML mapping"] : compact(concat(
      [
        can(regex(local.id_pattern, k)) ? "" : "${f.file}: id ${k} must start with a letter and hold only letters, numbers, dashes or underscores, at most 100 characters",
        length(setsubtract(keys(f.raw), local.top_keys)) == 0 ? "" : "${f.file}: unknown key(s) ${join(", ", sort(setsubtract(keys(f.raw), local.top_keys)))}; allowed: ${join(", ", local.top_keys)}",
        can(regex(local.identifier_pattern, f.raw.name)) ? "" : "${f.file}: name is required, and must be a Kusto name: letters, numbers and underscores, not starting with a number",
        contains(local.reserved_names, try(tostring(f.raw.name), "")) ? "${f.file}: name ${f.raw.name} is an advanced hunting table or built-in function, which the saved function would hide" : "",
        try(length(trimspace(tostring(f.raw.body))) > 0, false) ? "" : "${f.file}: body is required: the function's KQL",
        try(f.raw.description, null) == null || can(tostring(f.raw.description)) ? "" : "${f.file}: description must be text",
        try(f.raw.path, null) == null || can(tostring(f.raw.path)) ? "" : "${f.file}: path must be text, such as identity/kerberos",
        try(f.raw.parameters, null) == null || can(concat(f.raw.parameters, [])) ? "" : "${f.file}: parameters must be a list",
        try(f.raw.metadata, null) == null || can(keys(f.raw.metadata)) ? "" : "${f.file}: metadata must be a mapping",
      ],
      local.parameter_violations[k],
      [
        for name, count in { for p in try(concat(f.raw.parameters, []), []) : try(tostring(p.name), "") => true... } :
        "${f.file}: parameter ${name} is declared more than once" if name != "" && length(count) > 1
      ],
    ))
  }

  schema_violations = sort(concat(
    [
      for k, fs in local.functions_by_key :
      "function id ${k} is used by more than one function: ${join(", ", [for f in fs : f.file])}" if length(fs) > 1
    ],
    [
      for name, ks in local.keys_by_name :
      "function name ${name} is used by more than one function: ${join(", ", [for k in ks : local.functions[k].file])}" if length(ks) > 1
    ],
    flatten(values(local.function_violations)),
  ))
}

# ---- work around the beta API ----------------------------------------------------------------------
locals {
  # Graph beta checks a function's KQL without knowing the tables or the function's parameters, and
  # refuses any name it cannot place. It does place a table written table('Name'), so a let line gives
  # each table that name. With a table that does not exist in the union, Graph no longer knows every
  # column, so it takes a parameter for a column and lets it through; isfuzzy leaves that table out
  # when the function runs. A table the body defines for itself is left alone.
  let_lines = {
    for k, f in local.functions : k => !var.graph_save_workaround ? [] : [
      for t in sort(distinct(concat(local.table_names, var.additional_tables))) :
      length(try(concat(f.raw.parameters, []), [])) > 0 ? "let ${t} = union isfuzzy=true table('LdoNoSuchTable'), table('${t}');" : "let ${t} = table('${t}');"
      if try(length(regexall("(^|[^A-Za-z0-9_'\".])${t}($|[^A-Za-z0-9_'\"])", f.raw.body)) > 0 && length(regexall("(^|[^A-Za-z0-9_])let\\s+${t}\\s*=", f.raw.body)) == 0, false)
    ]
  }
}

# ---- normalise -----------------------------------------------------------------------------------
locals {
  # Description and path are always sent, as empty text when unset: Graph updates with PATCH, which
  # leaves out what a body leaves out, so removing either from a file must send it empty to clear it.
  # Every access is guarded with try() so a function that failed a check never crashes evaluation;
  # only functions without problems get a body, and the guard fails the plan for the rest.
  function_bodies = {
    for k, f in local.functions : k => {
      id          = k
      name        = try(tostring(f.raw.name), k)
      description = try(coalesce(tostring(f.raw.description)), "")
      path        = try(coalesce(tostring(f.raw.path)), f.folder)
      body = join("\n", concat(
        length(local.let_lines[k]) > 0 ? ["// Added by Terraform so that Graph saves this function: see the module's README."] : [],
        local.let_lines[k],
        [try(trimspace(tostring(f.raw.body)), "")],
      ))
      isShared = true
      inputParameters = [
        for p in try(concat(f.raw.parameters, []), []) : {
          for pk, pv in {
            name         = try(tostring(p.name), null)
            cslType      = try(lower(tostring(p.type)), null)
            defaultValue = try(tostring(p.default), null)
          } : pk => pv if pv != null
        }
      ]
    } if length(local.function_violations[k]) == 0 && length(local.functions_by_key[k]) == 1
  }
}

# The provider looks for these in every answer from Graph. An expression that also fits one that worked
# would send the call again, so each has to come after a status of 400 or more. One that names the
# RESPONSE itself is used as it is.
locals {
  retry_expressions = [
    for expression in coalesce(var.retry_error_message_regex, []) :
    strcontains(expression, "RESPONSE") ? expression : "(?s)RESPONSE [45][0-9]{2}: .*(?:${expression})"
  ]
  retry = length(local.retry_expressions) == 0 ? null : { error_message_regex = local.retry_expressions }
}
