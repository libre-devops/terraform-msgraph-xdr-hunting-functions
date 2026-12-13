# check blocks run after every plan and apply and warn, without blocking, when an invariant is
# broken. The hard rules are in locals.tf and fail the plan through the schema guard.

# Advisory only: a function without a description still deploys, but an analyst browsing the
# portal's functions cannot tell what it returns or when to use it.
check "functions_described" {
  assert {
    # Muted while schema violations exist: the guard already fails that plan with the real errors.
    condition = length(local.schema_violations) > 0 || alltrue([
      for k, b in local.function_bodies : b.description != ""
    ])
    error_message = "These functions have no description, so analysts cannot tell what they return (advisory): ${join(", ", sort([for k, b in local.function_bodies : local.functions[k].file if b.description == ""]))}"
  }
}
