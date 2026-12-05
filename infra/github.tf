# ---------- A GitHub Actions identitása (jelszó nélküli belépés, OIDC) ----------
variable "github_repo" {
  default = "solkimm1977@273367815/aks-waf-hazi@1478237326"
}

# A saját előfizetésünk adatai (tenant ID, subscription ID) a kimenetekhez
data "azurerm_client_config" "current" {}

# A pipeline belépőkártyája
resource "azurerm_user_assigned_identity" "github" {
  name                = "id-github-${local.name}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
}

# Federáció: csak a mi repónk main ágán futó workflow kaphatja meg
resource "azurerm_federated_identity_credential" "github_main" {
  name                = "fic-github-main"
  resource_group_name = azurerm_resource_group.rg.name
  parent_id           = azurerm_user_assigned_identity.github.id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = "https://token.actions.githubusercontent.com"
  subject             = "repo:${var.github_repo}:ref:refs/heads/main"
}

# Jog: feltölthet image-et az ACR-be
resource "azurerm_role_assignment" "github_acr_push" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
}

# Jog: lekérheti az AKS-elérést a telepítéshez
resource "azurerm_role_assignment" "github_aks_user" {
  scope                = azurerm_kubernetes_cluster.aks.id
  role_definition_name = "Azure Kubernetes Service Cluster User Role"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
}

# Ezt a hármat kell beírni a GitHub változói közé
output "github_AZURE_CLIENT_ID" {
  value = azurerm_user_assigned_identity.github.client_id
}
output "github_AZURE_TENANT_ID" {
  value = data.azurerm_client_config.current.tenant_id
}
output "github_AZURE_SUBSCRIPTION_ID" {
  value = data.azurerm_client_config.current.subscription_id
}
