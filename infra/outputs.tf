output "kubeconfig_path" {
  description = "Local kubeconfig for this cluster; never commit it."
  value       = kind_cluster.platform.kubeconfig_path
}

output "cluster_name" {
  value = kind_cluster.platform.name
}
