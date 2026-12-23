# GMK's application syncs reference this registration ID. The agent itself
# runs under Docker Compose on GMK.
resource "arcane_environment" "gmk" {
  count = var.gmk_environment_enabled ? 1 : 0

  name    = "6194cicero-gmk-g3"
  enabled = true

  lifecycle {
    prevent_destroy = true
  }
}

# Settings requests are proxied to the agent. Enable this only once it is online
# so the first environment-registration apply does not require a running agent.
resource "arcane_settings" "gmk" {
  count = var.gmk_environment_enabled && var.gmk_settings_enabled ? 1 : 0

  environment_id = arcane_environment.gmk[0].id

  auto_update                 = "false"
  polling_enabled             = "false"
  image_event_watcher_enabled = "false"
  auto_heal_enabled           = "false"
  scheduled_prune_enabled     = "false"
  image_auto_patch_enabled    = "false"
  vulnerability_scan_enabled  = "false"
}
