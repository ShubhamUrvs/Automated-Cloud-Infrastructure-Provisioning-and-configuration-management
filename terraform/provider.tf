# ==============================================================================
# AzureRM Provider Configuration
# ==============================================================================
# Authenticates using your active Azure CLI session (`az login`).
# Never hardcode client secrets, passwords, or access tokens here.
# If `subscription_id` is omitted (null), Terraform reads `ARM_SUBSCRIPTION_ID`
# from your environment or uses the subscription configured for Azure CLI.

provider "azurerm" {
  features {}
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "core"
}
