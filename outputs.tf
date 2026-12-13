output "functions" {
  description = "Every saved function this module manages, by id: its Kusto name, the folder it is shown in, its parameters, where it came from (functions_dir or functions) and the file, and the analyst's own metadata, if it has any."
  value = {
    for k, b in local.function_bodies : k => {
      file       = local.functions[k].file
      metadata   = try(local.functions[k].raw.metadata, null)
      name       = b.name
      parameters = [for p in b.inputParameters : p.name]
      path       = b.path
      source     = local.functions[k].source
    }
  }
}

output "ids" {
  description = "Map of function id to the id Graph returns (the caller's id, so normally the same)."
  value       = { for k, r in msgraph_resource.this : k => try(tostring(r.output.id), k) }
}

output "names" {
  description = "Map of function id to the name queries call it by."
  value       = { for k, b in local.function_bodies : k => b.name }
}

output "resource_ids" {
  description = "Map of function id to the resource id Graph generates for it, distinct from the caller's id."
  value       = { for k, r in msgraph_resource.this : k => try(tostring(r.output.resource_id), null) }
}
