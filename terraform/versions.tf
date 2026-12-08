# ==============================================================================
# Terraform and Provider Version Constraints
# ==============================================================================
# Pins compatible versions for Terraform, the Azure Resource Manager (azurerm)
# provider, and the local provider used to render the Ansible inventory file.

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}
