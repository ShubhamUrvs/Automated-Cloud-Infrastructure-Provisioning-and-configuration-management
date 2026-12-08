# ==============================================================================
# Input Variables
# ==============================================================================

variable "subscription_id" {
  description = "Optional Azure Subscription ID. Leave null to use ARM_SUBSCRIPTION_ID or the active `az login` subscription."
  type        = string
  default     = null

  validation {
    condition = (
      var.subscription_id == null ||
      can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.subscription_id))
    )
    error_message = "subscription_id must be null or a valid UUID (e.g., 00000000-0000-0000-0000-000000000000)."
  }
}

variable "project_name" {
  description = "Short lowercase prefix used for naming Azure resources and tags."
  type        = string
  default     = "int333-mon"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,24}$", var.project_name))
    error_message = "project_name must be 3-24 characters of lowercase letters, numbers, and hyphens."
  }
}

variable "environment" {
  description = "Deployment environment tag (e.g., lab, dev, staging, prod)."
  type        = string
  default     = "lab"

  validation {
    condition     = contains(["lab", "dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: lab, dev, staging, prod."
  }
}

variable "owner" {
  description = "Owner tag identifying the student or team responsible for the resources."
  type        = string
  default     = "int333-student"

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "owner must not be empty."
  }
}

variable "location" {
  description = "Azure region where resources will be created (verify regional quota in Azure for Students)."
  type        = string
  default     = "centralindia"

  validation {
    condition     = length(trimspace(var.location)) > 0
    error_message = "location must not be empty."
  }
}

variable "resource_group_name" {
  description = "Name of the Azure Resource Group to create for all project resources."
  type        = string
  default     = "rg-int333-monitoring-lab"

  validation {
    condition     = can(regex("^[a-zA-Z0-9._()-]{1,90}$", var.resource_group_name))
    error_message = "resource_group_name must be 1-90 valid Azure Resource Group name characters."
  }
}

variable "vnet_address_space" {
  description = "CIDR block for the Virtual Network."
  type        = string
  default     = "10.33.0.0/16"

  validation {
    condition     = can(cidrhost(var.vnet_address_space, 0))
    error_message = "vnet_address_space must be a valid IPv4 CIDR block (e.g., 10.33.0.0/16)."
  }
}

variable "subnet_address_prefix" {
  description = "CIDR block for the shared VM subnet inside the Virtual Network."
  type        = string
  default     = "10.33.1.0/24"

  validation {
    condition     = can(cidrhost(var.subnet_address_prefix, 0))
    error_message = "subnet_address_prefix must be a valid IPv4 CIDR block (e.g., 10.33.1.0/24)."
  }
}

variable "vm_size" {
  description = "Azure VM size for both VMs. Check Azure for Students quota and pricing before deployment."
  type        = string
  default     = "Standard_B1s"

  validation {
    condition     = can(regex("^Standard_[A-Za-z0-9_]+$", var.vm_size))
    error_message = "vm_size must be a valid Azure Standard VM SKU (e.g., Standard_B1s, Standard_B1ms, Standard_B2s)."
  }
}

variable "admin_username" {
  description = "Linux administrator username created on both Ubuntu VMs."
  type        = string
  default     = "azureuser"

  validation {
    condition = (
      can(regex("^[a-z_][a-z0-9_-]{0,31}$", var.admin_username)) &&
      !contains(["root", "admin", "administrator", "ubuntu", "nagios"], var.admin_username)
    )
    error_message = "admin_username must be a valid Linux username and must not be root, admin, administrator, ubuntu, or nagios."
  }
}

variable "ssh_public_key_path" {
  description = "Path to your SSH public key file (.pub) used for VM login. Leave null only if supplying ssh_public_key directly."
  type        = string
  default     = null
}

variable "ssh_public_key" {
  description = "Optional raw SSH public key string (used if ssh_public_key_path is null)."
  type        = string
  default     = null
}

variable "ssh_private_key_path" {
  description = "Path to your SSH private key written into Ansible inventory (path string only; key file is never read by Terraform)."
  type        = string

  validation {
    condition     = length(trimspace(var.ssh_private_key_path)) > 0 && !endswith(trimspace(var.ssh_private_key_path), ".pub")
    error_message = "ssh_private_key_path must point to your private key (not the .pub public key file)."
  }
}

variable "admin_source_cidr" {
  description = "Your workstation public IP in CIDR notation (e.g., 203.0.113.10/32) allowed to access SSH and Nagios."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_source_cidr, 0)) && var.admin_source_cidr != "0.0.0.0/0"
    error_message = "admin_source_cidr must be a valid CIDR (e.g., x.x.x.x/32) and cannot be 0.0.0.0/0 for least-privilege security."
  }
}

variable "allow_public_http" {
  description = "If true, allow TCP 80 (Nginx website) from the internet (*). If false, allow TCP 80 only from admin_source_cidr and the monitoring VM."
  type        = bool
  default     = false
}

variable "vm_image_publisher" {
  description = "Ubuntu Azure Marketplace image publisher."
  type        = string
  default     = "Canonical"
}

variable "vm_image_offer" {
  description = "Ubuntu Azure Marketplace image offer (Ubuntu 24.04 LTS)."
  type        = string
  default     = "ubuntu-24_04-lts"
}

variable "vm_image_sku" {
  description = "Ubuntu Azure Marketplace image SKU."
  type        = string
  default     = "server"
}

variable "vm_image_version" {
  description = "Ubuntu Azure Marketplace image version."
  type        = string
  default     = "latest"
}
