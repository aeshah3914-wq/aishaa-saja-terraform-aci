output "public_ip" {
  description = "Public IP address assigned to the ACI group."
  value       = azurerm_container_group.web.ip_address
}

output "fqdn" {
  description = "Public DNS name assigned to the ACI group."
  value       = azurerm_container_group.web.fqdn
}

output "url" {
  description = "HTTP URL for the deployed application."
  value       = "http://${azurerm_container_group.web.fqdn}"
}

output "resource_group_name" {
  description = "Application resource group created by Terraform."
  value       = azurerm_resource_group.project.name
}
