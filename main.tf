# The schema guard: one place where every problem found in locals.tf fails the plan together, so an
# analyst sees every problem across every file in a single run instead of one apply at a time.
resource "terraform_data" "schema_guard" {
  lifecycle {
    precondition {
      condition     = length(local.schema_violations) == 0
      error_message = "${length(local.schema_violations)} saved function problem(s):\n  - ${join("\n  - ", local.schema_violations)}"
    }
  }
}

# One saved advanced hunting function per checked function, from the YAML directory and the HCL
# input alike. The id is the caller's (the file name by default), so plans stay stable and a
# function keeps its identity across releases. Graph creates with POST to the collection and
# updates with PATCH on the function, which is what msgraph_resource does. Every function is shared
# with the organisation: Graph requires it of an application, and it cannot change after creation.
resource "msgraph_resource" "this" {
  for_each = local.function_bodies

  url                     = "security/huntingSavedFunctions"
  api_version             = var.api_version
  body                    = each.value
  create_method           = "POST"
  update_method           = "PATCH"
  ignore_missing_property = true

  response_export_values = {
    function_type = "functionType"
    id            = "id"
    name          = "name"
    resource_id   = "resourceId"
  }

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  depends_on = [terraform_data.schema_guard]
}
