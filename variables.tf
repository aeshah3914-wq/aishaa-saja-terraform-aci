variable "location" {
  description = "Azure region allowed by this subscription's policy and verified for ACI, Storage, and Managed Identity."
  type        = string
  default     = "italynorth"
  nullable    = false
}

variable "resource_group_name" {
  description = "Name of the application resource group."
  type        = string
  default     = "aishaa-proj2-aci-rg"
}

variable "container_group_name" {
  description = "Name of the Azure Container Instance group."
  type        = string
  default     = "aishaa-saja-proj2-aci"
}

variable "dns_name_label" {
  description = "Globally unique DNS label for the public ACI endpoint."
  type        = string
  default     = "aishaa-saja-39144292-p2"
}

variable "dockerhub_username" {
  description = "Docker Hub account that owns the public image repository."
  type        = string
  nullable    = false
}

variable "dockerhub_token" {
  description = "Docker Hub access token used by ACI to pull the image."
  type        = string
  sensitive   = true
  nullable    = false
}

variable "dockerhub_repository" {
  description = "Docker Hub repository containing the application image."
  type        = string
  default     = "cloudscale-project2"
}

variable "image_tag" {
  description = "Image tag to deploy; CI sets this to the source commit SHA."
  type        = string
  default     = "local"
}
