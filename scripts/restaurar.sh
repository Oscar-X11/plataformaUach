#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
# Plataforma UACH — probar o restaurar un respaldo de scripts/respaldo.sh
#
# Probar (no toca la plataforma; hacerlo al menos una vez al mes):
#   RESPALDOS_DIR=/mnt/respaldos/uach scripts/restaurar.sh --probar [respaldo]
#   Carga el volcado en una base aparte (<base>_prueba_restauracion), cuenta tablas
#   y registros, la compara con la base actual, revisa los archivos y la borra.
#
# Restaurar de verdad (reemplaza la base y storage/ por los del respaldo):
#   RESPALDOS_DIR=/mnt/respaldos/uach scripts/restaurar.sh [respaldo]
#   Antes hace un respaldo nuevo del estado actual, detiene backend y frontend,
#   restaura y los vuelve a arrancar. Pide escribir RESTAURAR para confirmar.
#
# [respaldo] es el nombre de la carpeta (AAAA-MM-DD_HHMMSS) o su ruta. Si se omite,
# se usa el más reciente («ultimo»). Opciones: --solo-base, --solo-archivos.
# ─────────────────────────────────────────────────────────────
set -Eeuo pipefail
umask 077

PROYECTO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RESPALDOS_DIR="${RESPALDOS_DIR:-}"
MYSQL_CONTAINER="${MYSQL_CONTAINER:-uach_mysql}"
STORAGE_DIR="${STORAGE_DIR:-$PROYECTO_DIR/storage}"

registrar() { printf '[%s] %s\n' "$(date '+%F %T')" "$*"; }
fallar() { registrar "ERROR: $*" >&2; exit 1; }

MODO=restaurar
BASE=1
ARCHIVOS=1
RESPALDO=""
for argumento in "$@"; do
  case "$argumento" in
    --probar) MODO=probar ;;
    --solo-base) ARCHIVOS=0 ;;
    --solo-archivos) BASE=0 ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    -*) fallar "Opción desconocida: $argumento" ;;
    *) RESPALDO="$argumento" ;;
  esac
done
((BASE || ARCHIVOS)) || fallar "--solo-base y --solo-archivos no van juntas."

# ── Ubicar el respaldo ───────────────────────────────────────
if [[ -z "$RESPALDO" ]]; then
  [[ -n "$RESPALDOS_DIR" ]] || fallar "Define RESPALDOS_DIR o indica la ruta del respaldo."
  RESPALDO="$RESPALDOS_DIR/ultimo"
elif [[ ! -d "$RESPALDO" && -n "$RESPALDOS_DIR" ]]; then
  RESPALDO="$RESPALDOS_DIR/$RESPALDO"
fi
[[ -d "$RESPALDO" ]] || fallar "No existe el respaldo: $RESPALDO"
RESPALDO="$(cd "$RESPALDO" && pwd -P)"   # ruta real, no el enlace «ultimo»
VOLCADO="$RESPALDO/base.sql.gz"

for comando in docker rsync gzip sha256sum; do
  command -v "$comando" >/dev/null || fallar "Falta el comando «$comando»."
done
docker inspect -f '{{.State.Running}}' "$MYSQL_CONTAINER" 2>/dev/null | grep -qx true \
  || fallar "El contenedor $MYSQL_CONTAINER no está en marcha."

# Ejecuta SQL como root dentro del contenedor (la contraseña no sale de él).
# $1 = base de datos (vacío para ninguna); el SQL llega por la entrada estándar.
mysql_root() {
  docker exec -i -e BASE_DESTINO="${1:-}" "$MYSQL_CONTAINER" sh -c \
    'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" --default-character-set=utf8mb4 -N -B $BASE_DESTINO' \
    2> >(grep -v 'Using a password on the command line' >&2)
}
BASE_ACTUAL="$(docker exec "$MYSQL_CONTAINER" sh -c 'printf %s "$MYSQL_DATABASE"')"

# ── Revisar que el respaldo esté completo ────────────────────
registrar "Respaldo: $RESPALDO"
if ((BASE)); then
  [[ -f "$VOLCADO" ]] || fallar "Falta base.sql.gz en el respaldo."
  gzip -t "$VOLCADO" || fallar "base.sql.gz está dañado."
  esperado="$(sed -n 's/^sha256 base: *//p' "$RESPALDO/INFO.txt" 2>/dev/null || true)"
  if [[ -n "$esperado" ]]; then
    [[ "$(sha256sum "$VOLCADO" | cut -d' ' -f1)" == "$esperado" ]] \
      || fallar "La huella sha256 de base.sql.gz no coincide con INFO.txt: el archivo cambió."
    registrar "Volcado íntegro (sha256 coincide)."
  fi
fi
if ((ARCHIVOS)); then
  [[ -d "$RESPALDO/storage" ]] || fallar "Falta la carpeta storage/ en el respaldo."
fi

contar_tablas() {
  mysql_root "" <<<"SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = '$1';"
}
resumen_base() {
  mysql_root "$1" <<'SQL'
SELECT CONCAT('usuarios: ', (SELECT COUNT(*) FROM usuarios),
              ' · cursos: ', (SELECT COUNT(*) FROM cursos),
              ' · entregas: ', (SELECT COUNT(*) FROM entregas),
              ' · recursos: ', (SELECT COUNT(*) FROM recursos));
SELECT CONCAT('última migración: ', migration_name)
  FROM _prisma_migrations WHERE finished_at IS NOT NULL ORDER BY migration_name DESC LIMIT 1;
SQL
}

# ── Modo prueba ──────────────────────────────────────────────
if [[ "$MODO" == probar ]]; then
  if ((BASE)); then
    PRUEBA="${BASE_ACTUAL}_prueba_restauracion"
    trap 'mysql_root "" <<<"DROP DATABASE IF EXISTS \`$PRUEBA\`;" || true' EXIT
    registrar "Cargando el volcado en la base aparte $PRUEBA..."
    mysql_root "" <<<"DROP DATABASE IF EXISTS \`$PRUEBA\`; CREATE DATABASE \`$PRUEBA\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
    gzip -dc "$VOLCADO" | nice -n 19 docker exec -i -e BASE_DESTINO="$PRUEBA" "$MYSQL_CONTAINER" sh -c \
      'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" --default-character-set=utf8mb4 "$BASE_DESTINO"' \
      2> >(grep -v 'Using a password on the command line' >&2)
    tablas_prueba="$(contar_tablas "$PRUEBA")"
    tablas_actual="$(contar_tablas "$BASE_ACTUAL")"
    registrar "Tablas: respaldo $tablas_prueba · base actual $tablas_actual"
    ((tablas_prueba > 0)) || fallar "El volcado no creó ninguna tabla."
    [[ "$tablas_prueba" == "$tablas_actual" ]] \
      || registrar "AVISO: el número de tablas difiere (normal si hubo migraciones después del respaldo)."
    registrar "Respaldo  → $(resumen_base "$PRUEBA" | paste -sd' ' | sed 's/ última/ · última/')"
    registrar "Actual    → $(resumen_base "$BASE_ACTUAL" | paste -sd' ' | sed 's/ última/ · última/')"
  fi
  if ((ARCHIVOS)); then
    en_respaldo="$(find "$RESPALDO/storage" -type f | wc -l)"
    en_storage="$(find "$STORAGE_DIR" -type f | wc -l)"
    registrar "Archivos: respaldo $en_respaldo · storage/ actual $en_storage"
    # Leer todos los archivos comprueba que el disco de respaldos responde bien.
    find "$RESPALDO/storage" -type f -print0 | nice -n 19 xargs -0 -r cat > /dev/null \
      || fallar "No se pudieron leer todos los archivos del respaldo."
    registrar "Todos los archivos del respaldo se leen bien."
  fi
  registrar "Prueba de restauración correcta. La plataforma no se modificó."
  exit 0
fi

# ── Restauración real ────────────────────────────────────────
echo
echo "Se va a REEMPLAZAR lo actual por el respaldo $(basename "$RESPALDO"):"
((BASE)) && echo "  - la base de datos $BASE_ACTUAL"
((ARCHIVOS)) && echo "  - la carpeta $STORAGE_DIR (lo que no esté en el respaldo se borra)"
echo "Antes se hará un respaldo del estado actual. La plataforma estará detenida unos minutos."
read -r -p "Escribe RESTAURAR para continuar: " confirmacion
[[ "$confirmacion" == RESTAURAR ]] || fallar "Cancelado."

registrar "Respaldando el estado actual antes de restaurar..."
[[ -n "$RESPALDOS_DIR" ]] || RESPALDOS_DIR="$(dirname "$RESPALDO")"
RESPALDOS_DIR="$RESPALDOS_DIR" SIN_ROTACION=1 "$PROYECTO_DIR/scripts/respaldo.sh"

cd "$PROYECTO_DIR"
registrar "Deteniendo backend y frontend..."
docker compose stop backend frontend
# Si algo falla a medias, la plataforma se queda detenida: arrancarla con una base
# incompleta permitiría guardar datos encima. El respaldo previo permite repetir la
# restauración o volver al estado de antes.
trap 'registrar "ERROR: la restauración no terminó. Backend y frontend siguen detenidos. Corrige el problema y vuelve a ejecutar el script, o restaura el respaldo previo ($(readlink "$RESPALDOS_DIR/ultimo"))." >&2' ERR

if ((BASE)); then
  registrar "Restaurando la base $BASE_ACTUAL..."
  # Los permisos del usuario de la app están ligados al nombre de la base y se conservan.
  mysql_root "" <<<"DROP DATABASE IF EXISTS \`$BASE_ACTUAL\`; CREATE DATABASE \`$BASE_ACTUAL\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
  gzip -dc "$VOLCADO" | docker exec -i "$MYSQL_CONTAINER" sh -c \
    'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" --default-character-set=utf8mb4 "$MYSQL_DATABASE"' \
    2> >(grep -v 'Using a password on the command line' >&2)
  # El volcado regresa version_sesion a su valor de entonces: sin esto, volverían a
  # valer sesiones cerradas después del respaldo (cambio o reseteo de contraseña,
  # cuentas desactivadas). Se invalidan todas; cada quien vuelve a iniciar sesión.
  mysql_root "$BASE_ACTUAL" <<<"UPDATE usuarios SET version_sesion = version_sesion + 1;"
  registrar "Sesiones anteriores invalidadas: todos deben volver a iniciar sesión."
  registrar "Base restaurada → $(resumen_base "$BASE_ACTUAL" | paste -sd' ' | sed 's/ última/ · última/')"
fi

if ((ARCHIVOS)); then
  registrar "Restaurando storage/..."
  rsync -a --delete "$RESPALDO/storage/" "$STORAGE_DIR/"
  registrar "Archivos restaurados: $(find "$STORAGE_DIR" -type f | wc -l)"
fi

trap - ERR
registrar "Arrancando backend y frontend..."
docker compose start backend frontend
registrar "Restauración terminada. Si el respaldo es de un commit anterior, revisa que el código coincida (INFO.txt)."
