module "hunting_functions" {
  source = "../.."

  # The smallest valid call: one analyst written YAML file picked up from the functions directory.
  # The canary function returns nothing by construction, so a live apply creates a function that
  # no query depends on.
  functions_dir = "${path.module}/functions"
}
