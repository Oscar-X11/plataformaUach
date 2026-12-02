# Plataforma UACH

Plataforma académica de la Universidad de los Altos de Chiapas, tipo Classroom/Moodle. Docentes y alumnos comparten clases, avisos, material, tareas, cuestionarios, entregas y calificaciones; la administración gestiona cuentas, carreras, periodos y reportes.

Monorepo con npm workspaces:

| Workspace | Tecnología |
| --- | --- |
| `backend/` | NestJS 12, Prisma 6, MySQL 8.4 |
| `frontend/` | Next.js 14 (App Router), Tailwind CSS |
| Infraestructura | Docker Compose, Nginx, Redis |

Documentación:

- [`docs/AVANCE.md`](docs/AVANCE.md): estado por fases, decisiones de alcance y **lo que falta**.
- [`docs/BITACORA.md`](docs/BITACORA.md): historial día por día.
- [`docs/ANALISIS_VENTANAS_Y_PROPUESTA.md`](docs/ANALISIS_VENTANAS_Y_PROPUESTA.md): análisis inicial (2026-11-18), conservado como referencia histórica.
- [`frontend/DESIGN.md`](frontend/DESIGN.md) y [`frontend/PRODUCT.md`](frontend/PRODUCT.md): sistema visual y contexto de producto.

## Estado actual

| Fase | Descripción | Estado |
| --- | --- | --- |
| Fase 0 | Bases: seguridad, sesión, layouts, infraestructura | ✅ Completada |
| Fase 1 | MVP tipo Classroom (clases, tareas, entregas, calificaciones, tablón, notificaciones, perfil) | ✅ Completa y probada con la base de datos real |
| Fase 2 | Valor institucional (calendario, material, repositorio, grupos de estudio, reportes, carreras y periodos) | ✅ Completa y probada con la base de datos real |
| Fase 3 | Evaluación y seguimiento (cuestionarios, rúbricas, libro con pesos y final, progreso, acceso condicional, bitácora) | ✅ Completa y probada |
| Fase 4 | Herramientas complementarias | 🔄 Hecho: reutilizar clase, seguimiento, búsqueda global, app instalable, ayuda y aviso de privacidad. Falta lo listado en `AVANCE.md` |

**Siguiente paso:** instalar en el servidor Debian (4 GB) y cargar los datos oficiales. La lista completa está en [`docs/AVANCE.md` › Lo que falta](docs/AVANCE.md#lo-que-falta).

> Base de datos local: MySQL 8.4 en Docker (`docker compose up -d mysql redis`, puerto del host en `MYSQL_HOST_PORT`, 3307 en desarrollo). Se crea con `npm run prisma:deploy` y `npm run prisma:seed`. Las tablas y columnas están en español (`@@map`/`@map` en `schema.prisma`); el código usa los nombres de los modelos en inglés.

## Funciones principales

| Para | Qué puede hacer |
| --- | --- |
| Alumnos | Unirse a clases con código, ver avisos y material, entregar tareas con archivos, responder cuestionarios y encuestas, ver su progreso, calificaciones y calificación final, calendario, repositorio y grupos de estudio. |
| Docentes | Crear clases por carrera y cuatrimestre/semestre, publicar avisos y material, crear tareas con rúbrica y condiciones de acceso, cuestionarios con calificación automática, calificar, ajustar pesos, seguir el avance (alumnos en riesgo, entregas duplicadas) y reutilizar una clase en otro periodo. |
| Administración | Importar alumnos y docentes desde Excel, dar de alta al personal, restablecer contraseñas, gestionar niveles, carreras, materias (con su calificación aprobatoria), periodos y clases; reportes y bitácora de actividad. |
| Todos | Búsqueda global (Ctrl+K), notificaciones, perfil con foto, centro de ayuda, aviso de privacidad e instalación como app en el celular. |

Reglas académicas: licenciaturas e ingenierías son **cuatrimestrales** y aprueban con **7**; la preparatoria es **semestral** y aprueba con **6** (editable en Carreras). La final es el promedio ponderado de tareas y cuestionarios (60/40 por omisión, cambiable por clase). Con el periodo cerrado, las calificaciones quedan bloqueadas.

## Backend

| Método | Ruta | Acceso | Descripción |
| --- | --- | --- | --- |
| GET | `/health` | Público | Estado de MySQL y `storage/` (200 o 503) |
| POST | `/auth/login` | Público (5/min) | Inicio de sesión; crea la cookie `uach_session` |
| POST | `/auth/logout` | Público | Borra la cookie de sesión |
| GET | `/auth/me` | Autenticado | Usuario actual |
| POST | `/auth/change-password` | Autenticado (5/min) | Cambia la contraseña propia (también la temporal) |
| GET | `/academic/faculties` · `/academic/subjects` | Autenticado / docente, admin | Niveles con sus carreras; materias (para crear clases) |
| GET · POST · PATCH · DELETE | `/academic/terms[/:id]` | Lectura: autenticado; resto: admin | Periodos: alta, actual, cerrar y reabrir |
| GET · POST · PUT · DELETE | `/academic/catalog` · `/faculties` · `/careers` · `/subjects` | Administrador | Niveles (con `passingGrade`), carreras y materias |
| GET · POST | `/courses` | Autenticado / docente | Clases propias (o todas, admin); crear clase con código de invitación |
| POST | `/courses/join` | Alumno (10/min) | Se une con el código de invitación |
| GET | `/courses/:id` · `/courses/:id/people` | Miembro de la clase | Detalle; docente y alumnos (los alumnos no ven matrículas ajenas) |
| PATCH | `/courses/:id/description` · `/meeting` | Docente de la clase, admin | Descripción y aula |
| POST | `/courses/:id/invitation` | Docente de la clase, admin | Código nuevo (el anterior deja de servir) |
| POST | `/courses/:id/copy` | Docente de la clase, admin | **Reutilizar clase** en otro periodo (sin alumnos) |
| DELETE | `/courses/:id/students/:studentId` | Docente de la clase, admin | Quita a un alumno |
| GET · POST | `/courses/:id/assignments` | Miembro / docente | Tareas (el alumno recibe `availability`); crear con `availableFrom`, `requiresKind` y `requiresId` |
| GET · PATCH · DELETE | `/assignments/:id` | Miembro / docente | Detalle con rúbrica y entrega propia; editar; borrar |
| PUT | `/assignments/:id/rubric` | Docente | Reemplaza la rúbrica (lista vacía la quita; no cambia si ya se calificó con ella) |
| POST · DELETE | `/assignments/:id/submission/files[/:fileId]` | Alumno inscrito | Adjuntar (multipart `files`) o quitar archivos |
| POST | `/assignments/:id/submission/turn-in` · `/unsubmit` | Alumno inscrito | Entregar o anular la entrega |
| GET | `/assignments/:id/submissions` | Docente, admin | Entregas de todos los inscritos, con `duplicateWith` (mismo archivo) |
| PATCH | `/assignments/:id/submissions/:studentId` | Docente, admin | Calificar (`grade` o `rubric`), comentar y devolver (`return: true`) |
| GET | `/classwork/overview` | Alumno, docente | Mis tareas (alumno) o entregas por calificar (docente) |
| GET | `/courses/:id/grades` · `/grades/export` | Miembro / docente | Libro con tareas, cuestionarios, pesos, final y situación; CSV |
| PATCH | `/courses/:id/weights` | Docente, admin | Pesos de tareas y cuestionarios (suman 100) |
| GET | `/courses/:id/progress` | Alumno | Su progreso y calificación final |
| GET | `/courses/:id/tracking` | Docente, admin | Progreso por alumno y alumnos en riesgo |
| POST | `/materials/:id/view` | Alumno | Registra que abrió un material (cuenta para el progreso) |
| GET · POST | `/courses/:id/quizzes` | Miembro / docente | Cuestionarios y encuestas; crear (borrador, con requisito opcional) |
| GET · PATCH · DELETE | `/quizzes/:id` | Miembro / docente | Ver (el alumno sin respuestas correctas), editar, borrar |
| POST | `/quizzes/:id/publish` | Docente | Publicar u ocultar (avisa a los alumnos la primera vez) |
| POST · PUT · POST | `/quizzes/:id/start` · `/answers` · `/submit` | Alumno | Empezar, guardado automático y envío (un intento) |
| GET | `/quizzes/:id/results` · `/results/export` · `/attempts/:attemptId` | Docente | Resumen, CSV y respuestas de un alumno |
| PATCH | `/quiz-answers/:id` | Docente | Calificar a mano una respuesta |
| GET · POST | `/courses/:id/posts` | Miembro / docente | Tablón; publicar aviso |
| DELETE | `/posts/:id` · `/comments/:id` | Autor o docente | Borrar aviso o comentario |
| POST | `/posts/:id/comments` | Miembro de la clase | Comentar |
| GET · POST | `/courses/:id/materials` | Miembro / docente | Material; publicar archivo (multipart `file`) o enlace (`url`) |
| DELETE | `/materials/:id` | Docente | Borrar material |
| POST · PATCH · DELETE | `/courses/:id/topics` · `/topics/:id` | Docente | Temas o unidades |
| GET | `/notifications` | Autenticado | Últimas 50 y número sin leer |
| POST | `/notifications/read-all` · `/notifications/:id/read` | Autenticado | Marcar como leídas |
| GET · POST · DELETE | `/profile` · `/profile/avatar` | Autenticado | Perfil y foto (multipart `file`) |
| GET · POST | `/users` | Administrador | Buscar usuarios; alta de personal con contraseña temporal |
| POST | `/users/import-students` | Administrador | Importar alumnos desde Excel (`dryRun: true` = vista previa; hasta 100 por petición) |
| POST | `/users/import-teachers` | Administrador | Importar docentes desde Excel (`numero_empleado, nombre, ap_pat, ap_mat`; igual que los alumnos, sin carrera) |
| PATCH | `/users/career` · `/users/:id/status` | Administrador | Carrera en bloque; activar, desactivar o egresar |
| POST | `/users/:id/reset-password` | Administrador | Contraseña temporal |
| GET | `/dashboard/student` · `/teacher` · `/admin` | Según el rol | Pantalla de inicio (sin actividades bloqueadas para el alumno) |
| GET | `/calendar?from=ISO&to=ISO` | Autenticado | Tareas y cuestionarios con fecha en el rango (máx. 62 días) |
| GET | `/search?q=` | Autenticado (60/min) | Búsqueda global: clases, tareas, cuestionarios, material; usuarios para admin |
| GET | `/activity` | Administrador | Bitácora completa (`page`, `action`, `search`) |
| GET | `/courses/:id/activity` | Docente, admin | Bitácora de la clase |
| GET | `/repository` · `/repository/mine` · `/repository/pending` | Autenticado / admin | Recursos aprobados, mis aportes, por revisar |
| POST · PATCH · DELETE | `/repository` · `/repository/:id/review` · `/repository/:id` | Autenticado / admin / autor | Subir, moderar y borrar recursos |
| GET · POST · DELETE | `/study-groups[/:id]` | Autenticado / creador o admin | Buscar, crear, ver y borrar grupos de estudio |
| POST | `/study-groups/:id/join` · `/leave` | Autenticado | Unirse (respeta el cupo) o salir |
| GET | `/reports/courses[?term=]` · `/export` | Administrador | Desempeño por clase; CSV |
| GET | `/files/<área>/<ruta>` | Autenticado | Descarga de archivos de `storage/` con permisos |

Cuentas y acceso:

- Se inicia sesión con **matrícula** (alumnos) o **número de empleado** (docentes y administradores). No hay correo: la universidad no da correo a los alumnos.
- **No hay registro abierto:** las cuentas de alumnos se crean al importar el Excel oficial; las del personal, desde la administración.
- Contraseña olvidada: un administrador la restablece; con la temporal, el usuario solo puede entrar a `/cambiar-contrasena` (el backend responde 403 al resto).

Seguridad:

- Sesión por cookie `httpOnly` + `SameSite=Lax` (o `Authorization: Bearer`). Sesión deslizante: cada token dura 8 h y se renueva mientras hay actividad, con límite absoluto `SESSION_MAX_DAYS`.
- Cada token lleva la versión de sesión del usuario: desactivar la cuenta o cambiar o restablecer la contraseña cierra las demás sesiones al instante.
- Configuración validada al arrancar (`src/config/env.validation.ts`): no inicia sin `JWT_SECRET` de 32+ caracteres.
- Guards globales en orden: límite de peticiones → JWT → roles.
- Pertenencia a la clase: `CourseAccessService` valida docente, alumno inscrito o admin; si no, 404 para no revelar qué clases existen.
- Acceso condicional: `AvailabilityService` decide qué puede abrir el alumno (fecha y actividad requerida) y rechaza ciclos de requisitos.
- CORS restringido a `CORS_ORIGINS`.
- Archivos privados: Nginx no expone `storage/`; el backend valida sesión y permisos y responde con `X-Accel-Redirect`.
  - `submissions/`: el alumno dueño, el docente de la clase o un admin.
  - `classroom-drive/`: material, solo para el docente y los alumnos inscritos.
  - `repository/`: lo aprobado lo ve cualquiera; lo pendiente o rechazado, solo su autor.
  - `avatars/`: cualquier usuario autenticado.
  - Las subidas se validan por extensión **y** por contenido, con límite de tamaño, y se guardan con nombre aleatorio y su `sha256`.
- Bitácora de actividad (`ActivityService`): quién hizo qué y cuándo; se purga sola a los 180 días.

## Frontend

- Protección de rutas por rol en `src/middleware.ts` (experiencia de usuario; la autorización real está en el backend).
- Layouts por grupo: `(auth)`, `(cuenta)`, `(dashboard)`, `(admin)` e `(info)` (páginas públicas).
- Navegación según el rol (`src/lib/navigation.ts`), búsqueda global en la barra superior (`GlobalSearch`, Ctrl+K o `/`).
- Cliente HTTP (`src/lib/api.ts`) y sesión del lado del servidor (`src/lib/server-session.ts`).
- App instalable: `src/app/manifest.ts` e íconos en `public/icons/` (se generan con `node frontend/scripts/generate-icons.mjs`). No funciona sin conexión.

| Grupo | Rutas |
| --- | --- |
| `(auth)` | `/login`, `/registro` (primer acceso; no hay registro abierto), `/recuperar-contrasena` |
| `(cuenta)` | `/cambiar-contrasena` |
| `(dashboard)` | `/dashboard`, `/cursos`, `/cursos/[cursoId]` (tablón), `…/tareas`, `…/tareas/[tareaId]`, `…/cuestionarios` (y `nuevo`, `[cuestionarioId]`, `respuestas`), `…/personas`, `…/calificaciones`, `…/recursos`, `…/seguimiento` (docente), `/entregas`, `/calendario`, `/repositorio`, `/grupos-estudio`, `/grupos-estudio/[grupoId]`, `/notificaciones`, `/perfil` |
| `(admin)` | `/administracion`, `/administracion/usuarios`, `/cursos`, `/carreras`, `/periodos`, `/reportes`, `/bitacora` |
| `(info)` | `/ayuda`, `/privacidad` (con o sin sesión) |

| Rol | Página de inicio |
| --- | --- |
| Alumno / Docente | `/dashboard` |
| Administrador | `/administracion` |

## Requisitos

- Node.js **22.12 o superior**.
- MySQL 8 (local o mediante Docker).
- Docker Desktop (recomendado en desarrollo para MySQL y Redis).

## Puesta en marcha (desarrollo local)

```bash
# 1. Dependencias
npm install

# 2. Variables de entorno
cp .env.example .env        # y reemplaza todos los valores <...>

# 3. Base de datos (con Docker Desktop abierto)
docker compose up -d mysql redis
npm run prisma:generate
npm run prisma:deploy       # aplica las migraciones
npm run prisma:seed         # catálogo de la UACH, periodos actuales y administrador inicial

# 4. En terminales separadas (las dos se quedan corriendo)
npm run dev:backend         # http://localhost:4000
npm run dev:frontend        # http://localhost:3000
```

En desarrollo, Next.js reenvía `/api/*` al backend (`API_INTERNAL_URL`), así que la plataforma se usa desde `http://localhost:3000`.

Los días siguientes basta con abrir Docker Desktop (los contenedores arrancan solos) y correr `npm run dev:backend` y `npm run dev:frontend`. Antes de lanzar el frontend, revisa que no haya otro `next dev` en el puerto 3000: dos instancias corrompen `.next`.

### Sin base de datos (backend simulado)

```bash
npm install
npm run dev:demo            # backend simulado + frontend en http://localhost:3000
```

| Rol | Usuario | Contraseña |
| --- | --- | --- |
| Alumna | `A2023-0148` | `alumno123` |
| Docente | `D1001` | `docente123` |
| Administrador | `ADMIN` | `admin123` |
| Alumno con contraseña temporal | `A2023-0200` | `temp-1234` |

El backend simulado cubre las fases 1 y 2; las funciones de las fases 3 y 4 necesitan el backend real.

> El seed carga el catálogo real de la UACH (licenciaturas, ingenierías y la preparatoria con sus áreas). Las **materias** de cada carrera aún no se han capturado.

## Con Docker

```bash
cp .env.example .env        # completa los valores
npm run docker:build        # compila backend y luego frontend (no a la vez)
npm run docker:up           # arranca los servicios sin recompilar
docker compose exec backend npx prisma migrate deploy
docker compose exec backend npx prisma db seed
```

La plataforma queda en `https://localhost` (puertos `NGINX_HTTPS_PORT` y `NGINX_PORT`, que solo redirige a HTTPS). MySQL y Redis solo escuchan en `127.0.0.1`. Compose está ajustado a un servidor de 4 GB (límites de memoria, MySQL afinado).

### HTTPS (obligatorio con Docker)

Con Docker la plataforma solo se sirve por HTTPS: la cookie de sesión va marcada `Secure` (`COOKIE_SECURE=true`) y el backend **no arranca** en producción sin ella. Nginx espera los certificados en `nginx/certs/` (la carpeta no se versiona):

- `nginx/certs/fullchain.pem`: certificado con la cadena intermedia.
- `nginx/certs/privkey.pem`: llave privada (permisos `600`).

En el servidor, con un dominio público, se pueden obtener con Let's Encrypt (`certbot certonly --webroot -w nginx/certbot -d <dominio>`; Nginx ya sirve `/.well-known/acme-challenge/` por el puerto 80) y copiarlos o enlazarlos a `nginx/certs/`. Si la universidad entrega su propio certificado, se colocan los dos archivos con esos nombres.

Para probar Docker en tu equipo basta un certificado autofirmado (el navegador mostrará una advertencia):

```bash
mkdir -p nginx/certs
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=localhost" \
  -keyout nginx/certs/privkey.pem -out nginx/certs/fullchain.pem
```

### Servidor con Tailscale Funnel (instalación en un paso)

Guía detallada para el administrador del servidor: [`docs/INSTALACION_SERVIDOR.md`](docs/INSTALACION_SERVIDOR.md). Para llevar cambios al servidor: [`docs/ACTUALIZACIONES.md`](docs/ACTUALIZACIONES.md).

`scripts/instalar-servidor.sh` instala o actualiza la plataforma en un servidor Debian con Docker y la publica en internet con **Tailscale Funnel** (`https://<servidor>.<red>.ts.net`, con certificado válido; no hace falta dominio ni abrir puertos). Lo corre el administrador del servidor:

```bash
sudo git clone -b master https://github.com/Oscar-X11/plataformaUach.git /opt/plataforma-uach
cd /opt/plataforma-uach && sudo bash scripts/instalar-servidor.sh
```

- Crea `.env` con contraseñas aleatorias, un certificado autofirmado para Nginx (Funnel da el válido al público), compila de uno en uno, aplica migraciones, carga el seed la primera vez y activa Funnel. Al final imprime la dirección y la contraseña del usuario `ADMIN`.
- Levanta su propio MySQL; no toca otros contenedores. Puertos del host por omisión: Nginx `9443`/`9080`, MySQL `3307` y Redis `6380` (solo en `127.0.0.1`); se cambian con variables (ver el encabezado del script).
- Sin swap y con menos de 6 GB de RAM se detiene; `--crear-swap` crea `/swapfile` de 4 GB. `--sin-funnel` omite Funnel.
- Funnel debe estar permitido en la red de Tailscale (`nodeAttrs` con `funnel`); si no, el comando muestra un enlace para habilitarlo.
- Para actualizar se corre el mismo comando: descarga el código, recompila y aplica migraciones sin borrar datos.

### Servidor Debian: swap (antes de instalar)

En marcha, los servicios suman como máximo unos 2.3 GB (`mem_limit` en `docker-compose.yml`). El riesgo está en **compilar las imágenes**: el build de Next.js puede usar 1.5–2 GB durante unos minutos, sin límite, y en un servidor de 4 GB sin swap el sistema lo mata por falta de memoria. Con swap, el build se vuelve más lento pero termina.

Se crea una sola vez, como `root` (o con `sudo`):

```bash
# 1. Archivo de swap de 4 GB (sobra disco: el servidor tiene 256 GB)
fallocate -l 4G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile

# 2. Que se active en cada arranque
echo '/swapfile none swap sw 0 0' >> /etc/fstab

# 3. Usar swap solo como respaldo, no para el trabajo normal
cat > /etc/sysctl.d/99-swap.conf <<'EOF'
vm.swappiness=10
vm.vfs_cache_pressure=50
EOF
sysctl --system
```

Comprobar:

```bash
swapon --show     # /swapfile  file  4G ...
free -h           # la fila «Swap» muestra 4.0Gi
```

- Si `fallocate` falla («Operation not supported»), créalo con `dd if=/dev/zero of=/swapfile bs=1M count=4096 status=progress` y sigue desde `chmod`.
- `npm run docker:build` compila las imágenes de una en una (primero el backend, luego el frontend) para no juntar los dos builds. `npm run docker:up` solo arranca los servicios, sin recompilar. Tras cada actualización del código: `docker:build` y luego `docker:up`.
- Ya en marcha, revisa el consumo con `docker stats` y `free -h`. Si la swap se usa de forma constante con la plataforma funcionando (no solo al compilar), falta RAM o algún servicio necesita revisión.

### Servidor Debian: respaldos automáticos

`scripts/respaldo.sh` guarda cada noche la base de datos (`mysqldump` comprimido, sin detener la plataforma) y una copia de `storage/`. Los archivos que no cambiaron desde el respaldo anterior se guardan como enlaces duros, así que cada respaldo diario ocupa solo lo nuevo. Conserva los últimos 14 respaldos diarios y el primero de cada mes durante 12 meses. Lo que se borra con «Liberar espacio» en Periodos sigue en los respaldos mensuales hasta un año.

**El destino debe estar en otro disco** (el script se niega a respaldar en el mismo disco que `storage/`). Una vez, como `root`:

```bash
apt install rsync
mkdir -p /mnt/respaldos/uach        # punto de montaje del disco de respaldos
# Probar a mano (toma segundos con pocos datos):
RESPALDOS_DIR=/mnt/respaldos/uach bash /ruta/Plataforma_UACH/scripts/respaldo.sh
```

Programarlo con `crontab -e` (todos los días a las 3:00, con su registro):

```cron
0 3 * * * RESPALDOS_DIR=/mnt/respaldos/uach bash /ruta/Plataforma_UACH/scripts/respaldo.sh >> /var/log/uach-respaldo.log 2>&1
```

Cada respaldo queda en `/mnt/respaldos/uach/AAAA-MM-DD_HHMMSS/` (`base.sql.gz`, `storage/` e `INFO.txt` con fecha, commit, tamaños y la huella sha256 del volcado). `ultimo` apunta al más reciente y `ULTIMO_OK` guarda la fecha del último respaldo correcto: si esa fecha se queda atrás, revisa `/var/log/uach-respaldo.log`. Variables opcionales: `CONSERVAR_DIAS`, `CONSERVAR_MESES`, `MYSQL_CONTAINER` y `STORAGE_DIR`.

**Probar la restauración** (no toca la plataforma; hacerlo tras instalar y luego una vez al mes):

```bash
RESPALDOS_DIR=/mnt/respaldos/uach bash scripts/restaurar.sh --probar
```

Carga el volcado en una base aparte (`uach_platform_prueba_restauracion`), compara tablas, usuarios, cursos, entregas y la última migración con la base actual, lee todos los archivos del respaldo y borra la base de prueba.

**Restaurar de verdad** (reemplaza la base y `storage/`):

```bash
RESPALDOS_DIR=/mnt/respaldos/uach bash scripts/restaurar.sh                    # el más reciente
RESPALDOS_DIR=/mnt/respaldos/uach bash scripts/restaurar.sh 2026-12-01_030000  # uno en concreto
```

Pide escribir `RESTAURAR`, hace antes un respaldo del estado actual, detiene backend y frontend, restaura y los vuelve a arrancar. Si algo falla a medias, la plataforma se queda detenida para no guardar datos encima de una base incompleta. Al restaurar la base se invalidan todas las sesiones (todos vuelven a iniciar sesión), para que no revivan sesiones cerradas después del respaldo. Ojo: también vuelven las contraseñas y el estado de las cuentas de ese momento; si entre el respaldo y la restauración se reseteó una contraseña o se desactivó una cuenta, hay que repetirlo. `--solo-base` o `--solo-archivos` restauran solo una parte. Si el respaldo es de un commit anterior, vuelve a ese commit antes de arrancar (ver `INFO.txt`).

## Variables de entorno

| Variable | Uso |
| --- | --- |
| `DATABASE_URL` | Conexión de Prisma a MySQL |
| `MYSQL_*` | Credenciales con las que Docker crea la base de datos (`MYSQL_HOST_PORT`: puerto en el host) |
| `REDIS_HOST_PORT` | Puerto del host para Redis en Docker (por omisión 6379, solo en `127.0.0.1`) |
| `REDIS_URL` | Conexión a Redis |
| `JWT_SECRET` | Secreto de firma de sesiones (mínimo 32 caracteres aleatorios; se rechaza el marcador de `.env.example`) |
| `JWT_EXPIRES_IN` | Duración de cada token (por ejemplo `8h`); se renueva con la actividad |
| `SESSION_MAX_DAYS` | Límite absoluto de una sesión desde que se inició (por omisión 14) |
| `COOKIE_SECURE` | `true` con HTTPS; obligatorio con `NODE_ENV=production` (Docker ya lo fija) |
| `CORS_ORIGINS` | Orígenes permitidos, separados por coma |
| `TRUST_PROXY_HOPS` | Proxies de confianza delante del backend: `1` solo Nginx (por omisión), `2` con Tailscale Funnel delante |
| `STORAGE_PATH` | Carpeta de archivos (por defecto `../storage` desde `backend/`) |
| `FILES_ACCEL_REDIRECT` | `true` cuando Nginx entrega los archivos |
| `API_INTERNAL_URL` | URL del backend vista por el servidor de Next.js |
| `PORT`, `FRONTEND_PORT`, `BACKEND_PORT`, `NGINX_PORT`, `NGINX_HTTPS_PORT` | Puertos de cada servicio |
| `SEED_ADMIN_*` | Administrador inicial del seed (`SEED_ADMIN_USERNAME` es su número de empleado; contraseña de 12+ caracteres) |
| `OBSERVE_APP_*` | Telemetría opcional de NestJS Observe (sin configurar no envía nada) |

## Scripts

| Comando | Descripción |
| --- | --- |
| `npm run dev:backend` / `dev:frontend` | Desarrollo con recarga automática |
| `npm run dev:demo` | Backend simulado + frontend, sin base de datos |
| `npm run dev:mock` | Solo el backend simulado |
| `npm run build:all` | Compila backend y frontend |
| `npm run prisma:generate` | Genera el cliente de Prisma |
| `npm run prisma:migrate` | Crea/aplica migraciones en desarrollo |
| `npm run prisma:deploy` | Aplica migraciones existentes (producción) |
| `npm run prisma:seed` | Carga catálogo, periodos y administrador inicial |
| `npm run prisma:studio` | Explorador visual de la base de datos |
| `npm --workspace=backend run test` | Pruebas unitarias del backend (131) |
| `npm --workspace=backend run test:e2e` | Pruebas de punta a punta contra la base de pruebas (31, ver abajo) |
| `bash scripts/respaldo.sh` | Respaldo de la base y de `storage/` (ver [respaldos](#servidor-debian-respaldos-automáticos)) |
| `bash scripts/restaurar.sh --probar` | Prueba de restauración sin tocar la plataforma |
| `sudo bash scripts/instalar-servidor.sh` | Instala o actualiza en el servidor y publica con Tailscale Funnel |
| `npm --workspace=backend run lint` / `npm --workspace=frontend run lint` | Análisis estático |
| `node frontend/scripts/generate-icons.mjs` | Regenera los íconos de la app instalable |

### Pruebas e2e

Recorren contra MySQL real: cuentas y sesiones, clases, tareas, cuestionarios, avisos (`flows.e2e-spec.ts`) y rúbricas, condiciones, entregas duplicadas, pesos y final, progreso y riesgo, calificación aprobatoria, reutilizar clase, periodo cerrado, bitácora y búsqueda (`progress.e2e-spec.ts`). **Nunca usan la base de desarrollo:** usan `DATABASE_URL_TEST` o la misma URL con `_test` al final (`uach_platform_test`), y se niegan a correr en una base que no termine en `_test`. Cada ejecución vacía esa base y aplica las migraciones.

Crear la base de pruebas una sola vez (con Docker):

```bash
docker exec uach_mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "CREATE DATABASE IF NOT EXISTS uach_platform_test CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; GRANT ALL PRIVILEGES ON uach_platform_test.* TO \"$MYSQL_USER\"@\"%\";"'
npm --workspace=backend run test:e2e
```

> Al probar a mano contra la base de desarrollo, recuerda el límite de 5 inicios de sesión o cambios de contraseña por minuto por IP (responde 429).

## Estructura

```text
Plataforma_UACH/
├── backend/
│   ├── prisma/              # schema.prisma, migrations/ y seed.ts
│   ├── src/
│   │   ├── academic/        # Niveles, carreras, materias y periodos
│   │   ├── activity/        # Bitácora de actividad (registro, consulta y purga)
│   │   ├── auth/            # Login, logout, sesión, cambio de contraseña
│   │   ├── classwork/       # Tareas, rúbricas, entregas, calificaciones, progreso y calendario
│   │   ├── common/          # Decoradores, guards y tipos compartidos
│   │   ├── config/          # Validación de variables de entorno
│   │   ├── courses/         # Clases, inscripción, reutilizar, CourseAccessService y AvailabilityService
│   │   ├── dashboard/       # Resúmenes de inicio por rol
│   │   ├── database/        # PrismaService
│   │   ├── files/           # Subidas y descarga protegida de archivos
│   │   ├── groups/          # Grupos de estudio
│   │   ├── materials/       # Temas y material de la clase
│   │   ├── notifications/   # Notificaciones dentro de la plataforma
│   │   ├── profile/         # Perfil y foto
│   │   ├── quizzes/         # Cuestionarios y encuestas
│   │   ├── reports/         # Reportes por clase y CSV
│   │   ├── repository/      # Repositorio institucional con moderación
│   │   ├── search/          # Búsqueda global
│   │   ├── stream/          # Tablón: publicaciones y comentarios
│   │   └── users/           # Administración de usuarios e importación de alumnos
│   └── test/                # Pruebas e2e
├── frontend/
│   ├── public/icons/        # Íconos de la app instalable
│   ├── scripts/             # generate-icons.mjs
│   └── src/
│       ├── app/             # Rutas: (auth), (cuenta), (dashboard), (admin), (info), manifest.ts
│       ├── components/      # Por módulo: courses/, classwork/, quizzes/, activity/, stream/,
│       │                    # materials/, repository/, groups/, dashboard/, admin/, layout/, ui/…
│       ├── lib/             # api, session, server-session, navigation, tipos por módulo
│       └── middleware.ts    # Protección de rutas por rol
├── scripts/                 # Backend simulado (mock-*.mjs), dev-demo.mjs, respaldo.sh, restaurar.sh e instalar-servidor.sh
├── docs/                    # Avance, bitácora, reportes y análisis inicial
├── nginx/nginx.conf
├── storage/                 # Archivos de usuarios (fuera de Git)
└── docker-compose.yml
```

## Siguientes pasos

- **Instalar en el servidor Debian** (4 GB): swap (ver [Servidor Debian: swap](#servidor-debian-swap-antes-de-instalar)), programar los respaldos con cron y probar la restauración (ver [respaldos](#servidor-debian-respaldos-automáticos)), y colocar los certificados TLS (ver [HTTPS](#https-obligatorio-con-docker)): sin ellos Nginx no arranca.
- **Cargar los datos oficiales:** materias de cada carrera, periodos y la importación de alumnos.
- **Revisión jurídica** del aviso de privacidad (hoy es un borrador).
- El resto de pendientes, con prioridad, está en [`docs/AVANCE.md` › Lo que falta](docs/AVANCE.md#lo-que-falta).
