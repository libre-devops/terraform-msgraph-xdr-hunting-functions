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
