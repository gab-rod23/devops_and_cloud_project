terraform {
  required_version = ">= 1.6.0"
  required_providers {
    kind   = { source = "tehcyx/kind", version = "~> 0.13" }
    docker = { source = "kreuzwerker/docker", version = "~> 3.9" }
  }
}

provider "docker" {
  host = var.docker_host
}

provider "kind" {}

resource "docker_network" "cluster" {
  name   = var.network_name
  driver = "bridge"
  ipam_config {
    subnet  = var.network_subnet
    gateway = var.network_gateway
  }
}

resource "kind_cluster" "this" {
  name            = var.cluster_name
  wait_for_ready  = true
  kubeconfig_path = pathexpand(var.kubeconfig_path)

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role   = "control-plane"
      labels = { "ingress-ready" = "true" }

      extra_port_mappings {
        container_port = 80
        host_port      = var.http_port
      }

      extra_port_mappings {
        container_port = 443
        host_port      = var.https_port
      }
    }

    node {
      role = "worker"
    }
  }

  depends_on = [docker_network.cluster]

}