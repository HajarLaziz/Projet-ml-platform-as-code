provider "helm" {
  kubernetes {
    host                   = kind_cluster.platform.endpoint
    client_certificate     = kind_cluster.platform.client_certificate
    client_key             = kind_cluster.platform.client_key
    cluster_ca_certificate = kind_cluster.platform.cluster_ca_certificate
  }
}

resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_chart_version
  namespace        = "argocd"
  create_namespace = true
  wait             = true
  atomic           = true
  timeout          = 900

  values = [file("${path.module}/argocd-values.yaml")]
}
