# ---------- AKS klaszter ----------
resource "azurerm_kubernetes_cluster" "aks" {
  name                = "aks-${local.name}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  dns_prefix          = "aks-${local.name}"
  sku_tier            = "Free" # a vezérlősík ingyenes

  default_node_pool {
    name            = "system"
    node_count      = 1
    vm_size         = "Standard_B2s" # 2 vCPU, 4 GB RAM
    os_disk_size_gb = 30
    vnet_subnet_id  = azurerm_subnet.aks.id
    upgrade_settings {
      max_surge = "10%"
    }
  }

  identity {
    type = "SystemAssigned" # a "vezérlő identitás"
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"       # a podok külön címtartományt kapnak
    pod_cidr            = "10.244.0.0/16"
    service_cidr        = "10.20.0.0/16"  # nem fedhet át a VNet-tel
    dns_service_ip      = "10.20.0.10"
  }

  # Workload Identity: jelszó nélküli belépés a podokból (pl. SQL)
  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  # Container Insights: klaszter- és konténerlogok a Log Analyticsbe
  oms_agent {
    log_analytics_workspace_id      = azurerm_log_analytics_workspace.law.id
    msi_auth_for_monitoring_enabled = true
  }
}

# ---------- Container Insights adatgyűjtési szabály ----------
resource "azurerm_monitor_data_collection_rule" "ci" {
  name                = "MSCI-${azurerm_kubernetes_cluster.aks.name}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location

  destinations {
    log_analytics {
      workspace_resource_id = azurerm_log_analytics_workspace.law.id
      name                  = "ciworkspace"
    }
  }
  data_flow {
    streams      = ["Microsoft-ContainerInsights-Group-Default"]
    destinations = ["ciworkspace"]
  }
  data_sources {
    extension {
      name           = "ContainerInsightsExtension"
      extension_name = "ContainerInsights"
      streams        = ["Microsoft-ContainerInsights-Group-Default"]
      extension_json = jsonencode({
        dataCollectionSettings = {
          interval               = "1m"
          namespaceFilteringMode = "Off"
          enableContainerLogV2   = true
        }
      })
    }
  }
}

resource "azurerm_monitor_data_collection_rule_association" "ci" {
  name                    = "ContainerInsightsExtension"
  target_resource_id      = azurerm_kubernetes_cluster.aks.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.ci.id
}

# ---------- Jogosultságok ----------
# Kubelet identitás: letöltheti az image-et az ACR-ből
resource "azurerm_role_assignment" "aks_acr_pull" {
  scope                            = azurerm_container_registry.acr.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.aks.kubelet_identity[0].object_id
  skip_service_principal_aad_check = true
}

# Vezérlő identitás: belső load balancert hozhat létre az AKS subnetben
resource "azurerm_role_assignment" "aks_subnet" {
  scope                = azurerm_subnet.aks.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_kubernetes_cluster.aks.identity[0].principal_id
}

# ---------- Az app identitása (Workload Identity az SQL-hez) ----------
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-app-${local.name}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
}

# Federáció: csak a "simplewebapp" névtér "simplewebapp-sa" service accountja kaphatja meg
resource "azurerm_federated_identity_credential" "app" {
  name                = "fic-simplewebapp"
  resource_group_name = azurerm_resource_group.rg.name
  parent_id           = azurerm_user_assigned_identity.app.id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  subject             = "system:serviceaccount:simplewebapp:simplewebapp-sa"
}

# ---------- Kimenetek a következő lépésekhez ----------
output "aks_name" {
  value = azurerm_kubernetes_cluster.aks.name
}

output "app_identity_name" {
  value = azurerm_user_assigned_identity.app.name
}

output "app_identity_client_id" {
  value = azurerm_user_assigned_identity.app.client_id
}
