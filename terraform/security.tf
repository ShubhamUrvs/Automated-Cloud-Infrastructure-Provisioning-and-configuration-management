# ==============================================================================
# Network Security Groups (Least-Privilege Firewall Rules)
# ==============================================================================

# ------------------------------------------------------------------------------
# Application VM Network Security Group
# ------------------------------------------------------------------------------
resource "azurerm_network_security_group" "app" {
  name                = "${var.project_name}-app-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = merge(local.common_tags, { role = "application" })
}

# Allow SSH (TCP 22) only from administrator CIDR
resource "azurerm_network_security_rule" "app_ssh_admin" {
  name                        = "Allow-SSH-From-Admin"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "22"
  source_address_prefix       = var.admin_source_cidr
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.main.name
  network_security_group_name = azurerm_network_security_group.app.name
}

# Allow SSH (TCP 22) from Monitoring VM private IP for Nagios check_ssh
resource "azurerm_network_security_rule" "app_ssh_monitor" {
  name                        = "Allow-SSH-From-Monitor"
  priority                    = 110
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "22"
  source_address_prefix       = "${azurerm_network_interface.monitor.private_ip_address}/32"
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.main.name
  network_security_group_name = azurerm_network_security_group.app.name
}

# Allow HTTP (TCP 80) from Internet if allow_public_http=true, else only admin CIDR
resource "azurerm_network_security_rule" "app_http_user" {
  name                        = "Allow-HTTP-User"
  priority                    = 120
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "80"
  source_address_prefix       = var.allow_public_http ? "Internet" : var.admin_source_cidr
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.main.name
  network_security_group_name = azurerm_network_security_group.app.name
}

# Allow HTTP (TCP 80) from Monitoring VM private IP for Nagios check_http
resource "azurerm_network_security_rule" "app_http_monitor" {
  name                        = "Allow-HTTP-From-Monitor"
  priority                    = 130
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "80"
  source_address_prefix       = "${azurerm_network_interface.monitor.private_ip_address}/32"
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.main.name
  network_security_group_name = azurerm_network_security_group.app.name
}

# Allow NRPE (TCP 5666) strictly from the Monitoring VM private IP
resource "azurerm_network_security_rule" "app_nrpe_monitor" {
  name                        = "Allow-NRPE-From-Monitor"
  priority                    = 140
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "5666"
  source_address_prefix       = "${azurerm_network_interface.monitor.private_ip_address}/32"
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.main.name
  network_security_group_name = azurerm_network_security_group.app.name
}

# Allow ICMP (Ping) from Monitoring VM private IP for Nagios host/PING checks
resource "azurerm_network_security_rule" "app_icmp_monitor" {
  name                        = "Allow-ICMP-From-Monitor"
  priority                    = 150
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Icmp"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "${azurerm_network_interface.monitor.private_ip_address}/32"
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.main.name
  network_security_group_name = azurerm_network_security_group.app.name
}

# Explicitly deny NRPE (TCP 5666) from every other source (defense in depth)
resource "azurerm_network_security_rule" "app_nrpe_deny_other" {
  name                        = "Deny-NRPE-All-Other"
  priority                    = 4000
  direction                   = "Inbound"
  access                      = "Deny"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "5666"
  source_address_prefix       = "*"
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.main.name
  network_security_group_name = azurerm_network_security_group.app.name
}

# ------------------------------------------------------------------------------
# Monitoring VM Network Security Group
# ------------------------------------------------------------------------------
resource "azurerm_network_security_group" "monitor" {
  name                = "${var.project_name}-monitor-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = merge(local.common_tags, { role = "monitoring" })
}

# Allow SSH (TCP 22) only from administrator CIDR
resource "azurerm_network_security_rule" "monitor_ssh_admin" {
  name                        = "Allow-SSH-From-Admin"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "22"
  source_address_prefix       = var.admin_source_cidr
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.main.name
  network_security_group_name = azurerm_network_security_group.monitor.name
}

# Allow HTTP (TCP 80) for Nagios dashboard only from administrator CIDR
resource "azurerm_network_security_rule" "monitor_http_admin" {
  name                        = "Allow-Nagios-HTTP-From-Admin"
  priority                    = 110
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "80"
  source_address_prefix       = var.admin_source_cidr
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.main.name
  network_security_group_name = azurerm_network_security_group.monitor.name
}

# ------------------------------------------------------------------------------
# NIC-to-NSG Associations
# ------------------------------------------------------------------------------
resource "azurerm_network_interface_security_group_association" "app" {
  network_interface_id      = azurerm_network_interface.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "azurerm_network_interface_security_group_association" "monitor" {
  network_interface_id      = azurerm_network_interface.monitor.id
  network_security_group_id = azurerm_network_security_group.monitor.id
}
