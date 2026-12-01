# A Terraform state az Azure Storage-ban van, nem a Cloud Shellben
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "sttfstateXXXXX"
    container_name       = "tfstate"
    key                  = "aks-waf-hazi.tfstate"
  }
}
