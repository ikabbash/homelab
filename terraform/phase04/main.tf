terraform {
  required_version = ">= 1.0"

  backend "kubernetes" {
    secret_suffix = "phase04"
    namespace     = "terraform-state"
    config_path   = "~/.kube/config"
  }

  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 3.0"
    }
  }
}

data "terraform_remote_state" "phase01" {
  backend = "kubernetes"
  config = {
    secret_suffix = "phase01"
    namespace     = "terraform-state"
    config_path   = "~/.kube/config"
  }
}

data "terraform_remote_state" "phase02" {
  backend = "kubernetes"
  config = {
    secret_suffix = "phase02"
    namespace     = "terraform-state"
    config_path   = "~/.kube/config"
  }
}

locals {
  phase02 = data.terraform_remote_state.phase02.outputs
  phase01 = data.terraform_remote_state.phase01.outputs
}

resource "kubernetes_namespace_v1" "authentik_namespace" {
  metadata {
    name = var.authentik_namespace
  }
}

module "postgresql" {
  source              = "./modules/postgresql"
  authentik_namespace = var.authentik_namespace
  storage_class_name  = local.phase01.host_storage_class_name
  # renovate: datasource=docker depName=postgres
  postgres_image_tag  = "18.7-alpine3.23"

  depends_on = [kubernetes_namespace_v1.authentik_namespace]
}

module "authentik" {
  source                 = "./modules/authentik"
  chart_namespace        = var.authentik_namespace
  # renovate: datasource=helm depName=authentik registryUrl=https://charts.goauthentik.io
  chart_version          = "2026.11.0"
  postgres_secret_name   = module.postgresql.postgres_secret_name
  postgres_host          = module.postgresql.postgres_host
  storage_class_name     = local.phase01.host_storage_class_name
  homelab_domain         = local.phase02.homelab_domain
  gateway_name           = local.phase02.gateway_name
  gateway_namespace      = local.phase02.gateway_namespace
  gateway_listener_https = local.phase02.gateway_listener_https
  vso_auth_name          = var.vso_auth_name
  smtp_host              = var.smtp_host
  enable_monitoring      = var.enable_monitoring

  depends_on = [module.postgresql]
}