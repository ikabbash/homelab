terraform {
  required_version = ">= 1.0"

  backend "kubernetes" {
    secret_suffix = "phase05"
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
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.0"
    }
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

data "terraform_remote_state" "phase04" {
  backend = "kubernetes"
  config = {
    secret_suffix = "phase04"
    namespace     = "terraform-state"
    config_path   = "~/.kube/config"
  }
}

locals {
  phase02     = data.terraform_remote_state.phase02.outputs
  phase04     = data.terraform_remote_state.phase04.outputs
  argocd_host = "${var.argocd_subdomain}.${local.phase02.homelab_domain}"
}

# Setup Authentik
module "authentik_setup" {
  source              = "./modules/authentik-configs"
  homelab_domain      = local.phase02.homelab_domain
  authentik_host      = local.phase04.authentik_host
  authentik_api_token = var.authentik_api_token
  argocd_host         = local.argocd_host
}

# Deploy Argo CD
module "argocd" {
  source                 = "./modules/argocd"
  chart_namespace        = "argocd"
  # renovate: datasource=helm depName=argo-cd registryUrl=https://argoproj.github.io/argo-helm
  chart_version          = "10.20.12"
  argocd_host            = local.argocd_host
  gateway_name           = local.phase02.gateway_name
  gateway_namespace      = local.phase02.gateway_namespace
  gateway_listener_https = local.phase02.gateway_listener_https
  argocd_client_id       = module.authentik_setup.argocd_client_id
  argocd_client_secret   = module.authentik_setup.argocd_client_secret
  argocd_issuer_url      = module.authentik_setup.argocd_issuer_url
  enable_monitoring      = var.enable_monitoring

  depends_on = [module.authentik_setup]
}
