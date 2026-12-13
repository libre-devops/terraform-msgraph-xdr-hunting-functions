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

variable "retry_error_message_regex" {
  description = <<DESC
Regular expressions matched against Graph error messages to retry on, beyond the transient errors
(408, 429 and 5xx) the provider always retries. Null retries only those.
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
