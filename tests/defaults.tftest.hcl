# Plan-time tests with a mocked msgraph provider: no cloud, no credentials. They pin the contract:
# YAML files and HCL functions go through one normaliser (snake_case in, Graph camelCase out), the
# file name and folders give the id and path unless the file sets them, every function is shared,
# and the schema guard fails a plan that carries any problem, one run per kind of problem.

mock_provider "msgraph" {}

run "nothing_by_default" {
  command = plan

  assert {
    condition     = length(msgraph_resource.this) == 0
    error_message = "With no directory and no HCL functions, nothing should be created."
  }
}

run "reads_the_directory" {
  command = plan

  variables {
    functions_dir = "tests/fixtures/valid"
  }

  assert {
    condition     = toset(keys(msgraph_resource.this)) == toset(["recent-process-events", "service-tickets-for-account", "TriageHelpers"])
    error_message = "Each file should become one function, keyed by its file name or the id it sets."
  }

  assert {
    condition     = msgraph_resource.this["recent-process-events"].body.id == "recent-process-events" && msgraph_resource.this["recent-process-events"].url == "security/huntingSavedFunctions"
    error_message = "The function's id should be its file name, sent to the saved functions collection."
  }

  assert {
    condition     = msgraph_resource.this["recent-process-events"].body.path == "endpoint" && msgraph_resource.this["service-tickets-for-account"].body.path == "identity/kerberos"
    error_message = "The folders between the directory and the file should become the function's path."
  }

  assert {
    condition     = msgraph_resource.this["TriageHelpers"].body.path == "triage"
    error_message = "A path set in the file should win over the folder."
  }

  assert {
    condition     = alltrue([for k, r in msgraph_resource.this : r.body.isShared == true])
    error_message = "Every function should be shared with the organisation."
  }

  assert {
    condition     = msgraph_resource.this["recent-process-events"].body.inputParameters[1].cslType == "timespan" && msgraph_resource.this["recent-process-events"].body.inputParameters[1].defaultValue == "1d"
    error_message = "Parameter types should be sent in lower case as cslType, and defaults as defaultValue."
  }

  assert {
    condition     = !contains(keys(msgraph_resource.this["recent-process-events"].body.inputParameters[0]), "defaultValue")
    error_message = "A parameter without a default should send no defaultValue."
  }

  assert {
    condition     = msgraph_resource.this["TriageHelpers"].body.description == ""
    error_message = "A function without a description should send it empty, so PATCH clears an old one."
  }

  assert {
    condition     = !endswith(msgraph_resource.this["recent-process-events"].body.body, "\n")
    error_message = "The KQL should be sent without the line break YAML block scalars end with."
  }

  assert {
    condition     = output.functions["recent-process-events"].metadata.owner == "soc-engineering" && !contains(keys(msgraph_resource.this["recent-process-events"].body), "metadata")
    error_message = "metadata should reach the outputs and never the request body."
  }

  assert {
    condition     = output.names["service-tickets-for-account"] == "ServiceTicketsForAccount"
    error_message = "names should map each id to the name queries call."
  }

  expect_failures = [check.functions_described]
}

run "hcl_functions_join_the_directory" {
  command = plan

  variables {
    functions_dir = "tests/fixtures/valid"
    functions = {
      "signins-for-user" = {
        name        = "SignInsForUser"
        description = "Entra ID sign-ins for one user."
        path        = "identity"
        parameters  = [{ name = "upn", type = "string" }]
        body        = "EntraIdSignInEvents | where AccountUpn =~ upn"
      }
    }
  }

  assert {
    condition     = length(msgraph_resource.this) == 4 && output.functions["signins-for-user"].source == "functions"
    error_message = "HCL functions should be created beside the directory's, and say where they came from."
  }

  expect_failures = [check.functions_described]
}

run "adds_a_let_line_for_each_table" {
  command = plan

  variables {
    additional_tables = ["SecurityIncident"]
    functions = {
      plain    = { name = "Plain", description = "x", body = "DeviceInfo | join (DeviceFileEvents) on DeviceId" }
      params   = { name = "Params", description = "x", body = "DeviceInfo | where DeviceName =~ device", parameters = [{ name = "device", type = "string", default = "'x'" }] }
      sentinel = { name = "Sentinel", description = "x", body = "SecurityIncident | take 1" }
      own      = { name = "Own", description = "x", body = "let DeviceInfo = datatable(a:int)[1];\nDeviceInfo" }
      quoted   = { name = "Quoted", description = "x", body = "print t = 'DeviceInfo', u = table('DeviceInfo')" }
      longer   = { name = "Longer", description = "x", body = "MyDeviceInfo2()" }
    }
  }

  assert {
    condition     = msgraph_resource.this["plain"].body.body == "// Added by Terraform so that Graph saves this function: see the module's README.\nlet DeviceFileEvents = table('DeviceFileEvents');\nlet DeviceInfo = table('DeviceInfo');\nDeviceInfo | join (DeviceFileEvents) on DeviceId"
    error_message = "Each table should get a let line, above the KQL as written."
  }

  assert {
    condition     = strcontains(msgraph_resource.this["params"].body.body, "let DeviceInfo = union isfuzzy=true table('LdoNoSuchTable'), table('DeviceInfo');\nDeviceInfo | where DeviceName =~ device")
    error_message = "A function with parameters should get the form that lets a parameter through."
  }

  assert {
    condition     = strcontains(msgraph_resource.this["sentinel"].body.body, "let SecurityIncident = table('SecurityIncident');")
    error_message = "additional_tables should be given a let line too."
  }

  assert {
    condition     = alltrue([for k in ["own", "quoted", "longer"] : !strcontains(msgraph_resource.this[k].body.body, "Added by Terraform")])
    error_message = "A table the body defines, a name in quotes, and a longer name should be left alone."
  }
}

run "workaround_opts_out" {
  command = plan

  variables {
    graph_save_workaround = false
    functions             = { plain = { name = "Plain", description = "x", body = "DeviceInfo" } }
  }

  assert {
    condition     = msgraph_resource.this["plain"].body.body == "DeviceInfo"
    error_message = "With the workaround off, the KQL should be sent as written."
  }
}

run "bare_text_default_fails_the_plan" {
  command = plan

  variables {
    functions = {
      bare = { name = "Bare", description = "x", body = "DeviceInfo", parameters = [{ name = "device", type = "string", default = "x" }] }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "unreadable_files_fail_the_plan" {
  command = plan

  variables {
    functions_dir = "tests/fixtures/broken"
  }

  expect_failures = [terraform_data.schema_guard]
}

run "duplicate_ids_fail_the_plan" {
  command = plan

  variables {
    functions_dir = "tests/fixtures/valid"
    functions = {
      "recent-process-events" = { name = "Other", description = "x", body = "DeviceInfo" }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "duplicate_names_fail_the_plan" {
  command = plan

  variables {
    functions = {
      one = { name = "Same", description = "x", body = "DeviceInfo" }
      two = { name = "Same", description = "x", body = "DeviceInfo" }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "bad_id_fails_the_plan" {
  command = plan

  variables {
    functions = {
      "1st-function" = { name = "First", description = "x", body = "DeviceInfo" }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "unknown_key_fails_the_plan" {
  command = plan

  variables {
    functions = {
      typo = { name = "Typo", description = "x", body = "DeviceInfo", query = "DeviceInfo" }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "missing_name_fails_the_plan" {
  command = plan

  variables {
    functions = {
      nameless = { description = "x", body = "DeviceInfo" }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "name_that_is_not_kusto_fails_the_plan" {
  command = plan

  variables {
    functions = {
      spaced = { name = "Recent events", description = "x", body = "DeviceInfo" }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "table_name_fails_the_plan" {
  command = plan

  variables {
    functions = {
      shadow = { name = "DeviceProcessEvents", description = "x", body = "DeviceInfo" }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "missing_body_fails_the_plan" {
  command = plan

  variables {
    functions = {
      empty = { name = "Empty", description = "x", body = "  " }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "bad_parameter_type_fails_the_plan" {
  command = plan

  variables {
    functions = {
      typed = { name = "Typed", description = "x", body = "DeviceInfo", parameters = [{ name = "n", type = "integer" }] }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "repeated_parameter_fails_the_plan" {
  command = plan

  variables {
    functions = {
      twice = {
        name        = "Twice"
        description = "x"
        body        = "DeviceInfo"
        parameters  = [{ name = "n", type = "long" }, { name = "n", type = "string" }]
      }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "parameters_must_be_a_list" {
  command = plan

  variables {
    functions = {
      mapped = { name = "Mapped", description = "x", body = "DeviceInfo", parameters = { n = "long" } }
    }
  }

  expect_failures = [terraform_data.schema_guard]
}

run "api_version_is_checked" {
  command = plan

  variables {
    api_version = "v2"
  }

  expect_failures = [var.api_version]
}

run "example_functions_pass_the_checks" {
  command = plan

  variables {
    functions_dir = "examples/complete/functions"
  }

  assert {
    condition     = length(msgraph_resource.this) == 2 && msgraph_resource.this["ldo-kerberos-tickets-for-account"].body.path == "identity/kerberos"
    error_message = "The complete example's files should pass the checks and keep the path they set."
  }
}

run "minimal_example_passes_the_checks" {
  command = plan

  variables {
    functions_dir = "examples/minimal/functions"
  }

  assert {
    condition     = length(msgraph_resource.this) == 1 && msgraph_resource.this["canary-function"].body.name == "LdoCanaryFunction"
    error_message = "The minimal example's canary should pass the checks."
  }
}
