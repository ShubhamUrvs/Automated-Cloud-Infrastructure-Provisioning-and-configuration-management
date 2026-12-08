# ==============================================================================
# Azure Linux Virtual Machines (Application VM & Monitoring VM)
# ==============================================================================

resource "azurerm_linux_virtual_machine" "app" {
  name                            = "${var.project_name}-app-vm"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  size                            = var.vm_size
  admin_username                  = var.admin_username
  disable_password_authentication = true

  network_interface_ids = [
    azurerm_network_interface.app.id,
  ]

  admin_ssh_key {
    username   = var.admin_username
    public_key = local.ssh_public_key_content
  }

  os_disk {
    name                 = "${var.project_name}-app-osdisk"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = var.vm_image_publisher
    offer     = var.vm_image_offer
    sku       = var.vm_image_sku
    version   = var.vm_image_version
  }

  tags = merge(local.common_tags, { role = "application" })

  lifecycle {
    precondition {
      condition = (
        (var.ssh_public_key != null && trimspace(var.ssh_public_key) != "") ||
        (var.ssh_public_key_path != null && trimspace(var.ssh_public_key_path) != "")
      )
      error_message = "Provide either ssh_public_key_path or ssh_public_key in terraform.tfvars."
    }
  }
}

resource "azurerm_linux_virtual_machine" "monitor" {
  name                            = "${var.project_name}-monitor-vm"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  size                            = var.vm_size
  admin_username                  = var.admin_username
  disable_password_authentication = true

  network_interface_ids = [
    azurerm_network_interface.monitor.id,
  ]

  admin_ssh_key {
    username   = var.admin_username
    public_key = local.ssh_public_key_content
  }

  os_disk {
    name                 = "${var.project_name}-monitor-osdisk"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = var.vm_image_publisher
    offer     = var.vm_image_offer
    sku       = var.vm_image_sku
    version   = var.vm_image_version
  }

  tags = merge(local.common_tags, { role = "monitoring" })
}
