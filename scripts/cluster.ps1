# Administra el cluster local de Kind con Terraform.
# Uso, desde la raiz del repo:
#   powershell -ExecutionPolicy Bypass -File scripts\cluster.ps1 up      # crea y verifica
#   powershell -ExecutionPolicy Bypass -File scripts\cluster.ps1 status  # solo verifica
#   powershell -ExecutionPolicy Bypass -File scripts\cluster.ps1 down    # borra todo

param(
    [ValidateSet("up", "down", "status")]
    [string]$Action = "status"
)

$ErrorActionPreference = "Stop"

# Mismos valores que en terraform/variables.tf
$cluster    = "devops-pf"
$network    = "devops-pf-net"
$kubeconfig = Join-Path $HOME ".kube\devops-pf"
$tfDir      = Join-Path $PSScriptRoot "..\terraform"

# Kind elige la red leyendo esta variable de entorno: el provider de Terraform
# no tiene una opcion para eso. Sin ella, los nodos quedan en la red "kind".
$env:KIND_EXPERIMENTAL_DOCKER_NETWORK = $network

# Corta el script si el ultimo comando fallo.
function Assert-LastCommand([string]$Message) {
    if ($LASTEXITCODE -ne 0) {
        Write-Host "ERROR: $Message" -ForegroundColor Red
        exit 1
    }
}

function Show-Status {
    Write-Host "`n== Nodos en la red $network"
    $nodes = docker network inspect $network --format "{{range .Containers}}{{.Name}} {{end}}"
    Assert-LastCommand "no existe la red $network. Crea el cluster con: cluster.ps1 up"
    Write-Host $nodes
    if ("$nodes" -notlike "*$cluster-control-plane*") {
        Write-Host "ERROR: el cluster no esta en la red $network. Corre 'down' y despues 'up'." -ForegroundColor Red
        exit 1
    }

    Write-Host "`n== Estado de los nodos"
    kubectl --kubeconfig $kubeconfig get nodes
    Assert-LastCommand "kubectl no pudo conectarse al cluster"
}

docker version --format "Docker {{.Server.Version}}"
Assert-LastCommand "Docker no responde. Abri Docker Desktop y proba de nuevo."

switch ($Action) {
    "up" {
        terraform "-chdir=$tfDir" init
        Assert-LastCommand "fallo terraform init"
        terraform "-chdir=$tfDir" apply -var "network_name=$network"
        Assert-LastCommand "terraform apply fallo o fue cancelado"
        kubectl --kubeconfig $kubeconfig wait --for=condition=Ready nodes --all --timeout=120s
        Assert-LastCommand "los nodos no llegaron a Ready en 2 minutos"
        Show-Status
    }
    "down" {
        terraform "-chdir=$tfDir" destroy -var "network_name=$network"
        Assert-LastCommand "terraform destroy fallo o fue cancelado"
    }
    "status" {
        Show-Status
    }
}
