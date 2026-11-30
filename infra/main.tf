# Véletlen végződés, mert az ACR nevének világszerte egyedinek kell lennie
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

locals {
  name = "${var.prefix}-${random_string.suffix.result}"
}

# Új resource group: minden, amit a Terraform kezel, ide kerül
resource "azurerm_resource_group" "rg" {
  name     = "rg-${var.prefix}-aks"
  location = var.location
}

# Privát image-tároló. Admin jelszó kikapcsolva: az AKS identitással fér hozzá
resource "azurerm_container_registry" "acr" {
  name                = "acr${var.prefix}${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "Basic"
  admin_enabled       = false
}

# Központi naplótár: ide mennek a klaszter-, app- és WAF-logok
resource "azurerm_log_analytics_workspace" "law" {
  name                = "log-${local.name}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 1 # költségvédelem
}

# Alkalmazásszintű felügyelet (kérések, hibák, válaszidők)
resource "azurerm_application_insights" "appi" {
  name                = "appi-${local.name}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  workspace_id        = azurerm_log_analytics_workspace.law.id
  application_type    = "web"
}

# A meglévő SQL szerver: csak hivatkozunk rá, a Terraform nem kezeli
data "azurerm_mssql_server" "sql" {
  name                = var.sql_server_name
  resource_group_name = var.sql_server_rg
}
