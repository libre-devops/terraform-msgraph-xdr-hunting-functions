output "functions" {
  description = "Every function the module manages, with its name, folder, parameters and source."
  value       = module.hunting_functions.functions
}

output "ids" {
  description = "Function id to the id Graph returns."
  value       = module.hunting_functions.ids
}

output "resource_ids" {
  description = "Function id to the resource id Graph generates."
  value       = module.hunting_functions.resource_ids
}
