#!/usr/bin/env bash
# Administra el cluster local de Kind con Terraform.
# Uso, desde la raiz del repo:
#   bash scripts/cluster.sh up      # crea y verifica
#   bash scripts/cluster.sh addons  # instala Traefik, metrics-server y monitoreo
#   bash scripts/cluster.sh status  # solo verifica
#   bash scripts/cluster.sh down    # borra todo

set -euo pipefail

# Mismos valores que en terraform/variables.tf
cluster="devops-pf"
network="devops-pf-net"
kubeconfig="$HOME/.kube/devops-pf"

# Kind elige la red leyendo esta variable de entorno: el provider de Terraform
# no tiene una opcion para eso. Sin ella, los nodos quedan en la red "kind".
export KIND_EXPERIMENTAL_DOCKER_NETWORK="$network"

# El valor por defecto de docker_host es el de Windows.
case "$(uname -s)" in
  Linux | Darwin)
    export TF_VAR_docker_host="${TF_VAR_docker_host:-unix:///var/run/docker.sock}"
    ;;
esac

fail() {
  echo "ERROR: $1" >&2
  exit 1
}

show_status() {
  local nodes
  printf '\n== Nodos en la red %s\n' "$network"
  nodes="$(docker network inspect "$network" --format '{{range .Containers}}{{.Name}} {{end}}')" ||
    fail "no existe la red $network. Crea el cluster con: cluster.sh up"
  echo "$nodes"
  [[ "$nodes" == *"$cluster-control-plane"* ]] ||
    fail "el cluster no esta en la red $network. Corre 'down' y despues 'up'."

  printf '\n== Estado de los nodos\n'
  kubectl --kubeconfig "$kubeconfig" get nodes || fail "kubectl no pudo conectarse al cluster"
}

# install_chart NOMBRE NAMESPACE REPO VERSION VALORES
install_chart() {
  printf "\n== %s %s\n" "$1" "$4"
  helm upgrade --install "$1" "$1" --repo "$3" --version "$4" --namespace "$2" --create-namespace \
    --kubeconfig "$kubeconfig" --values "$5" --wait --timeout 10m --hide-notes ||
    fail "fallo la instalacion de $1"
}

action="${1:-status}"
case "$action" in
  up | addons | down | status) ;;
  *) fail "accion desconocida: $action. Opciones: up, addons, down, status" ;;
esac

docker version --format 'Docker {{.Server.Version}}' ||
  fail "Docker no responde. Abri Docker Desktop y proba de nuevo."

cd "$(dirname "${BASH_SOURCE[0]}")/../terraform"

case "$action" in
  up)
    terraform init || fail "fallo terraform init"
    terraform apply -var "network_name=$network" || fail "terraform apply fallo o fue cancelado"
    kubectl --kubeconfig "$kubeconfig" wait --for=condition=Ready nodes --all --timeout=120s ||
      fail "los nodos no llegaron a Ready en 2 minutos"
    show_status
    ;;
  addons)
    install_chart traefik traefik https://traefik.github.io/charts 43.4.0 ../k8s/addons/traefik-values.yaml
    install_chart metrics-server kube-system https://kubernetes-sigs.github.io/metrics-server/ 3.14.0 ../k8s/addons/metrics-server-values.yaml
    install_chart kube-prometheus-stack monitoring https://prometheus-community.github.io/helm-charts 96.11.0 ../monitoring/kube-prometheus-stack-values.yaml
    kubectl --kubeconfig "$kubeconfig" apply -k ../monitoring || fail "no se pudo aplicar monitoring/"
    ;;
  down)
    terraform destroy -var "network_name=$network" || fail "terraform destroy fallo o fue cancelado"
    ;;
  status)
    show_status
    ;;
esac
