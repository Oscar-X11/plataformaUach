# Cómo actualizar la plataforma — Plataforma UACH

Guía para llevar un cambio desde la computadora de desarrollo hasta el servidor, donde la plataforma está publicada en **https://sistemas.tailee641f.ts.net**.

La instalación inicial está en [`INSTALACION_SERVIDOR.md`](INSTALACION_SERVIDOR.md). Esta guía supone que la plataforma ya está instalada en `/opt/plataforma-uach`.

---

## Índice

1. [Cómo funciona](#1-cómo-funciona)
2. [Antes de empezar (una sola vez)](#2-antes-de-empezar-una-sola-vez)
3. [Paso 1: hacer y probar el cambio](#3-paso-1-hacer-y-probar-el-cambio)
4. [Paso 2: subirlo a GitHub](#4-paso-2-subirlo-a-github)
5. [Paso 3: actualizar el servidor](#5-paso-3-actualizar-el-servidor)
6. [Paso 4: comprobar](#6-paso-4-comprobar)
7. [Cambios en la base de datos](#7-cambios-en-la-base-de-datos)
8. [Si algo sale mal: volver atrás](#8-si-algo-sale-mal-volver-atrás)
9. [Problemas comunes](#9-problemas-comunes)
10. [Lista rápida](#10-lista-rápida)

---

## 1. Cómo funciona

```
Computadora de desarrollo ──git push──> GitHub (rama master) ──git pull──> Servidor
   (haces el cambio y lo pruebas)                                (el script recompila y reinicia)
```

- El servidor **solo** recibe lo que está en la rama `master` de GitHub. Un cambio que no se subió no llega.
- La actualización la hace el mismo script de la instalación: `scripts/instalar-servidor.sh`.
- **No borra datos:** se conservan usuarios, clases, entregas, archivos subidos, contraseñas y configuración (`.env`).
- Tarda de **3 a 10 minutos**, casi todo en recompilar. La web deja de responder solo unos segundos, al reiniciar.

---

## 2. Antes de empezar (una sola vez)

### Acceso al servidor por SSH

El servidor está en la red de Tailscale, así que la computadora de desarrollo debe tener **Tailscale conectado**.

Para no escribir la contraseña en cada conexión, conviene usar una llave SSH. En PowerShell:

```powershell
# 1. Crear la llave (si no existe ya C:\Users\<tú>\.ssh\id_ed25519)
ssh-keygen -t ed25519

# 2. Instalarla en el servidor (pide la contraseña una sola vez)
type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh <usuario>@<servidor> "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys"

# 3. Probar: debe entrar sin pedir contraseña
ssh <usuario>@<servidor> "echo conectado"
```

`<usuario>` y `<servidor>` son la cuenta y la dirección de Tailscale del servidor (no se anotan aquí porque el repositorio es público).

> La llave evita la contraseña de **SSH**, pero `sudo` en el servidor la sigue pidiendo. Es normal.

---

## 3. Paso 1: hacer y probar el cambio

En la computadora de desarrollo:

1. Haz el cambio.
2. Pruébalo con la base local (Docker Desktop abierto):

   ```bash
   npm run dev:backend      # terminal 1
   npm run dev:frontend     # terminal 2
   ```

   Abre http://localhost:3000 y recorre lo que cambiaste.

3. Si tocaste el backend, corre las pruebas:

   ```bash
   npm --workspace=backend test              # unitarias
   npm --workspace=backend run test:e2e      # de punta a punta (base de pruebas)
   ```

4. Revisa que compile sin errores de tipos:

   ```bash
   cd backend && npx tsc --noEmit -p tsconfig.json
   cd ../frontend && npx tsc --noEmit
   ```

> Si el cambio modifica `schema.prisma` (tablas o columnas), lee antes la [sección 7](#7-cambios-en-la-base-de-datos).

---

## 4. Paso 2: subirlo a GitHub

```bash
git status                          # qué archivos cambiaron
git add <archivo1> <archivo2> ...   # solo los del cambio
git diff --cached --name-only       # REVISAR la lista antes de seguir
git commit -m "Qué cambió, en una línea"
git push origin master
```

**Revisa siempre la lista de `git diff --cached --name-only`.** El repositorio es **público** y WebStorm agrega solo los archivos nuevos que creas. Nunca deben aparecer:

| No subir | Por qué |
| --- | --- |
| `.env` | Contraseñas y secretos |
| Excel (`*.xlsx`, `*.xls`) | Datos reales de alumnos o docentes |
| `capturas/` | Pueden mostrar IPs, usuarios o datos |
| `storage/` | Archivos que suben los usuarios |

`.gitignore` ya ignora todo eso, pero si un archivo aparece en la lista, sácalo antes del commit:

```bash
git restore --staged <archivo>
```

---

## 5. Paso 3: actualizar el servidor

Elige una de las dos formas.

### Opción A: desde la computadora de desarrollo (recomendada)

En PowerShell, sin entrar al servidor:

```powershell
ssh -t <usuario>@<servidor> "cd /opt/plataforma-uach && sudo bash scripts/instalar-servidor.sh"
```

- `-t` abre una terminal para que `sudo` pueda pedir la contraseña.
- Escribe la contraseña de la cuenta del servidor cuando la pida (no se ve al escribirla).

### Opción B: entrando al servidor

```bash
ssh <usuario>@<servidor>
cd /opt/plataforma-uach
sudo bash scripts/instalar-servidor.sh
```

### Lo que vas a ver

```
==> Descargando la última versión del código
==> Revisando requisitos
Se conserva el .env existente (contraseñas y puertos de la instalación anterior).
==> Compilando el backend (unos minutos)
==> Compilando el frontend (unos minutos)
==> Arrancando MySQL y Redis
==> Aplicando migraciones
==> Arrancando la plataforma
==> Publicando con Tailscale Funnel en https://sistemas.tailee641f.ts.net
==> Comprobando que responda

────────────────────────────────────────────────────────
 Plataforma UACH en marcha
 Dirección:       https://sistemas.tailee641f.ts.net
...
```

Lo importante es la línea **«Se conserva el .env existente»** (no se regeneran contraseñas) y el final **«Plataforma UACH en marcha»**. En una actualización **no** aparece la contraseña de `ADMIN`: eso solo sale la primera vez.

---

## 6. Paso 4: comprobar

1. **Que el servidor tenga la versión nueva** (debe coincidir con tu último commit):

   ```bash
   ssh <usuario>@<servidor> "sudo git -C /opt/plataforma-uach log --oneline -1"
   ```

2. **Que los servicios estén sanos:**

   ```bash
   ssh <usuario>@<servidor> "cd /opt/plataforma-uach && docker compose ps"
   ```

   Deben aparecer los 5 (`uach_mysql`, `uach_redis`, `uach_backend`, `uach_frontend`, `uach_nginx`) en «Up», y el backend, MySQL y Redis en «healthy».

3. **Que funcione desde fuera:** abre https://sistemas.tailee641f.ts.net en un celular **con datos móviles** (sin Wi-Fi) y revisa lo que cambiaste.

> Desde una computadora con Tailscale, la dirección `.ts.net` va por la red privada y no prueba la entrada pública. Para probarla desde ahí, ver «Paso 4: comprobar» en [`INSTALACION_SERVIDOR.md`](INSTALACION_SERVIDOR.md).

---

## 7. Cambios en la base de datos

Si el cambio agrega o modifica tablas o columnas (`backend/prisma/schema.prisma`):

### En la computadora de desarrollo

1. **Detén el backend de desarrollo** (libera el puerto 4000). En Windows, si sigue corriendo, bloquea el motor de Prisma y falla con `EPERM`.
2. **Crea la migración.** `prisma migrate dev` no funciona en este proyecto (el usuario de MySQL no puede crear la base temporal «shadow»), así que el SQL se genera comparando tu base local con el esquema nuevo:

   ```bash
   cd backend
   mkdir prisma/migrations/AAAAMMDDHHMMSS_descripcion
   node --env-file-if-exists=../.env ../node_modules/prisma/build/index.js migrate diff \
     --from-schema-datasource prisma/schema.prisma --to-schema-datamodel prisma/schema.prisma --script \
     > prisma/migrations/AAAAMMDDHHMMSS_descripcion/migration.sql
   ```

   Revisa el SQL generado. Si una columna nueva es obligatoria en una tabla que ya tiene datos, escríbelo a mano: agregarla como opcional, rellenarla y después volverla obligatoria.

3. **Aplícala en local y regenera el cliente:**

   ```bash
   npm run prisma:deploy
   npx prisma generate
   ```

4. Prueba y sube a GitHub la carpeta nueva de `prisma/migrations/` junto con el resto del cambio.

### En el servidor

El script aplica las migraciones nuevas solo (`prisma migrate deploy`). Pero una migración **no se puede deshacer** con el script, así que **antes de actualizar, respalda la base**:

```bash
ssh <usuario>@<servidor>
cd /opt/plataforma-uach
sudo docker compose exec -T mysql sh -c 'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction "$MYSQL_DATABASE"' \
  | gzip > ~/respaldo-antes-de-actualizar-$(date +%F).sql.gz
ls -lh ~/respaldo-antes-de-actualizar-*.sql.gz      # debe pesar más de unos KB
```

Después actualiza normalmente ([paso 3](#5-paso-3-actualizar-el-servidor)).

> Cuando la plataforma deje la demostración, los respaldos automáticos (`scripts/respaldo.sh`) sustituyen este respaldo manual.

---

## 8. Si algo sale mal: volver atrás

### El cambio no rompió la base de datos (lo más común)

Se deshace el commit en GitHub y se vuelve a actualizar:

```bash
# En la computadora de desarrollo
git log --oneline -5                 # identifica el commit que falló
git revert <commit>                  # crea un commit que lo deshace
git push origin master
```

```powershell
ssh -t <usuario>@<servidor> "cd /opt/plataforma-uach && sudo bash scripts/instalar-servidor.sh"
```

`git revert` no borra historia: agrega un commit nuevo que deshace el anterior. No uses `git push --force` para esto.

### El cambio incluía una migración

1. Deshaz el commit como arriba (el código vuelve atrás, pero la base no).
2. Restaura el respaldo que hiciste en la [sección 7](#7-cambios-en-la-base-de-datos):

   ```bash
   ssh <usuario>@<servidor>
   cd /opt/plataforma-uach
   sudo docker compose stop backend frontend
   gunzip -c ~/respaldo-antes-de-actualizar-AAAA-MM-DD.sql.gz \
     | sudo docker compose exec -T mysql sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE"'
   sudo docker compose start backend frontend
   ```

3. Lo que se haya guardado entre el respaldo y la restauración se pierde. Por eso conviene actualizar cuando nadie esté usando la plataforma.

### La web no responde y no sabes por qué

Manda la salida de:

```bash
cd /opt/plataforma-uach
docker compose ps
docker compose logs --tail=80 backend frontend nginx
```

---

## 9. Problemas comunes

| Mensaje o síntoma | Causa | Qué hacer |
| --- | --- | --- |
| `Permission denied (publickey,password)` | La llave no está instalada o Tailscale está desconectado | Revisa `tailscale status` y la [sección 2](#2-antes-de-empezar-una-sola-vez) |
| `ssh: connect to host ... timed out` | Tailscale desconectado en tu computadora o el servidor apagado | Conecta Tailscale; si sigue, avisa al dueño del servidor |
| `sudo: a terminal is required` | Faltó `-t` en el comando `ssh` | Usa `ssh -t ...` |
| `Not possible to fast-forward` | Alguien editó archivos directamente en el servidor | `sudo git -C /opt/plataforma-uach status`, y descartar esos cambios (nunca borrar `.env` ni `storage/`) |
| `fatal: detected dubious ownership` / «posesión dudosa» | Se corrió git sin `sudo` en `/opt/plataforma-uach` | Usa `sudo git ...` |
| El servidor no trae el cambio | No se hizo `push` a `master`, o se subió a otra rama | `git log origin/master --oneline -3` en tu computadora |
| La compilación se corta con `Killed` | Falta memoria | `free -h` en el servidor; vuelve a intentar |
| Error 502 justo después de actualizar | El backend o el frontend aún arrancan | Espera 30 segundos |
| El navegador muestra la versión anterior | Caché del navegador | Recarga con `Ctrl+F5` |

Más problemas, en la sección 11 de [`INSTALACION_SERVIDOR.md`](INSTALACION_SERVIDOR.md).

---

## 10. Lista rápida

Para un cambio normal, sin base de datos:

- [ ] Cambio hecho y probado en local
- [ ] Pruebas y tipos sin errores (si tocaste el backend)
- [ ] `git diff --cached --name-only` revisado: sin `.env`, Excel, capturas ni `storage/`
- [ ] `git commit` y `git push origin master`
- [ ] `ssh -t <usuario>@<servidor> "cd /opt/plataforma-uach && sudo bash scripts/instalar-servidor.sh"`
- [ ] Termina con «Plataforma UACH en marcha»
- [ ] El servidor tiene el último commit (`sudo git -C /opt/plataforma-uach log --oneline -1`)
- [ ] Probado desde un celular con datos móviles

Con cambios en la base de datos, además:

- [ ] Migración creada con `migrate diff` y probada en local
- [ ] **Respaldo de la base del servidor antes de actualizar**

### Recomendaciones

- **No actualices justo antes de una presentación.** Si algo sale mal no hay tiempo de arreglarlo: actualiza al menos un día antes y prueba.
- **Actualiza cuando nadie esté usando la plataforma.**
- **No edites archivos directamente en el servidor:** todo cambio pasa por GitHub; si no, la siguiente actualización falla.
- **Anota cada actualización** en [`BITACORA.md`](BITACORA.md).
