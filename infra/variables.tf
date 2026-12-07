variable "cluster_name" {
  description = "Dedicated cluster for this repository."
  type        = string
  default     = "projet-ml-platform"
}

variable "node_image" {
  description = "Pinned Kubernetes node image."
  type        = string
  default     = "kindest/node:v1.34.0@sha256:7416a61b42b1662ca6ca89f02028ac133a309a2a30ba309614e8ec94d976dc5a"
}
variable "argocd_chart_version" {
  description = "Pinned Argo CD Helm chart version."
  type        = string
  default     = "10.18.0"
}

