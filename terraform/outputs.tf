# ==============================================================================
# Terraform Outputs
# ==============================================================================

output "resource_group_name" {
  description = "Azure Resource Group containing all lab resources."
  value       = azurerm_resource_group.main.name
}

output "location" {
  description = "Azure region where resources are deployed."
  value       = azurerm_resource_group.main.location
}

output "app_vm_public_ip" {
  description = "Public IPv4 address of the Application VM."
  value       = azurerm_linux_virtual_machine.app.public_ip_address
}

output "app_vm_private_ip" {
  description = "Private IPv4 address of the Application VM."
  value       = azurerm_linux_virtual_machine.app.private_ip_address
}

output "monitor_vm_public_ip" {
  description = "Public IPv4 address of the Monitoring VM."
  value       = azurerm_linux_virtual_machine.monitor.public_ip_address
}

output "monitor_vm_private_ip" {
  description = "Private IPv4 address of the Monitoring VM."
  value       = azurerm_linux_virtual_machine.monitor.private_ip_address
}

output "application_url" {
  description = "URL of the Nginx demonstration website."
  value       = "http://${azurerm_linux_virtual_machine.app.public_ip_address}/"
}

output "nagios_dashboard_url" {
  description = "URL of the Nagios Core web dashboard (package path /nagios4/)."
  value       = "http://${azurerm_linux_virtual_machine.monitor.public_ip_address}/nagios4/"
}

output "generated_inventory_path" {
  description = "Path to the dynamically generated Ansible inventory file."
  value       = local_file.ansible_inventory.filename
}
