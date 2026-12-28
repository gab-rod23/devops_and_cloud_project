# DevOps & Cloud: pipeline CI/CD de punta a punta

Proyecto final del curso DevOps & Cloud de Coderhouse. Una API en Java que se prueba, se analiza, se empaqueta y se despliega sola en Kubernetes cada vez que el código llega a `main`.

| Área | Herramientas |
|---|---|
| Aplicación | Java 21, Spring Boot 4, Maven |
| Contenedor | Docker multi-stage, usuario sin privilegios |
| Infraestructura | Terraform, Kind (Kubernetes local) |
| CI/CD | GitHub Actions, Checkstyle, Trivy, GHCR |
| Kubernetes | Deployment, Service, Ingress (Traefik), HPA |
| Observabilidad | Prometheus, Grafana |

## Arquitectura

```mermaid
flowchart LR
    dev([Desarrollador]) -->|push / merge| gh

    subgraph gh [GitHub Actions]
        direction LR
        t[1. Lint y tests] --> s[2. Seguridad] --> b[3. Build y push]
    end

    b -->|imagen con el SHA| ghcr[(GHCR)]
    b --> r

    subgraph pc [PC local]
        r[4. Deploy<br/>runner propio] -->|kubectl apply| k
        subgraph k [Cluster de Kind creado con Terraform]
            direction LR
            tr[Traefik] --> svc[Service] --> p[Pods de la app<br/>2 a 5 copias]
            hpa[HPA] -.escala.-> p
            prom[Prometheus] -.lee métricas.-> p
            graf[Grafana] --> prom
        end
    end

    ghcr -->|descarga la imagen| p
    user([Usuario]) -->|localhost/api| tr
```

Las etapas 1 a 3 corren en servidores de GitHub. La 4 corre en un runner propio, porque el cluster es local y GitHub no puede llegar a él desde internet.

## Estructura del repositorio

```
.github/workflows/   Pipeline CI/CD
app/                 Código, tests y Dockerfile
terraform/           Red de Docker y cluster de Kind
k8s/                 Deployment, Service, Ingress y HPA
k8s/addons/          Configuración de Traefik y metrics-server
monitoring/          Prometheus, Grafana y el dashboard
scripts/             Crear, preparar, revisar y borrar el cluster
docs/screenshots/    Evidencias
```

## Guía paso a paso

### Requisitos

Docker Desktop (en marcha), Terraform 1.6 o superior, Kind, kubectl y Helm. Los puertos 80 y 443 tienen que estar libres.

Los comandos van desde la raíz del repo. Se muestran para PowerShell; en Bash, reemplazar `powershell -ExecutionPolicy Bypass -File scripts\cluster.ps1` por `bash scripts/cluster.sh`.

### 1. Crear el cluster

```powershell
powershell -ExecutionPolicy Bypass -File scripts\cluster.ps1 up
```

Corre `terraform init` y `terraform apply`, y comprueba que los dos nodos estén listos.

> Conviene usar el script y no `terraform apply` directo. Kind elige la red de Docker con una variable de entorno, `KIND_EXPERIMENTAL_DOCKER_NETWORK`, que el script define. Sin ella, los nodos quedan en otra red.

### 2. Instalar los componentes del cluster

```powershell
powershell -ExecutionPolicy Bypass -File scripts\cluster.ps1 addons
```

Instala Traefik (ingress controller), metrics-server (datos para el HPA), Prometheus y Grafana con el dashboard del proyecto.

### 3. Desplegar la aplicación

**A mano**, con una imagen construida en la PC:

```powershell
docker build -t devops-excercise:local ./app
kind load docker-image devops-excercise:local --name devops-pf
kubectl --kubeconfig "$HOME\.kube\devops-pf" apply -f k8s/
```

**Con el pipeline**, haciendo merge a `main` con el [runner](#runner-propio) prendido.

### 4. Probar

```powershell
curl.exe http://localhost/api/v1/hello
kubectl --kubeconfig "$HOME\.kube\devops-pf" get all,hpa,ingress
```

La API responde `{"message":"Hello World"}`.

### 5. Ver Grafana

```powershell
kubectl --kubeconfig "$HOME\.kube\devops-pf" -n monitoring port-forward svc/kube-prometheus-stack-grafana 3000:80
```

Entrar a <http://localhost:3000/d/devops-excercise> con el usuario `admin`. La clave se genera al azar en la instalación y está en el Secret `kube-prometheus-stack-grafana`:

```powershell
$c = kubectl --kubeconfig "$HOME\.kube\devops-pf" -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath="{.data.admin-password}"
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($c))
```

### 6. Borrar todo

```powershell
powershell -ExecutionPolicy Bypass -File scripts\cluster.ps1 down
```

## Pipeline

Definido en [`ci-cd.yml`](.github/workflows/ci-cd.yml). Cada etapa corre solo si pasó la anterior.

| Etapa | Qué hace | Cuándo |
|---|---|---|
| 1. Lint & Test | Checkstyle y tests unitarios | Siempre |
| 2. Security | Trivy busca secretos y malas configuraciones en el Dockerfile, `k8s/` y `terraform/` | Siempre |
| 3. Build & Push | Construye la imagen, Trivy busca vulnerabilidades y, si está limpia, la publica en GHCR | Siempre; en un pull request no publica |
| 4. Deploy | Aplica `k8s/` con la imagen de ese commit, espera la actualización y prueba la API | Solo en `main` |

Las etapas 2 y 3 cortan el pipeline ante un problema de severidad alta o crítica. Para las vulnerabilidades de la imagen, solo cuentan las que ya tienen arreglo.

La imagen se etiqueta con el SHA del commit, así siempre se sabe qué código está corriendo.

### Runner propio

1. En **Settings → Actions → General**, exigir aprobación de los workflows de forks para todos los colaboradores externos. En un repo público, sin eso, un pull request ajeno podría ejecutar código en la PC del runner.
2. En **Settings → Actions → Runners → New self-hosted runner**, seguir los pasos para Windows x64. No instalarlo como servicio: usaría otro usuario, sin acceso al kubeconfig.
3. Prenderlo con `.\run.cmd`, sin permisos de administrador, y solo cuando se va a desplegar.

La imagen de GHCR tiene que ser pública para que el cluster pueda descargarla.

## Decisiones técnicas

**Contenedor.** La primera etapa del Dockerfile compila con el JDK; la imagen final lleva solo el JRE y el `.jar`. Corre con el usuario 10001 e instala los parches de seguridad de Alpine.

**Kubernetes.**
- Actualización de a un pod (`maxSurge: 1`, `maxUnavailable: 0`), sin bajar de la cantidad de copias pedida.
- Tres controles de salud: arranque, vida y disponibilidad.
- Contenedor sin root, sin permisos especiales de Linux y con el disco de solo lectura.
- El Ingress publica solo `/api`; las métricas de `/actuator` quedan dentro del cluster.

**Seguridad.** El primer escaneo de la imagen encontró 1 vulnerabilidad crítica en Tomcat y 19 altas en Alpine. Se resolvieron actualizando Spring Boot a 4.2.1 y agregando `apk upgrade` al Dockerfile. Las actions del pipeline están fijadas por commit, porque una versión se puede mover y un commit no.

**Traefik en lugar de ingress-nginx.** El proyecto ingress-nginx [fue retirado en marzo de 2026](https://www.kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/) y ya no recibe parches.

## Observabilidad

Prometheus lee cada 15 segundos las métricas que la app publica en `/actuator/prometheus`. El [dashboard](monitoring/dashboards/devops-excercise.json) muestra:

- CPU y memoria por pod, contra lo reservado y el límite.
- Tráfico por código de respuesta, errores y latencia.
- Copias activas y límites del HPA.
- Porcentaje de los recursos reservados que se usa de verdad.

## FinOps

En Kubernetes se paga por lo que se **reserva**, se use o no. Por eso las decisiones apuntan a reservar poco y crecer solo con demanda.

| Por pod | Reserva | Límite |
|---|---|---|
| CPU | 200m | 1 núcleo |
| Memoria | 256 MiB | 512 MiB |

**Lo medido en Grafana y Prometheus:**

| Situación | Copias | CPU usada de la reservada | Memoria usada de la reservada |
|---|---|---|---|
| Tráfico bajo | 2 | 1,5 % | 60 % |
| Prueba de carga (unos 700 pedidos por segundo) | 5 | 45 % | 60 % |

- **Escalado automático.** Con 2 copias se reservan 0,4 núcleos y 512 MiB. Con el máximo de 5, 1 núcleo y 1,25 GiB. Tener siempre 5 copias reservaría 2,5 veces los recursos de 2, por una capacidad que con tráfico bajo no se usa.
- **Techo de gasto.** `maxReplicas: 5` impide que un pico, o un ataque, haga crecer el consumo sin control.
- **Reservas según mediciones.** La memoria usada es estable, cerca de 155 MiB por pod, y la reserva deja margen sin duplicarla.
- **Oportunidad de mejora.** Con tráfico bajo, la CPU reservada queda casi sin uso. Si ese fuera el uso habitual, se podría bajar la reserva a 100m, sabiendo que el HPA escalaría antes porque mide sobre ese valor.
- **Monitoreo liviano.** Dos días de datos, sin alertas ni componentes que no se usan.
- **Entorno local.** Kind no tiene costo de nube. En producción, el equivalente sería un servicio administrado con varios nodos, y ahí también convendría escalar los nodos.

## Evidencias

| | |
|---|---|
| **1. Tests unitarios** | ![Tests unitarios](docs/screenshots/01-test.PNG) |
| **2. Escaneo de seguridad** | ![Escaneo de seguridad](docs/screenshots/02-seguridad.PNG) |
| **3. Pipeline completo** | ![Pipeline completo](docs/screenshots/03-pipeline.PNG) |
| **4. Imagen en GHCR** | ![Imagen en GHCR](docs/screenshots/04-registry.PNG) |
| **5. Recursos en Kubernetes** | ![Recursos en Kubernetes](docs/screenshots/05-kubectl.PNG) |
| **6. Aplicación funcionando** | ![Aplicación funcionando](docs/screenshots/06-app.PNG) |
| **7. Dashboard de Grafana** | ![Dashboard de Grafana](docs/screenshots/07-grafana.PNG) |

## Limitaciones conocidas

- El cluster tiene un solo nodo para las aplicaciones: si se cae, no hay otro donde recrear los pods.
- El tráfico entra por HTTP, sin certificado, porque es un entorno local.
- metrics-server no verifica los certificados de los nodos (`--kubelet-insecure-tls`), que en Kind son autofirmados. No usar esa opción en producción.
- El state de Terraform es local. En un equipo tendría que ir a un backend remoto.
