# Instalación en el servidor — Plataforma UACH

Guía para el **administrador del servidor**. Explica cómo instalar, actualizar y quitar la plataforma en un servidor Debian con Docker, publicada en internet con **Tailscale Funnel**.

> Versión actual: **demostración**. La contraseña inicial de los alumnos importados es su matrícula, y la de los docentes importados, su número de empleado. No se debe usar todavía con personas reales.

### Estado actual

| | |
| --- | --- |
| Instalada | 2026-12-01, en `/opt/plataforma-uach` del servidor `sistemas` |
| Dirección pública | **https://sistemas.tailee641f.ts.net** (Tailscale Funnel, certificado válido) |
| Probada | Desde fuera de Tailscale: páginas, certificado e inicio de sesión de `ADMIN` |
| Cómo se instaló | Paso a paso en la [sección 14](#14-registro-de-la-instalación-del-2026-12-01) |

---

## Índice

1. [Resumen](#1-resumen)
2. [Qué instala y qué no toca](#2-qué-instala-y-qué-no-toca)
3. [Requisitos](#3-requisitos)
4. [Paso 1: permitir Funnel en Tailscale](#4-paso-1-permitir-funnel-en-tailscale)
5. [Paso 2: preparar el servidor](#5-paso-2-preparar-el-servidor)
6. [Paso 3: instalar](#6-paso-3-instalar)
7. [Paso 4: comprobar](#7-paso-4-comprobar)
8. [Actualizar](#8-actualizar)
9. [Operación diaria](#9-operación-diaria)
10. [Cambiar puertos u opciones](#10-cambiar-puertos-u-opciones)
11. [Problemas comunes](#11-problemas-comunes)
12. [Detener, despublicar o desinstalar](#12-detener-despublicar-o-desinstalar)
13. [Seguridad](#13-seguridad)
14. [Registro de la instalación del 2026-12-01](#14-registro-de-la-instalación-del-2026-12-01)

---

## 1. Resumen

Si el servidor ya tiene Docker, git y Tailscale, y Funnel está permitido, todo se reduce a esto:

```bash
sudo git clone -b master https://github.com/Oscar-X11/plataformaUach.git /opt/plataforma-uach
cd /opt/plataforma-uach && sudo bash scripts/instalar-servidor.sh
```

Al terminar, el script imprime la **dirección** (`https://<servidor>.<red>.ts.net`) y la **contraseña del usuario `ADMIN`**.

---

## 2. Qué instala y qué no toca

### Qué levanta

Cinco contenedores con Docker Compose, todos con nombre `uach_*`:

| Contenedor | Qué es | Memoria máxima | Puerto en el servidor |
| --- | --- | --- | --- |
| `uach_mysql` | MySQL 8.4 propio de la plataforma | 1 GB | `127.0.0.1:3307` (solo local) |
| `uach_redis` | Redis 7 | 160 MB | `127.0.0.1:6380` (solo local) |
| `uach_backend` | API (NestJS) | 512 MB | ninguno (interno) |
| `uach_frontend` | Páginas (Next.js) | 512 MB | ninguno (interno) |
| `uach_nginx` | Proxy HTTPS | 96 MB | `9443` (HTTPS) y `9080` (redirige a HTTPS) |

En total usa **como máximo unos 2.3 GB de RAM**. Al compilar, Next.js puede pedir unos 2 GB más durante algunos minutos (solo al instalar o actualizar).

Recorrido de una visita:

```
Celular / PC ──HTTPS──> Tailscale Funnel (puerto 443 público, certificado válido)
                              │
                              └──> localhost:9443  Nginx (uach_nginx)
                                        ├── /api/  → uach_backend → uach_mysql, uach_redis
                                        └── resto  → uach_frontend
```

### Qué no toca

- **No usa ningún MySQL que ya exista** (por ejemplo, el del puerto 3306 ni la base `plataforma_uach` que se creó a mano). Levanta su propio MySQL en un volumen de Docker.
- No modifica otros contenedores, redes ni volúmenes.
- No abre puertos en el router: Funnel sale por la conexión de Tailscale.
- Solo cambia el sistema si se le pide con `--crear-swap` (ver el [paso 2](#5-paso-2-preparar-el-servidor)).

### Dónde quedan las cosas

| Ruta | Contenido |
| --- | --- |
| `/opt/plataforma-uach/` | Código (clon de GitHub) |
| `/opt/plataforma-uach/.env` | Configuración y contraseñas generadas (permisos `600`) |
| `/opt/plataforma-uach/storage/` | Archivos que suben docentes y alumnos |
| `/opt/plataforma-uach/nginx/certs/` | Certificado autofirmado de Nginx |
| Volumen `plataforma-uach_mysql_data` | Datos de MySQL |
| Volumen `plataforma-uach_redis_data` | Datos de Redis |

---

## 3. Requisitos

| Requisito | Cómo comprobarlo |
| --- | --- |
| Debian (probado en Debian 12 y 13) u otro Linux con systemd, y acceso con `sudo` | `sudo -v` |
| Docker con el plugin Compose v2 o posterior | `docker compose version` |
| git y openssl | `git --version`, `openssl version` |
| Tailscale conectado | `tailscale status` |
| Unos 3 GB de RAM libres y swap (o 6 GB o más de RAM) | `free -h` |
| Unos 10 GB de disco libres (imágenes y compilación) | `df -h /opt /var/lib/docker` |
| Puertos libres en el servidor: 9443, 9080, 3307 y 6380 | `sudo ss -ltnp \| grep -E ':(9443\|9080\|3307\|6380) '` (sin salida = libres) |
| El puerto 443 de Tailscale sin usar por otra cosa | `tailscale serve status` (ver [Cambiar puertos](#10-cambiar-puertos-u-opciones) si ya se usa) |

`curl` es opcional: si está, el script lo usa para comprobar que la página responda.

---

## 4. Paso 1: permitir Funnel en Tailscale

Funnel publica un servicio del servidor en internet con un certificado HTTPS válido y la dirección `https://<servidor>.<red>.ts.net`. Tiene que estar permitido en la red de Tailscale. Esto lo hace **la cuenta administradora de la red** en la consola web.

### 4.1 Activar MagicDNS y los certificados HTTPS

1. Entra a <https://login.tailscale.com/admin/dns>.
2. Comprueba que **MagicDNS** esté activado.
3. En **HTTPS Certificates**, pulsa **Enable HTTPS**.

### 4.2 Permitir Funnel

**Forma fácil (la que se usó):** el propio Tailscale da un enlace que lo habilita con un clic.

1. En el servidor:

   ```bash
   sudo tailscale funnel --bg --https=443 https+insecure://localhost:9443
   ```

2. Si Funnel no está permitido, en lugar de publicar responde:

   ```
   Funnel is not enabled on your tailnet.
   To enable, visit:
            https://login.tailscale.com/f/funnel?node=...
   ```

3. La **cuenta administradora** de Tailscale abre ese enlace y pulsa **Enable**. Tailscale agrega el permiso a la política por su cuenta.
4. El comando se queda esperando; se puede cortar con `Ctrl+C`. Después se vuelve a correr el instalador (no borra datos) y publica.

**Forma manual:** editar la política.

1. Entra a <https://login.tailscale.com/admin/acls/file> (Access controls).
2. Agrega el atributo `funnel`. Si la política ya tiene `"nodeAttrs"`, añade solo el bloque dentro de la lista:

```json
"nodeAttrs": [
  {
    "target": ["autogroup:member"],
    "attr": ["funnel"]
  }
]
```

3. Guarda.

Si prefieres limitarlo a un solo servidor, en `target` puedes usar una etiqueta del nodo (por ejemplo `"tag:servidor"`) en lugar de `autogroup:member`.

> Si te saltas este paso, el script instala la plataforma de todos modos y al final avisa «AÚN NO ESTÁ PUBLICADA». Haz este paso y vuelve a correr el script para publicarla; no borra datos.

### 4.3 Comprobar que quedó permitido

```bash
tailscale status --json --peers=false | grep -A2 '"CertDomains"'   # debe listar <servidor>.<red>.ts.net
tailscale status --json --peers=false | grep -c 'cap/funnel'       # mayor que 0
```

El primero confirma HTTPS (4.1) y el segundo, Funnel (4.2). Los cambios en la consola pueden tardar uno o dos minutos en llegar al servidor.

---

## 5. Paso 2: preparar el servidor

Solo lo que falte.

### Docker

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo systemctl enable --now docker
docker compose version     # debe responder «Docker Compose version v2...» o posterior
```

### git, openssl y curl

```bash
sudo apt update && sudo apt install -y git openssl curl
```

### Swap

Compilar Next.js puede pedir unos 2 GB. Sin swap, en un servidor de 4 GB el sistema puede matar procesos, **incluidos los servicios que ya corren en el servidor**. Por eso el script **se detiene** si el servidor tiene menos de 6 GB de RAM y ninguna swap.

Hay dos opciones:

- Que el script la cree: corre el instalador con `--crear-swap` (crea `/swapfile` de 4 GB, la deja permanente en `/etc/fstab` y fija `vm.swappiness=10`).
- Crearla a mano:

  ```bash
  sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile
  sudo mkswap /swapfile && sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
  ```

Comprobar: `swapon --show` y `free -h`.

---

## 6. Paso 3: instalar

```bash
sudo git clone -b master https://github.com/Oscar-X11/plataformaUach.git /opt/plataforma-uach
cd /opt/plataforma-uach
sudo bash scripts/instalar-servidor.sh
```

Con swap creada por el script:

```bash
sudo bash scripts/instalar-servidor.sh --crear-swap
```

### Lo que hace el script, en orden

1. **Descarga la última versión** del código (`git pull`) y se vuelve a ejecutar con ella.
2. **Revisa los requisitos:** que corra con `sudo`, Docker, Compose, git, openssl, Tailscale y la memoria y swap.
3. **Crea `.env`** (solo la primera vez):
   - Revisa que los puertos 9443, 9080, 3307 y 6380 estén libres.
   - Genera contraseñas aleatorias para MySQL, el secreto de las sesiones (`JWT_SECRET`) y la contraseña de `ADMIN`.
   - Fija la dirección pública (`CORS_ORIGINS`) con el nombre de Tailscale del servidor.
   - Fija `TRUST_PROXY_HOPS=2` para que, detrás de Funnel, cada visitante tenga su propio límite de inicios de sesión.
4. **Crea un certificado autofirmado** para Nginx en `nginx/certs/`. El público nunca lo ve: Funnel entrega el certificado válido y habla con Nginx por dentro.
5. **Da permisos** a `storage/` para el usuario del backend (uid 1000).
6. **Compila** el backend y después el frontend, de uno en uno para no juntar dos compilaciones en memoria. Es lo que más tarda: **de 5 a 15 minutos** la primera vez.
7. **Arranca MySQL y Redis**, espera a que estén sanos y **aplica las migraciones** (crea las tablas).
8. **Carga el catálogo inicial** (niveles, carreras y periodos) y crea el usuario `ADMIN` (solo la primera vez).
9. **Arranca toda la plataforma** y borra las imágenes viejas de compilaciones anteriores.
10. **Publica con Funnel** (`tailscale funnel --bg --https=443 https+insecure://localhost:9443`), salvo que el puerto 443 de Tailscale ya se use para otra cosa. Si HTTPS o Funnel no están permitidos todavía, no se queda esperando: termina la instalación y el resumen dice «AÚN NO ESTÁ PUBLICADA» con los pasos que faltan.
11. **Comprueba** que la página responda e imprime el resumen.

### Resultado

```
────────────────────────────────────────────────────────
 Plataforma UACH en marcha

 Dirección:       https://sistemas.tailee641f.ts.net
 Administrador:   ADMIN
 Contraseña:      3f9a1c0e7b2d4a6f81

 Guarda esta contraseña y pásala al dueño de la plataforma.
 Queda también en /opt/plataforma-uach/.env (SEED_ADMIN_PASSWORD).
 ...
────────────────────────────────────────────────────────
```

**Pásale la dirección y la contraseña a Oscar** por un medio privado.

> Las órdenes de git dentro de `/opt/plataforma-uach` (por ejemplo `git log`) también van con `sudo`: la carpeta es de root y, sin `sudo`, git responde «posesión dudosa» (*dubious ownership*).

---

## 7. Paso 4: comprobar

```bash
cd /opt/plataforma-uach
docker compose ps                  # los 5 servicios «running»; backend «healthy»
tailscale funnel status            # https://<servidor>.ts.net (Funnel on) → https+insecure://localhost:9443
curl -kI https://localhost:9443/login   # HTTP/2 200
```

Después, desde un **celular con datos móviles** (sin Wi-Fi ni Tailscale), abre la dirección: debe aparecer la pantalla de inicio de sesión **sin advertencia de seguridad**.

> La primera vez que se publica un nombre con Funnel, el certificado y el DNS público pueden tardar **unos minutos** en estar listos.

**Desde una computadora que sí tiene Tailscale**, el nombre `.ts.net` apunta a la red privada y no prueba Funnel. Para probar la entrada pública desde ahí, se busca la IP en un DNS público y se fuerza la conexión a ella (sin `-k`, así el certificado tiene que ser válido):

```bash
H=sistemas.tailee641f.ts.net
IP=$(curl -s "https://cloudflare-dns.com/dns-query?name=$H&type=A" -H 'accept: application/dns-json' \
     | grep -oE '"data":"[0-9.]+"' | head -1 | cut -d'"' -f4)
curl -s --resolve "$H:443:$IP" -o /dev/null -w '%{http_code}\n' "https://$H/login"   # 200
```

---

## 8. Actualizar

Guía completa, con pruebas, cambios en la base de datos y cómo volver atrás: [`ACTUALIZACIONES.md`](ACTUALIZACIONES.md).

Cuando haya cambios en GitHub, el mismo comando:

```bash
cd /opt/plataforma-uach && sudo bash scripts/instalar-servidor.sh
```

- Descarga el código, recompila, aplica las migraciones nuevas y reinicia.
- **No borra datos** ni cambia contraseñas: conserva `.env`, los volúmenes y `storage/`.
- No vuelve a cargar el catálogo inicial: el administrador pudo cambiarlo desde la plataforma. Para forzarlo, borra `storage/.seed-ok`.
- La plataforma no responde durante unos segundos mientras se reinician los contenedores.
- Tarda de 3 a 10 minutos, casi todo en recompilar.

### Desde la computadora de desarrollo, por SSH

Con la llave SSH instalada (ver [sección 14](#14-registro-de-la-instalación-del-2026-12-01)), sin entrar al servidor:

```bash
ssh -t <usuario>@<servidor> 'cd /opt/plataforma-uach && sudo bash scripts/instalar-servidor.sh'
```

`-t` abre una terminal para que `sudo` pueda pedir la contraseña. El orden es: subir los cambios a `master` en GitHub y después correr este comando.

---

## 9. Operación diaria

Todos los comandos se corren dentro de `/opt/plataforma-uach`.

| Para… | Comando |
| --- | --- |
| Ver el estado | `docker compose ps` |
| Ver el consumo de memoria | `docker stats --no-stream` y `free -h` |
| Ver los registros del backend | `docker compose logs --tail=100 -f backend` |
| Ver los registros del frontend | `docker compose logs --tail=100 -f frontend` |
| Reiniciar un servicio | `docker compose restart backend` |
| Detener todo (sin borrar datos) | `docker compose down` |
| Volver a arrancar | `docker compose up -d` |
| Espacio en disco de Docker | `docker system df` |

- Los contenedores tienen `restart: unless-stopped`: **arrancan solos** al reiniciar el servidor.
- Funnel con `--bg` también queda guardado y vuelve tras reiniciar.
- Si un servicio llega a su límite de memoria, Docker reinicia solo ese servicio.

### Respaldos (opcional en la demostración)

El proyecto trae `scripts/respaldo.sh` y `scripts/restaurar.sh`. Necesitan un disco distinto del de `storage/`. Los pasos están en el README, sección «Servidor Debian: respaldos automáticos». Para la demostración no son obligatorios.

---

## 10. Cambiar puertos u opciones

El script acepta variables de entorno. Con `sudo` hay que pasarlas **después** de `sudo`:

```bash
sudo NGINX_HTTPS_PORT=9444 MYSQL_HOST_PORT=3308 bash scripts/instalar-servidor.sh
```

| Variable | Por omisión | Para qué |
| --- | --- | --- |
| `NGINX_HTTPS_PORT` | `9443` | Puerto HTTPS de Nginx en el servidor (Funnel apunta aquí) |
| `NGINX_PORT` | `9080` | Puerto HTTP de Nginx (solo redirige a HTTPS) |
| `MYSQL_HOST_PORT` | `3307` | MySQL de la plataforma, solo en `127.0.0.1` |
| `REDIS_HOST_PORT` | `6380` | Redis, solo en `127.0.0.1` |
| `FUNNEL_PUERTO` | `443` | Puerto público de Funnel. Solo admite `443`, `8443` o `10000` |
| `DOMINIO` | nombre de Tailscale | Dirección pública, si se quiere otra |

| Opción | Para qué |
| --- | --- |
| `--crear-swap` | Crea `/swapfile` de 4 GB si no hay swap |
| `--sin-funnel` | No publica con Funnel: solo se entra por `https://<IP>:9443`, con advertencia por el certificado autofirmado |
| `--help` | Muestra la ayuda |

**Importante:** los puertos y la dirección se guardan en `.env` la primera vez. Para cambiarlos después:

```bash
cd /opt/plataforma-uach
docker compose down
sudo rm .env                # se generan contraseñas NUEVAS para MySQL: ver nota
sudo NGINX_HTTPS_PORT=9444 bash scripts/instalar-servidor.sh
```

> Nota: MySQL ya creó su usuario con la contraseña anterior. Si borras `.env` sin borrar también el volumen de MySQL, el backend no podrá conectarse. Es mejor **editar a mano** los valores dentro de `.env` (`NGINX_HTTPS_PORT`, `CORS_ORIGINS`, etc.) y volver a correr el script.

### Si el puerto 443 de Tailscale ya se usa

Si en el servidor ya se publica otra cosa con `tailscale serve` o `tailscale funnel` en el 443, el script se detiene sin tocarla. Usa otro puerto público:

```bash
sudo FUNNEL_PUERTO=8443 bash scripts/instalar-servidor.sh
```

La dirección queda como `https://<servidor>.ts.net:8443`. Si `.env` ya existía, cambia también en él `CORS_ORIGINS=https://<servidor>.ts.net:8443`.

---

## 11. Problemas comunes

| Mensaje o síntoma | Causa | Qué hacer |
| --- | --- | --- |
| `Corre el script con sudo` | Se ejecutó sin permisos de administrador | `sudo bash scripts/instalar-servidor.sh` |
| `menos de 6 GB de RAM y no tiene swap` | Protección para no tumbar otros servicios al compilar | Agregar `--crear-swap` o crear la swap a mano |
| `El puerto XXXX ya está en uso` | Otro servicio ocupa ese puerto | Elegir otro con la variable correspondiente ([sección 10](#10-cambiar-puertos-u-opciones)) |
| `Tailscale ya publica algo en el puerto 443` | Funnel o Serve ya se usan para otra cosa | `FUNNEL_PUERTO=8443` |
| El resumen dice «AÚN NO ESTÁ PUBLICADA» | Funnel o los certificados HTTPS no están permitidos en la red de Tailscale | Hacer el [paso 1](#4-paso-1-permitir-funnel-en-tailscale) (el enlace de la forma fácil) y volver a correr el script (no borra datos) |
| `Funnel is not enabled on your tailnet` con un enlace | Funnel no está permitido | Abrir el enlace con la cuenta administradora de Tailscale y pulsar **Enable** |
| `fatal: detected dubious ownership` / «posesión dudosa» | Se corrió git sin `sudo` en una carpeta de root | Usar `sudo git ...`; el script ya lo evita |
| `Not possible to fast-forward` | Se editaron archivos del repositorio en el servidor | `git status`, y descartar esos cambios con `git checkout -- <archivo>` (nunca borrar `.env` ni `storage/`) |
| La compilación se corta con `Killed` o `exit code 137` | Falta memoria | Revisar `free -h`, agregar o ampliar swap y repetir |
| `docker compose ps` muestra el backend `unhealthy` o reiniciándose | Error al arrancar | `docker compose logs --tail=80 backend`. Si dice `JWT_SECRET` o `COOKIE_SECURE`, revisar `.env` |
| La página carga pero el inicio de sesión falla siempre | La dirección con la que se entra no coincide con `CORS_ORIGINS` | Entrar exactamente por la dirección que imprimió el script |
| «Demasiadas peticiones» al iniciar sesión | Límite de 5 intentos por minuto por persona | Esperar un minuto |
| Desde el celular «no se puede acceder al sitio» | Funnel recién activado o no activo | `tailscale funnel status`; esperar unos minutos tras la primera publicación |
| Desde una PC con Tailscale abre, pero no se sabe si funciona desde fuera | Con Tailscale el nombre apunta a la red privada | Probar con datos móviles o con la prueba por DNS público del [paso 4](#7-paso-4-comprobar) |
| Error 502 de Nginx | El frontend o el backend aún arrancan | Esperar 30 s; si sigue, ver los registros |

Para pedir ayuda, manda la salida de:

```bash
cd /opt/plataforma-uach
docker compose ps
docker compose logs --tail=80 backend frontend nginx
tailscale funnel status
free -h
```

> Antes de compartir registros, revisa que no tengan contraseñas. `.env` **nunca** se comparte.

---

## 12. Detener, despublicar o desinstalar

### Quitarla de internet (sigue funcionando por dentro)

```bash
sudo tailscale funnel --https=443 off
```

### Detenerla sin borrar nada

```bash
cd /opt/plataforma-uach && docker compose down
```

### Desinstalar por completo (borra todos los datos)

> Esto borra la base de datos, los archivos subidos y la configuración. No se puede deshacer.

```bash
sudo tailscale funnel --https=443 off
cd /opt/plataforma-uach
docker compose down -v --rmi local     # contenedores, volúmenes (datos) e imágenes
cd / && sudo rm -rf /opt/plataforma-uach
```

La swap creada con `--crear-swap` se queda. Para quitarla: `sudo swapoff /swapfile`, borra la línea `/swapfile` de `/etc/fstab` y `sudo rm /swapfile /etc/sysctl.d/99-swap.conf`.

---

## 13. Seguridad

- **Con Funnel, la plataforma queda pública en internet.** Cualquiera con la dirección ve la pantalla de inicio de sesión. No hay registro abierto: solo entran las cuentas que crea el administrador.
- **Versión de demostración:** la contraseña inicial de los alumnos importados es su **matrícula**, y la de los docentes importados, su **número de empleado**. La plataforma les pide cambiarla al entrar. Mientras sea demostración, no conviene importar personas reales.
- `.env` tiene todas las contraseñas y el secreto de las sesiones: permisos `600`; no se versiona ni se comparte.
- MySQL y Redis de la plataforma solo escuchan en `127.0.0.1`; no se alcanzan desde la red ni desde Tailscale.
- Nginx (9443 y 9080) sí escucha en todas las interfaces del servidor. Si no se quiere que se alcance por la red local o por Tailscale sin pasar por Funnel, se puede bloquear con el firewall dejando solo `127.0.0.1`.
- La contraseña de `ADMIN` debe cambiarse desde la plataforma (Perfil › «Cambiar contraseña», o directamente en `/cambiar-contrasena`) después de entrar por primera vez.
- Cada inicio de sesión tiene un límite de 5 intentos por minuto por visitante, y las sesiones expiran solas.
- La cuenta del servidor con la que se entra por SSH debe tener una contraseña fuerte (`passwd`): `sudo` la pide. Lo más cómodo y seguro es entrar con llave SSH.
- Funnel publica **solo** la plataforma (el puerto 9443 a través del 443 público). SSH, el MySQL y el Adminer que ya tenía el servidor no quedan en internet.

---

## 14. Registro de la instalación del 2026-12-01

Cómo se subió la plataforma al servidor `sistemas`, en orden. No incluye contraseñas ni datos de acceso.

### Servidor

| | |
| --- | --- |
| Sistema | Debian 13 (trixie), 4 CPU |
| Memoria | 6.7 GB de RAM y 6.9 GB de swap (no hubo que crearla) |
| Disco | 208 GB libres |
| Ya tenía | Docker con Compose, git, curl, Tailscale; un MySQL propio (3306) y Adminer (8080), que no se tocaron |
| Puertos usados por la plataforma | 9443 y 9080 (Nginx), 3307 y 6380 (MySQL y Redis, solo locales): estaban libres |

### Pasos

1. **Código listo en GitHub** (`master`), con el script y esta guía. El script se probó antes de punta a punta en un Debian 12 desechable.
2. **Acceso por SSH** a través de Tailscale. Se creó una llave en la computadora de desarrollo y se agregó al servidor, para no escribir la contraseña en cada conexión:

   ```powershell
   ssh-keygen -t ed25519                     # en la computadora de desarrollo
   type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh <usuario>@<servidor> "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys"
   ```

3. **Revisión del servidor** sin cambiar nada: sistema, memoria, swap, disco, herramientas, contenedores, puertos y estado de Tailscale (comandos de la [sección 3](#3-requisitos)).
4. **Instalación:**

   ```bash
   sudo git clone -b master https://github.com/Oscar-X11/plataformaUach.git /opt/plataforma-uach
   cd /opt/plataforma-uach && sudo bash scripts/instalar-servidor.sh
   ```

   Compiló, aplicó las migraciones, cargó el catálogo y creó `ADMIN`. Como Funnel aún no estaba permitido, terminó con «AÚN NO ESTÁ PUBLICADA». Se comprobó por la red de Tailscale (`https://<IP de Tailscale>:9443`): los 5 contenedores sanos y el inicio de sesión de `ADMIN`.
5. **HTTPS en Tailscale:** la cuenta administradora activó MagicDNS y «Enable HTTPS» en la consola (DNS).
6. **Funnel:** `tailscale funnel` dio el enlace para habilitarlo, y la cuenta administradora lo abrió y pulsó **Enable** ([paso 1, forma fácil](#42-permitir-funnel)).
7. **Publicación:** se volvió a correr el instalador. Conservó `.env` y los datos, recompiló y publicó: «Funnel started and running in the background».
8. **Prueba desde fuera de Tailscale** (DNS público, [paso 4](#7-paso-4-comprobar)): páginas con HTTP 200, certificado válido y la API respondiendo.

### Lo que salió en el camino

| Qué pasó | Cómo se resolvió |
| --- | --- |
| El seed fallaba dentro de Docker (faltaba `tsconfig.json` en la imagen) | Se corrigió el `Dockerfile` antes de instalar (se detectó en la prueba en el Debian desechable) |
| La rama por omisión en GitHub es `main`, con solo el commit inicial | Se clona con `-b master` |
| `git log` sin `sudo` en `/opt/plataforma-uach` dio «posesión dudosa» | Usar `sudo` para git en esa carpeta |
| Sin Funnel permitido, `tailscale funnel` se queda esperando | El script ahora revisa antes y, si falta, instala y avisa |

### Pendientes

- Cambiar la contraseña de `ADMIN` desde la plataforma y la de la cuenta del servidor (`passwd`).
- Probar desde un celular con datos móviles.
- Importar alumnos y docentes de prueba: la base del servidor empieza solo con `ADMIN`.
- Respaldos automáticos ([sección 9](#9-operación-diaria)), cuando deje de ser demostración.
