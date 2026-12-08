# ==============================================================================
# Core Resource Group, Common Tags, and Dynamic Ansible Inventory Bridge
# ==============================================================================

locals {
  common_tags = {
    project     = var.project_name
    environment = var.environment
    owner       = var.owner
    managed_by  = "terraform"
  }

  # Read public key content from file if ssh_public_key is not provided directly.
  ssh_public_key_content = (
    var.ssh_public_key != null && trimspace(var.ssh_public_key) != ""
    ? trimspace(var.ssh_public_key)
    : trimspace(file(pathexpand(var.ssh_public_key_path)))
  )
}

resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location
  tags     = local.common_tags
}

# ------------------------------------------------------------------------------
# Dynamic IP Bridge: Generate Ansible inventory using live Azure VM IP values
# ------------------------------------------------------------------------------
# Written to <repo-root>/ansible/inventory/hosts.ini regardless of working dir.
resource "local_file" "ansible_inventory" {
  content = templatefile("${path.module}/hosts.tftpl", {
    app_public_ip      = azurerm_linux_virtual_machine.app.public_ip_address
    app_private_ip     = azurerm_linux_virtual_machine.app.private_ip_address
    monitor_public_ip  = azurerm_linux_virtual_machine.monitor.public_ip_address
    monitor_private_ip = azurerm_linux_virtual_machine.monitor.private_ip_address
    admin_username     = var.admin_username
    private_key_path   = var.ssh_private_key_path
  })

  filename        = "${path.module}/../ansible/inventory/hosts.ini"
  file_permission = "0600"

  depends_on = [
    azurerm_linux_virtual_machine.app,
    azurerm_linux_virtual_machine.monitor
  ]
}
