# Az SQL tűzfala engedje be az Azure-ból (így az AKS-ből) jövő kapcsolatokat.
# Belépni ettől még csak Entra-identitással lehet, jelszó nincs.
resource "azurerm_mssql_firewall_rule" "allow_azure" {
  name             = "AllowAllWindowsAzureIps"
  server_id        = data.azurerm_mssql_server.sql.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}
