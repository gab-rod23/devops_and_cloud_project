variable "cluster_name" {
  type    = string
  default = "devops-pf"
}

variable "docker_host" {
  type    = string
  default = "npipe:////./pipe/dockerDesktopLinuxEngine"
}

variable "network_name" {
  type    = string
  default = "devops-pf-net"
}

variable "network_subnet" {
  type    = string
  default = "172.30.0.0/16"
}

variable "network_gateway" {
  type    = string
  default = "172.30.0.1"
}

variable "http_port" {
  type    = number
  default = 80
}

variable "https_port" {
  type    = number
  default = 443
}

variable "kubeconfig_path" {
  type    = string
  default = "~/.kube/devops-pf"
}