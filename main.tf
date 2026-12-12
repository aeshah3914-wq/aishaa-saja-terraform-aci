locals {
  common_tags = {
    Project     = "Project2"
    Environment = "production"
    StudentName = "Aishaa Hassan"
  }
}

resource "azurerm_resource_group" "project" {
  name     = var.resource_group_name
  location = var.location
  tags     = local.common_tags
}

resource "azurerm_container_group" "web" {
  name                = var.container_group_name
  location            = azurerm_resource_group.project.location
  resource_group_name = azurerm_resource_group.project.name
  os_type             = "Linux"
  ip_address_type     = "Public"
  dns_name_label      = var.dns_name_label
  restart_policy      = "Always"
  tags                = local.common_tags

  container {
    name   = "cloudscale-web"
    image  = "${var.dockerhub_username}/${var.dockerhub_repository}:${var.image_tag}"
    cpu    = 0.5
    memory = 1.0

    # ACI starts the same script configured as the image ENTRYPOINT. The
    # script validates the web root and runs Nginx in the foreground.
    commands = ["/usr/local/bin/project-startup"]

    ports {
      port     = 80
      protocol = "TCP"
    }
  }

  image_registry_credential {
    server   = "index.docker.io"
    username = var.dockerhub_username
    password = var.dockerhub_token
  }
}
