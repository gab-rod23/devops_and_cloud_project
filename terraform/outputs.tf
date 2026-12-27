output "cluster_endpoint" {
  description = "URL del API server"
  value       = kind_cluster.this.endpoint
}

output "cluster_name" {
  description = "Name of the cluster"
  value       = kind_cluster.this.name
}

output "network_name" {
  description = "Name of the cluster network"
  value       = docker_network.cluster.name
}