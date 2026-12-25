variable "additional_tables" {
  description = <<DESC
Tables your functions query that are not advanced hunting's own, such as Microsoft Sentinel's
SecurityIncident or a custom table. Graph refuses a function that names a table the module does not
know, because graph_save_workaround then adds no line for it.
DESC
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for t in var.additional_tables : can(regex("^[A-Za-z_][A-Za-z0-9_]*$", t))])
    error_message = "Each additional_tables entry must be a table name: letters, numbers and underscores, not starting with a number."
  }
}

variable "api_version" {
  description = <<DESC
Microsoft Graph API version for every saved function call. Saved hunting functions are beta only,
so the default is beta; move to v1.0 when Microsoft promotes the API.
DESC
  type        = string
  default     = "beta"

  validation {
    condition     = contains(["beta", "v1.0"], var.api_version)
    error_message = "api_version must be beta or v1.0."
  }
}

variable "functions" {
  description = <<DESC
Saved functions written in HCL, keyed by function id, in the same shape as the YAML files (name,
description, path, parameters, body, metadata). The YAML directory is the analyst's path; this
input is for functions a calling stack generates. Checked by the same rules as the files.
DESC
  type        = any
  default     = {}

  validation {
    condition     = can({ for k, v in var.functions : k => v })
    error_message = "functions must be a map of objects keyed by function id."
  }
}

variable "functions_dir" {
  description = <<DESC
Directory of saved functions, one *.yaml or *.yml file per function. The file name is the
function's id unless the file sets id, and the folders between this directory and the file are its
path (the folder the Defender portal shows it in) unless the file sets path. Every file is checked
at plan time, and the plan names each file that fails. Null reads no directory.
DESC
  type        = string
  default     = null
}

variable "graph_save_workaround" {
  description = <<DESC
Puts a let line above each function's KQL for every table it uses, so that Graph beta saves it. Graph
otherwise refuses any function that uses a table or a parameter. The KQL itself is not changed. Set
false once Microsoft fixes this.
DESC
  type        = bool
  default     = true
  nullable    = false
}

variable "retry_error_message_regex" {
  description = <<DESC
Regular expressions for errors from Graph to retry on, beyond the ones the provider always retries
(408, 429 and 5xx). Null or an empty list retries only those. Each is looked for in the status, the
error code and the message of an answer that failed, such as "does not exist". One that fits a 404
makes a refresh of something deleted outside Terraform wait until the read timeout.
DESC
  type        = list(string)
  default     = null
}

variable "timeouts" {
  description = "Timeouts for each saved function's create, read, update and delete, as Go durations such as 5m. Unset keys use the provider's defaults."
  type = object({
    create = optional(string)
    delete = optional(string)
    read   = optional(string)
    update = optional(string)
  })
  default = {}
}
