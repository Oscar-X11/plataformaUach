#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
# Plataforma UACH — instalación o actualización en un servidor Debian
# con Docker, publicada con Tailscale Funnel.
#
# Primera vez (como administrador del servidor):
#   sudo git clone -b master https://github.com/Oscar-X11/plataformaUach.git /opt/plataforma-uach
#   cd /opt/plataforma-uach && sudo bash scripts/instalar-servidor.sh
#
# Para actualizar, el mismo comando: descarga los cambios, recompila,
# aplica las migraciones y reinicia. No borra datos.
#
# Opciones:
#   --crear-swap   crea /swapfile de 4 GB si el servidor no tiene swap
#   --sin-funnel   no publica con Tailscale Funnel (solo red local / tailnet)
#
# Variables para cambiar los puertos del host (si alguno está ocupado):
#   NGINX_HTTPS_PORT (9443)  NGINX_PORT (9080)  MYSQL_HOST_PORT (3307)
#   REDIS_HOST_PORT (6380)   FUNNEL_PUERTO (443; Funnel admite 443, 8443, 10000)
#   DOMINIO (por omisión, el nombre de Tailscale del servidor)
#
# No toca otros contenedores ni otras bases de datos: levanta su propio MySQL
# (solo escucha en 127.0.0.1) y usa nombres de contenedor uach_*.
# ─────────────────────────────────────────────────────────────
set -euo pipefail

CREAR_SWAP=0
USAR_FUNNEL=1
for arg in "$@"; do
  case "$arg" in
    --crear-swap) CREAR_SWAP=1 ;;
    --sin-funnel) USAR_FUNNEL=0 ;;
    -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
    *) echo "Opción desconocida: $arg" >&2; exit 2 ;;
  esac
done

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ"

paso() { printf '\n==> %s\n' "$*"; }
falla() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

# ── 0. Código al día ────────────────────────────────────────
# git pull puede cambiar este mismo archivo: después de descargar se vuelve a
# ejecutar desde el principio con la versión nueva.
if [ -z "${UACH_ACTUALIZADO:-}" ] && [ -d .git ]; then
  paso "Descargando la última versión del código"
  git -c safe.directory="$RAIZ" pull --ff-only
  UACH_ACTUALIZADO=1 exec bash "$RAIZ/scripts/instalar-servidor.sh" "$@"
fi

# ── 1. Requisitos ───────────────────────────────────────────
paso "Revisando requisitos"
[ "$(id -u)" -eq 0 ] || falla "Corre el script con sudo: sudo bash scripts/instalar-servidor.sh"
command -v docker >/dev/null || falla "Falta Docker. Instálalo con: curl -fsSL https://get.docker.com | sh"
docker compose version >/dev/null 2>&1 || falla "Falta el plugin «docker compose» (apt install docker-compose-plugin)"
command -v openssl >/dev/null || falla "Falta openssl (apt install openssl)"
command -v git >/dev/null || falla "Falta git (apt install git)"
if [ "$USAR_FUNNEL" -eq 1 ]; then
  command -v tailscale >/dev/null || falla "Falta Tailscale. Usa --sin-funnel si no se publicará con Funnel."
fi

# Memoria: compilar Next.js puede pedir ~2 GB por unos minutos.
mem_total_mb=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
swap_mb=$(awk '/SwapTotal/ {print int($2/1024)}' /proc/meminfo)
echo "RAM: ${mem_total_mb} MB · swap: ${swap_mb} MB · libre ahora: $(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo) MB"
if [ "$swap_mb" -eq 0 ] && [ "$mem_total_mb" -lt 6000 ]; then
  if [ "$CREAR_SWAP" -eq 1 ]; then
    paso "Creando swap de 4 GB en /swapfile"
    fallocate -l 4G /swapfile 2>/dev/null || dd if=/dev/zero of=/swapfile bs=1M count=4096 status=progress
    chmod 600 /swapfile
    mkswap /swapfile >/dev/null
    swapon /swapfile
    grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
    printf 'vm.swappiness=10\nvm.vfs_cache_pressure=50\n' > /etc/sysctl.d/99-swap.conf
    sysctl --system >/dev/null
  else
    falla "El servidor tiene menos de 6 GB de RAM y no tiene swap: la compilación podría tumbar otros servicios.
Vuelve a correrlo con --crear-swap (crea /swapfile de 4 GB) o crea la swap a mano."
  fi
fi

# ── 3. Configuración (.env) — solo la primera vez ───────────
NGINX_HTTPS_PORT="${NGINX_HTTPS_PORT:-9443}"
NGINX_PORT="${NGINX_PORT:-9080}"
MYSQL_HOST_PORT="${MYSQL_HOST_PORT:-3307}"
REDIS_HOST_PORT="${REDIS_HOST_PORT:-6380}"
FUNNEL_PUERTO="${FUNNEL_PUERTO:-443}"

if [ -z "${DOMINIO:-}" ] && [ "$USAR_FUNNEL" -eq 1 ]; then
  DOMINIO=$(tailscale status --json --peers=false | sed -n 's/.*"DNSName": *"\([^"]*\)".*/\1/p' | head -1)
  DOMINIO="${DOMINIO%.}"
  [ -n "$DOMINIO" ] || falla "No se pudo leer el nombre de Tailscale del servidor. Pásalo con DOMINIO=<nombre>.ts.net"
fi
DOMINIO="${DOMINIO:-$(hostname -I | awk '{print $1}')}"
ORIGEN="https://${DOMINIO}"
[ "$FUNNEL_PUERTO" = "443" ] || ORIGEN="${ORIGEN}:${FUNNEL_PUERTO}"
[ "$USAR_FUNNEL" -eq 1 ] || ORIGEN="https://${DOMINIO}:${NGINX_HTTPS_PORT}"

if [ ! -f .env ]; then
  paso "Creando .env con contraseñas aleatorias"

  # Puertos libres en el host (solo se revisa al crear la configuración).
  for puerto in "$NGINX_HTTPS_PORT" "$NGINX_PORT" "$MYSQL_HOST_PORT" "$REDIS_HOST_PORT"; do
    if ss -ltnH "sport = :$puerto" | grep -q .; then
      falla "El puerto $puerto ya está en uso. Elige otro, por ejemplo: NGINX_HTTPS_PORT=9444 sudo -E bash scripts/instalar-servidor.sh"
    fi
  done

  admin_pass=$(openssl rand -hex 9)   # 18 caracteres
  umask 077
  cat > .env <<EOF
# Generado por scripts/instalar-servidor.sh el $(date '+%Y-%m-%d %H:%M'). No se versiona.
NODE_ENV=production

NGINX_PORT=${NGINX_PORT}
NGINX_HTTPS_PORT=${NGINX_HTTPS_PORT}

MYSQL_DATABASE=uach_platform
MYSQL_USER=uach_app
MYSQL_PASSWORD=$(openssl rand -hex 24)
MYSQL_ROOT_PASSWORD=$(openssl rand -hex 24)
MYSQL_HOST_PORT=${MYSQL_HOST_PORT}
REDIS_HOST_PORT=${REDIS_HOST_PORT}
# docker-compose fija DATABASE_URL y REDIS_URL dentro de los contenedores.

JWT_SECRET=$(openssl rand -hex 48)
JWT_EXPIRES_IN=8h
SESSION_MAX_DAYS=14
CORS_ORIGINS=${ORIGEN}
# 2 = Nginx detrás de Tailscale Funnel (cada visitante con su propio límite); 1 sin Funnel.
TRUST_PROXY_HOPS=$([ "$USAR_FUNNEL" -eq 1 ] && echo 2 || echo 1)

SEED_ADMIN_USERNAME=ADMIN
SEED_ADMIN_PASSWORD=${admin_pass}
SEED_ADMIN_NAME=Administrador UACH
EOF
  umask 022
else
  echo "Se conserva el .env existente (contraseñas y puertos de la instalación anterior)."
  # Leer los puertos que ya se usan.
  NGINX_HTTPS_PORT=$(sed -n 's/^NGINX_HTTPS_PORT=//p' .env)
  ORIGEN=$(sed -n 's/^CORS_ORIGINS=//p' .env | cut -d, -f1)
fi

# ── 4. Certificado para Nginx ───────────────────────────────
# Funnel entrega al público un certificado válido y habla con Nginx por dentro,
# así que aquí basta uno autofirmado.
if [ ! -f nginx/certs/fullchain.pem ] || [ ! -f nginx/certs/privkey.pem ]; then
  paso "Generando certificado autofirmado para Nginx"
  mkdir -p nginx/certs nginx/certbot
  openssl req -x509 -newkey rsa:2048 -nodes -days 825 -subj "/CN=${DOMINIO}" \
    -keyout nginx/certs/privkey.pem -out nginx/certs/fullchain.pem 2>/dev/null
  chmod 600 nginx/certs/privkey.pem
fi
mkdir -p nginx/certbot

# El backend corre como el usuario «node» (uid 1000) y escribe en storage/.
chown -R 1000:1000 storage

# ── 5. Compilar (de uno en uno, para no juntar dos builds en 4 GB) ──
paso "Compilando el backend (unos minutos)"
docker compose build backend
paso "Compilando el frontend (unos minutos)"
docker compose build frontend

# ── 6. Base de datos ────────────────────────────────────────
paso "Arrancando MySQL y Redis"
docker compose up -d --wait mysql redis

paso "Aplicando migraciones"
docker compose run --rm --no-deps backend npx prisma migrate deploy

# El seed solo corre una vez: después el administrador puede cambiar el
# catálogo (p. ej. la calificación aprobatoria) y no hay que pisarlo.
SEED_NUEVO=0
if [ ! -f storage/.seed-ok ]; then
  paso "Cargando catálogo inicial y administrador"
  docker compose run --rm --no-deps backend npx prisma db seed
  date '+%Y-%m-%d %H:%M' > storage/.seed-ok
  SEED_NUEVO=1
fi

# ── 7. Arrancar todo ────────────────────────────────────────
paso "Arrancando la plataforma"
docker compose up -d
docker image prune -f >/dev/null   # imágenes viejas de compilaciones anteriores

# ── 8. Publicar con Tailscale Funnel ────────────────────────
if [ "$USAR_FUNNEL" -eq 1 ]; then
  paso "Publicando con Tailscale Funnel en ${ORIGEN}"
  # No pisar lo que el servidor ya publique por ese puerto.
  actual=$(tailscale serve status 2>/dev/null || true)
  if printf '%s' "$actual" | grep -q ":${FUNNEL_PUERTO}" && ! printf '%s' "$actual" | grep -q "localhost:${NGINX_HTTPS_PORT}"; then
    printf '%s\n' "$actual"
    falla "Tailscale ya publica algo en el puerto ${FUNNEL_PUERTO}. Usa otro con FUNNEL_PUERTO=8443 o FUNNEL_PUERTO=10000
(y borra .env para que CORS_ORIGINS tome la dirección nueva)."
  fi
  # Funnel necesita certificados HTTPS y el permiso «funnel» en la red de Tailscale.
  # Sin ellos, `tailscale funnel` se queda esperando: mejor terminar y avisar.
  estado_ts=$(tailscale status --json --peers=false 2>/dev/null || true)
  if printf '%s' "$estado_ts" | grep -q '"CertDomains"' && printf '%s' "$estado_ts" | grep -q 'cap/funnel'; then
    tailscale funnel --bg --https="${FUNNEL_PUERTO}" "https+insecure://localhost:${NGINX_HTTPS_PORT}"
    FUNNEL_LISTO=1
  else
    FUNNEL_LISTO=0
    echo "Funnel todavía no está permitido en la red de Tailscale: la plataforma queda instalada,"
    echo "pero aún no se publica en internet (ver el resumen al final)."
  fi
fi

# ── 9. Resumen ──────────────────────────────────────────────
paso "Comprobando que responda"
ok=0
if command -v curl >/dev/null; then
  for _ in $(seq 1 30); do
    if curl -ksf -o /dev/null "https://localhost:${NGINX_HTTPS_PORT}/login"; then ok=1; break; fi
    sleep 4
  done
else
  sleep 20
  docker compose ps --format '{{.Service}} {{.Health}}' | grep -q 'backend healthy' && ok=1
fi

echo
echo "────────────────────────────────────────────────────────"
if [ "$ok" -eq 1 ]; then
  echo " Plataforma UACH en marcha"
else
  echo " Los contenedores arrancaron pero la página aún no responde."
  echo " Revisa con: docker compose ps   y   docker compose logs --tail=50 backend frontend"
fi
echo
echo " Dirección:       ${ORIGEN}"
if [ "$USAR_FUNNEL" -eq 1 ] && [ "${FUNNEL_LISTO:-0}" -eq 0 ]; then
  echo
  echo " AÚN NO ESTÁ PUBLICADA. La cuenta administradora de Tailscale debe:"
  echo "   1. En https://login.tailscale.com/admin/dns activar MagicDNS y «Enable HTTPS»."
  echo "   2. En Access controls agregar:"
  echo '      "nodeAttrs": [{"target": ["autogroup:member"], "attr": ["funnel"]}]'
  echo "   3. Volver a correr este script (no borra datos)."
  echo " Mientras tanto, desde la red de Tailscale: https://$(tailscale ip -4 2>/dev/null | head -1):${NGINX_HTTPS_PORT}"
  echo " (con advertencia de certificado)."
fi
if [ "$SEED_NUEVO" -eq 1 ]; then
  echo " Administrador:   ADMIN"
  echo " Contraseña:      $(sed -n 's/^SEED_ADMIN_PASSWORD=//p' .env)"
  echo
  echo " Guarda esta contraseña y pásala al dueño de la plataforma."
  echo " Queda también en ${RAIZ}/.env (SEED_ADMIN_PASSWORD)."
fi
echo
echo " Para actualizar:  cd ${RAIZ} && sudo bash scripts/instalar-servidor.sh"
echo " Para detener:     cd ${RAIZ} && docker compose down"
echo "────────────────────────────────────────────────────────"
