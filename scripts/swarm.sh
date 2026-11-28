#!/usr/bin/env bash
# Administracion del cluster Docker Swarm para este microservicio.
set -euo pipefail

# ---- Configuracion del servicio ----
STACK="bodeganube-auth"
SERVICE="${STACK}_ms-auth"
# nombre_del_secret:VARIABLE_con_el_valor
SECRETS=("auth_db_password:DB_PASSWORD" "auth_jwt_secret:JWT_SECRET")
# ------------------------------------

STACK_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/docker-stack.yml"

usage() {
  cat <<EOF
Uso:
  ./scripts/swarm.sh init <ip-advertise>    Inicializa el manager (solo una vez)
  ./scripts/swarm.sh token worker|manager   Muestra el comando para unir un nodo
  ./scripts/swarm.sh secrets                Crea los Docker secrets que falten
  ./scripts/swarm.sh deploy <imagen:tag>    Despliega o actualiza el stack
  ./scripts/swarm.sh scale <n>              Ajusta las replicas del servicio
  ./scripts/swarm.sh rollback               Vuelve a la version anterior
  ./scripts/swarm.sh status                 Muestra nodos, servicios y tareas
EOF
  exit 1
}

require_manager() {
  local state
  state="$(docker info --format '{{.Swarm.LocalNodeState}} {{.Swarm.ControlAvailable}}')"
  if [[ "${state}" != "active true" ]]; then
    echo "Error: este nodo no es un manager activo de Swarm (estado: ${state})." >&2
    exit 1
  fi
}

cmd_init() {
  local advertise="${1:?Falta la IP, ej: ./scripts/swarm.sh init 10.0.1.10}"
  docker swarm init --advertise-addr "${advertise}"
  echo "Manager listo. Siguiente: ./scripts/swarm.sh token worker"
}

cmd_token() {
  local role="${1:?Indica worker o manager}"
  require_manager
  case "${role}" in
    worker|manager) docker swarm join-token "${role}" ;;
    *) echo "Rol invalido: ${role} (usa worker o manager)" >&2; exit 1 ;;
  esac
}

# Toma el valor de la variable de entorno; si no existe, lo pide sin mostrarlo
cmd_secrets() {
  require_manager
  local par nombre var valor
  for par in "${SECRETS[@]}"; do
    nombre="${par%%:*}"
    var="${par##*:}"
    if docker secret inspect "${nombre}" >/dev/null 2>&1; then
      echo "Secret ${nombre} ya existe, se mantiene"
      continue
    fi
    valor="${!var:-}"
        if [[ -z "${valor}" ]]; then
      # Sin terminal (pipeline por SSH) no hay a quien preguntar: fallar claro
      if [[ ! -t 0 ]]; then
        echo "Error: falta la variable ${var} para crear ${nombre}" >&2
        exit 1
      fi
      read -rsp "Valor para ${nombre} (${var}): " valor
      echo
    fi
    printf '%s' "${valor}" | docker secret create "${nombre}" - >/dev/null
    echo "Secret ${nombre} creado"
  done
}

cmd_deploy() {
  local image="${1:?Falta la imagen, ej: ghcr.io/bodeganube-java/ms-auth:1.0.0}"
  require_manager
  APP_IMAGE="${image}" docker stack deploy \
    --with-registry-auth \
    --prune \
    -c "${STACK_FILE}" "${STACK}"
  echo "Stack ${STACK} desplegado con ${image}"
}

cmd_scale() {
  local n="${1:?Indica el numero de replicas}"
  if ! [[ "${n}" =~ ^[0-9]+$ ]] || (( n < 1 )); then
    echo "El numero de replicas debe ser un entero >= 1" >&2
    exit 1
  fi
  require_manager
  docker service scale "${SERVICE}=${n}"
  docker service ps "${SERVICE}" --filter "desired-state=running"
}

cmd_rollback() {
  require_manager
  docker service rollback "${SERVICE}"
}

cmd_status() {
  require_manager
  echo "== Nodos";     docker node ls
  echo "== Servicios"; docker stack services "${STACK}"
  echo "== Tareas";    docker stack ps "${STACK}"
}

main() {
  local sub="${1:-}"
  shift || true
  case "${sub}" in
    init)     cmd_init "$@" ;;
    token)    cmd_token "$@" ;;
    secrets)  cmd_secrets ;;
    deploy)   cmd_deploy "$@" ;;
    scale)    cmd_scale "$@" ;;
    rollback) cmd_rollback ;;
    status)   cmd_status ;;
    *)        usage ;;
  esac
}

main "$@"