#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
# Plataforma UACH — respaldo de la base de datos y de storage/
#
# Uso (en el servidor Debian, como root o con un usuario del grupo docker):
#   RESPALDOS_DIR=/mnt/respaldos/uach scripts/respaldo.sh
#
# Cada ejecución crea una carpeta AAAA-MM-DD_HHMMSS dentro de RESPALDOS_DIR con:
#   base.sql.gz   volcado completo de MySQL (mysqldump, sin bloquear la plataforma)
#   storage/      copia de los archivos subidos. Los archivos que no cambiaron desde
#                 el respaldo anterior son enlaces duros: no ocupan espacio extra.
#   INFO.txt      fecha, commit, tamaños y huella sha256 del volcado
# y apunta el enlace «ultimo» a la carpeta nueva.
#
# Conserva los últimos CONSERVAR_DIAS respaldos y, además, el primero de cada mes
# durante CONSERVAR_MESES meses. Así, lo que borra «Liberar espacio» en Periodos
# sigue en los respaldos mensuales hasta un año después.
#
# Variables (todas opcionales salvo RESPALDOS_DIR):
#   RESPALDOS_DIR      carpeta de destino; debe estar en OTRO disco (obligatoria)
#   CONSERVAR_DIAS     respaldos diarios que se conservan (por omisión 14)
#   CONSERVAR_MESES    respaldos mensuales que se conservan (por omisión 12)
#   MYSQL_CONTAINER    contenedor de MySQL (por omisión uach_mysql)
#   STORAGE_DIR        carpeta de archivos (por omisión <proyecto>/storage)
#   PERMITIR_MISMO_DISCO=1  respaldar en el mismo disco (solo para pruebas)
#
# Pensado para el servidor de 4 GB: mysqldump --quick transmite fila por fila sin
# cargar tablas en memoria, y todo corre con la prioridad de CPU y disco más baja.
# ─────────────────────────────────────────────────────────────
set -euo pipefail
umask 077

PROYECTO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RESPALDOS_DIR="${RESPALDOS_DIR:-}"
CONSERVAR_DIAS="${CONSERVAR_DIAS:-14}"
CONSERVAR_MESES="${CONSERVAR_MESES:-12}"
MYSQL_CONTAINER="${MYSQL_CONTAINER:-uach_mysql}"
STORAGE_DIR="${STORAGE_DIR:-$PROYECTO_DIR/storage}"

registrar() { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }
fallar() { registrar "ERROR: $*" >&2; exit 1; }

# ── Comprobaciones ───────────────────────────────────────────
[[ -n "$RESPALDOS_DIR" ]] || fallar "Define RESPALDOS_DIR (carpeta de destino en otro disco)."
[[ "$CONSERVAR_DIAS" =~ ^[1-9][0-9]*$ ]] || fallar "CONSERVAR_DIAS debe ser un número mayor que 0."
[[ "$CONSERVAR_MESES" =~ ^[0-9]+$ ]] || fallar "CONSERVAR_MESES debe ser un número."
[[ -d "$STORAGE_DIR" ]] || fallar "No existe la carpeta de archivos: $STORAGE_DIR"
for comando in docker rsync gzip sha256sum; do
  command -v "$comando" >/dev/null || fallar "Falta el comando «$comando» (apt install $comando)."
done
docker inspect -f '{{.State.Running}}' "$MYSQL_CONTAINER" 2>/dev/null | grep -qx true \
  || fallar "El contenedor $MYSQL_CONTAINER no está en marcha."

mkdir -p "$RESPALDOS_DIR"
RESPALDOS_DIR="$(cd "$RESPALDOS_DIR" && pwd)"

# Un respaldo en el mismo disco no sirve si ese disco falla.
if [[ "${PERMITIR_MISMO_DISCO:-0}" != 1 ]] \
  && [[ "$(stat -c %d "$RESPALDOS_DIR")" == "$(stat -c %d "$STORAGE_DIR")" ]]; then
  fallar "RESPALDOS_DIR está en el mismo disco que storage/. Usa otro disco (o PERMITIR_MISMO_DISCO=1 para pruebas)."
fi

# Prioridad baja para no frenar la plataforma mientras se respalda.
bajo() {
  if command -v ionice >/dev/null; then nice -n 19 ionice -c3 "$@"; else nice -n 19 "$@"; fi
}

# Evita dos respaldos a la vez (por ejemplo, cron y uno manual).
exec 9>"$RESPALDOS_DIR/.respaldo.lock"
if command -v flock >/dev/null; then
  flock -n 9 || fallar "Ya hay un respaldo en curso."
fi

FECHA="$(date '+%Y-%m-%d_%H%M%S')"
DESTINO="$RESPALDOS_DIR/$FECHA"
TEMPORAL="$RESPALDOS_DIR/.en-curso-$FECHA"
trap 'rm -rf "$TEMPORAL"' EXIT
mkdir -p "$TEMPORAL"

registrar "Respaldo $FECHA en $RESPALDOS_DIR"

# ── 1. Base de datos ─────────────────────────────────────────
# La contraseña se lee dentro del contenedor: no aparece en la lista de procesos
# del servidor. --single-transaction da una foto coherente sin bloquear tablas.
# Sin --databases: el volcado no fija el nombre de la base, así restaurar.sh
# puede cargarlo en una base de prueba aparte.
registrar "Volcando la base de datos..."
bajo docker exec "$MYSQL_CONTAINER" sh -c '
  exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" \
    --single-transaction --quick --no-tablespaces \
    --routines --triggers --events --hex-blob \
    --default-character-set=utf8mb4 \
    "$MYSQL_DATABASE"
' 2> >(grep -v 'Using a password on the command line' >&2) \
  | bajo gzip -6 > "$TEMPORAL/base.sql.gz"

# Un volcado interrumpido no termina con esta línea.
gzip -t "$TEMPORAL/base.sql.gz" || fallar "El volcado comprimido está dañado."
gzip -dc "$TEMPORAL/base.sql.gz" | tail -n 1 | grep -q '^-- Dump completed' \
  || fallar "El volcado quedó incompleto."

# ── 2. Archivos ──────────────────────────────────────────────
# Contra el respaldo anterior: lo que no cambió se enlaza en vez de copiarse.
registrar "Copiando storage/..."
ANTERIOR=()
if [[ -d "$RESPALDOS_DIR/ultimo/storage" ]]; then
  ANTERIOR=(--link-dest="$RESPALDOS_DIR/ultimo/storage")
fi
bajo rsync -a --delete "${ANTERIOR[@]}" "$STORAGE_DIR/" "$TEMPORAL/storage/"

# ── 3. Datos del respaldo ────────────────────────────────────
COMMIT="$(git -C "$PROYECTO_DIR" rev-parse --short HEAD 2>/dev/null || echo desconocido)"
{
  echo "Respaldo de la Plataforma UACH"
  echo "Fecha:        $(date '+%F %T %z')"
  echo "Servidor:     $(hostname)"
  echo "Commit:       $COMMIT"
  echo "Base (gz):    $(du -h "$TEMPORAL/base.sql.gz" | cut -f1)"
  echo "Archivos:     $(find "$TEMPORAL/storage" -type f | wc -l)"
  echo "storage/:     $(du -sh "$TEMPORAL/storage" | cut -f1) (sin descontar enlaces)"
  echo "sha256 base:  $(sha256sum "$TEMPORAL/base.sql.gz" | cut -d' ' -f1)"
} > "$TEMPORAL/INFO.txt"

mv "$TEMPORAL" "$DESTINO"
trap - EXIT
ln -sfn "$FECHA" "$RESPALDOS_DIR/ultimo"
registrar "Respaldo listo: $DESTINO"

# ── 4. Rotación ──────────────────────────────────────────────
# restaurar.sh la omite (SIN_ROTACION=1) para no borrar el respaldo que va a usar.
if [[ "${SIN_ROTACION:-0}" == 1 ]]; then
  date '+%F %T' > "$RESPALDOS_DIR/ULTIMO_OK"
  registrar "Hecho (sin rotación)."
  exit 0
fi
# Se conservan los últimos CONSERVAR_DIAS y el primero de cada uno de los últimos
# CONSERVAR_MESES meses. Borrar una carpeta no afecta a las demás: los enlaces duros
# mantienen cada archivo mientras algún respaldo lo use.
mapfile -t RESPALDOS < <(
  find "$RESPALDOS_DIR" -mindepth 1 -maxdepth 1 -type d \
    -regextype posix-extended -regex '.*/[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}' \
    -printf '%f\n' | sort
)
declare -A CONSERVAR=()
total=${#RESPALDOS[@]}
for ((i = total - CONSERVAR_DIAS; i < total; i++)); do
  ((i >= 0)) && CONSERVAR["${RESPALDOS[i]}"]=1
done
mapfile -t PRIMEROS_DEL_MES < <(printf '%s\n' "${RESPALDOS[@]}" | awk '!visto[substr($0,1,7)]++')
for ((i = ${#PRIMEROS_DEL_MES[@]} - CONSERVAR_MESES; i < ${#PRIMEROS_DEL_MES[@]}; i++)); do
  ((i >= 0)) && CONSERVAR["${PRIMEROS_DEL_MES[i]}"]=1
done
for respaldo in "${RESPALDOS[@]}"; do
  if [[ -z "${CONSERVAR[$respaldo]:-}" ]]; then
    registrar "Borrando respaldo antiguo $respaldo"
    bajo rm -rf "${RESPALDOS_DIR:?}/$respaldo"
  fi
done

# Para revisar de un vistazo que los respaldos siguen corriendo.
date '+%F %T' > "$RESPALDOS_DIR/ULTIMO_OK"
registrar "Hecho. Respaldos guardados: ${#CONSERVAR[@]}. Espacio libre en destino: $(df -h --output=avail "$RESPALDOS_DIR" | tail -n 1 | tr -d ' ')"
