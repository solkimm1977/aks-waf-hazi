# ---------- Kapcsoló: a WAF be- és kikapcsolása ----------
# terraform apply -var="enable_waf=true"   -> létrehozza
# terraform apply                          -> lebontja (az alapérték false)
variable "enable_waf" {
  type    = bool
  default = false
}

# ---------- Publikus IP: mindig megmarad, így a cím nem változik ----------
resource "azurerm_public_ip" "appgw" {
  name                = "pip-agw-${local.name}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "hazi5-${local.suffix}" # olvasható cím: hazi5-vmbtc.swedencentral.cloudapp.azure.com
}

# ---------- WAF szabályok ----------
resource "azurerm_web_application_firewall_policy" "waf" {
  name                = "wafp-${local.name}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location

  policy_settings {
    enabled            = true
    mode               = "Prevention" # blokkol, nem csak naplóz
    request_body_check = true
  }

  # Kész szabálygyűjtemény ismert támadásokra (SQL injection, XSS, ...)
  managed_rules {
    managed_rule_set {
      type    = "OWASP"
      version = "3.2"
    }
  }

  # Saját szabály: ismert támadóeszközök tiltása a User-Agent alapján
  custom_rules {
    name      = "BlockScannerUserAgents"
    priority  = 1
    rule_type = "MatchRule"
    action    = "Block"
    match_conditions {
      match_variables {
        variable_name = "RequestHeaders"
        selector      = "User-Agent"
      }
      operator     = "Contains"
      match_values = ["sqlmap", "nikto"]
      transforms   = ["Lowercase"]
    }
  }
}

# ---------- Maga az App Gateway (csak ha enable_waf = true) ----------
resource "azurerm_application_gateway" "agw" {
  count               = var.enable_waf ? 1 : 0
  name                = "agw-${local.name}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  firewall_policy_id  = azurerm_web_application_firewall_policy.waf.id

  sku {
    name = "WAF_v2"
    tier = "WAF_v2"
  }

  autoscale_configuration {
    min_capacity = 0
    max_capacity = 2
  }

  gateway_ip_configuration {
    name      = "gwip"
    subnet_id = azurerm_subnet.appgw.id
  }

  frontend_ip_configuration {
    name                 = "public"
    public_ip_address_id = azurerm_public_ip.appgw.id
  }

  frontend_port {
    name = "http"
    port = 80
  }

  http_listener {
    name                           = "http-listener"
    frontend_ip_configuration_name = "public"
    frontend_port_name             = "http"
    protocol                       = "Http"
  }

  # Hova menjen a forgalom: az AKS belső load balancere
  backend_address_pool {
    name         = "aks-app"
    ip_addresses = ["10.10.1.100"]
  }

  # Él-e a backend? 30 mp-enként lekéri a főoldalt
  probe {
    name                = "app-probe"
    protocol            = "Http"
    host                = "10.10.1.100"
    path                = "/"
    interval            = 30
    timeout             = 30
    unhealthy_threshold = 3
    match {
      status_code = ["200-399"]
    }
  }

  backend_http_settings {
    name                  = "app-http"
    port                  = 80
    protocol              = "Http"
    cookie_based_affinity = "Disabled"
    request_timeout       = 60
    probe_name            = "app-probe"
  }

  request_routing_rule {
    name                       = "route-to-aks"
    priority                   = 100
    rule_type                  = "Basic"
    http_listener_name         = "http-listener"
    backend_address_pool_name  = "aks-app"
    backend_http_settings_name = "app-http"
  }
}

# ---------- WAF- és hozzáférési naplók a Log Analyticsbe ----------
resource "azurerm_monitor_diagnostic_setting" "agw" {
  count                      = var.enable_waf ? 1 : 0
  name                       = "agw-to-law"
  target_resource_id         = azurerm_application_gateway.agw[0].id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.law.id

  enabled_log {
    category = "ApplicationGatewayAccessLog"
  }
  enabled_log {
    category = "ApplicationGatewayFirewallLog"
  }
}

output "waf_public_ip" {
  value = azurerm_public_ip.appgw.ip_address
}

output "waf_url" {
  value = "http://${azurerm_public_ip.appgw.fqdn}"
}
