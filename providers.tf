terraform {
  required_version = ">= 1.9.0, < 2.0.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.14"
    }
  }

  backend "azurerm" {
    # Backend details are supplied by backend.local.hcl locally and by the
    # GitHub Actions environment at init time. No access keys are stored here.
    use_azuread_auth = true
  }
}

provider "azurerm" {
  features {}

  # Microsoft.ContainerInstance is checked and registered during setup.
  # Avoid having Terraform silently attempt subscription-wide registrations.
  resource_provider_registrations = "none"
}
