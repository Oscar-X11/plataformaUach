# Avance del proyecto — Plataforma UACH

> Última actualización: 2026-12-01
>
> Leyenda: ✅ Hecho · 🔄 En proceso · ⬜ Pendiente · ❓ Por decidir
>
> Hoja de ruta completa y justificación: [`ANALISIS_VENTANAS_Y_PROPUESTA.md`](ANALISIS_VENTANAS_Y_PROPUESTA.md) (análisis inicial del 2026-11-18, conservado como referencia histórica: aún menciona el rol `SECURITY`, el correo y el registro abierto, que se descartaron).
>
> Historial día por día (qué se hizo, decisiones y pendientes): [`BITACORA.md`](BITACORA.md)

## Resumen

| Fase | Descripción | Estado |
| --- | --- | --- |
| Fase 0 | Bases: seguridad, sesión, layouts, infraestructura | ✅ Completada |
| Fase 1 | MVP tipo Classroom (cursos, tareas, calificaciones) | ✅ Completa y probada con la base de datos real |
| Fase 2 | Valor institucional (calendario, repositorio, administración) | ✅ Completa y probada con la base de datos real |
| Fase 3 | Evaluación y seguimiento tipo Moodle (cuestionarios, rúbricas, libro de calificaciones, progreso…) | ✅ Completa y probada (2026-11-23) |
| Fase 4 | Herramientas complementarias (reutilizar cursos, seguimiento, búsqueda, PWA…) | ✅ Completa: reutilizar clase, seguimiento, búsqueda, app instalable, ayuda y privacidad. Lo que queda es opcional |

**Siguiente paso:** instalar la versión de demostración en el servidor para presentarla desde otros dispositivos, revisar a mano lo nuevo de las fases 3 y 4 y programar los respaldos.

> **Versión de demostración:** la contraseña inicial de los alumnos importados es su **matrícula**, y la de los docentes importados, su **número de empleado** (2026-12-01). Es adivinable por cualquiera que conozca esos números, así que **hay que volver a la contraseña aleatoria antes de usar la plataforma con personas reales** (ver [Lo que falta](#lo-que-falta), punto 1). Todo lo pendiente está en [Lo que falta](#lo-que-falta).

### Estado del entorno

| Elemento | Estado |
| --- | --- |
| Base de datos MySQL | ✅ Local en Docker (puerto 3307), las 12 migraciones aplicadas (la última, `20261126120000_archivos_borrados_reportes_error`). Probada de punta a punta el 2026-11-25. |
| Backend simulado (`npm run dev:demo`) | ✅ Permite recorrer las fases 1 y 2 sin base de datos. No incluye cuestionarios ni lo de las fases 3 y 4. |
| Pruebas del backend | ✅ 135 unitarias y 32 e2e contra una base de pruebas aparte (cuentas, sesiones, clases, tareas, rúbricas, condiciones, cuestionarios, calificaciones, progreso, reutilizar, bitácora, búsqueda, permisos del administrador, validaciones del docente, revisión del repositorio, descargas con nombre original, liberar espacio de periodos, reportes de errores y las correcciones de la auditoría de seguridad). |
| Despliegue (Docker / servidor) | 🔄 Compose ajustado a un servidor de 4 GB (límites de memoria, MySQL afinado). Swap documentada en el README; `npm run docker:build` compila las imágenes de una en una y `npm run docker:up` arranca sin recompilar. Scripts de respaldo y restauración listos y probados (`scripts/respaldo.sh`, `scripts/restaurar.sh`). Con Docker solo se sirve por **HTTPS**: Nginx no arranca sin certificados en `nginx/certs/`. Falta instalarlo en el servidor Debian y programar los respaldos. |

---

## Decisiones de alcance

| Fecha | Decisión |
| --- | --- |
| 2026-11-19 | ✅ Se retira el rol `SECURITY` (control de accesos). Se eliminaron su modelo `AccessLog`, las rutas y la navegación. |
| 2026-11-19 | ✅ No se usa correo electrónico: los alumnos no tienen correo institucional. Todos los avisos viven dentro de la plataforma. |
| 2026-11-19 | ✅ Se inicia sesión con **matrícula** (alumnos) o **número de empleado** (docentes y administradores), guardados en el campo `User.username`. |
| 2026-11-19 | ✅ La contraseña olvidada la restablece un **administrador** con una contraseña temporal que el usuario debe cambiar al entrar. |
| 2026-11-19 | ✅ Privacidad en cursos: los alumnos no ven las matrículas de sus compañeros ni el código de invitación. |
| 2026-11-23 | ✅ No se implementa asistencia (pase de lista). |
| 2026-11-23 | ✅ No se implementan foros, mensajería directa, grupos dentro del curso, las actividades extra de Moodle (taller, wiki, glosario, lección, libro, consulta, retroalimentación anónima, base de datos), H5P/SCORM ni insignias/competencias. |
| 2026-11-23 | ✅ No se implementan videollamadas ni videoclases. Para reuniones en línea, el docente o el grupo de estudio pega el enlace en «Lugar y horario». |
| 2026-11-23 | ✅ Licenciaturas e ingenierías son **cuatrimestrales**; el bachillerato, **semestral**. |
| 2026-11-23 | ✅ En la web no se usa la palabra «facultad»: los grupos de carreras se llaman **nivel** (Licenciaturas, Ingenierías, Preparatoria). |
| 2026-11-23 | ✅ **No hay registro abierto.** Las cuentas de alumnos solo se crean al importar el Excel oficial; así nadie puede usar la matrícula de otro. |
| 2026-11-23 | ✅ Cuestionarios estilo Google Forms: exámenes calificados y encuestas, un solo intento. Desde el mismo día cuentan en el libro de calificaciones como categoría propia (las encuestas no). |
| 2026-11-23 | ✅ Calificación aprobatoria por nivel: **7** en licenciaturas e ingenierías y **6** en preparatoria (editable en Carreras). La final pondera tareas y cuestionarios (60/40 por omisión, cambiable por clase). |
| 2026-11-23 | ✅ Con el periodo cerrado, las calificaciones ya no se pueden cambiar. |
| 2026-11-23 | ✅ La app instalable **no funciona sin conexión**: sin service worker ni caché, para no gastar RAM ni disco del servidor. |
| 2026-11-23 | ✅ El aviso de privacidad es un **borrador** con los datos reales de la UACH; la versión oficial la da la universidad. |
| 2026-11-23 | ✅ Una tarea devuelta con calificación cuenta como completada para el acceso condicional, aunque el alumno no la haya entregado. |
| 2026-11-25 | ✅ El **administrador consulta y modera, pero no crea contenido**: no publica ni comenta avisos, no crea tareas, rúbricas, cuestionarios ni material, no califica ni cambia pesos, no se une a clases ni a grupos de estudio y no sube al repositorio. Conserva ver todo, borrar y administrar cursos (incluidos descripción, horario y borrar tareas o cuestionarios con calificaciones). |
| 2026-11-25 | ✅ Licenciaturas e ingenierías llegan hasta el **9.º cuatrimestre**; el bachillerato, hasta el 6.º semestre. |
| 2026-11-25 | ✅ El repositorio ya no tiene el tipo «Examen resuelto». |
| 2026-11-25 | ✅ **Todo lo que se sube al repositorio pasa por revisión** de un administrador, también lo de los docentes. |
| 2026-11-25 | ✅ Reportes sin columna Promedio (no coincidía con la calificación real del libro). |
| 2026-11-25 | ✅ Los archivos de un **periodo cerrado** se pueden borrar del disco desde Periodos («Liberar espacio», confirmando con la clave). Se conservan entregas, calificaciones y nombres de archivo; el repositorio no se toca. |
| 2026-11-29 | ✅ Auditoría de seguridad: contraseña inicial aleatoria para los alumnos importados, HTTPS obligatorio con Docker, el logout cierra la sesión en todos los dispositivos y con el periodo cerrado no se borran actividades ni se responden cuestionarios. |
| 2026-12-01 | 🔄 **Temporal, solo para la demostración:** la contraseña inicial de los alumnos importados vuelve a ser su matrícula, y la de los docentes importados, su número de empleado (cambio obligatorio al entrar). Antes de usarla con personas reales se regresa a la aleatoria. |
| 2026-12-01 | ✅ Los **docentes también se importan desde Excel** (`numero_empleado, nombre, ap_pat, ap_mat`), igual que los alumnos. El alta de personal uno por uno sigue para docentes sueltos y administradores. |
| 2026-11-25 | ✅ **Errores para el administrador** dentro de la plataforma (no hay correo): fallas del servidor y de pantallas se registran solas y agrupadas; docentes y alumnos pueden «Reportar un problema». Se borran a los 90 días. |

---

## Fase 0 — Bases ✅

### Infraestructura y repositorio
- ✅ Monorepo con npm workspaces (`backend/`, `frontend/`).
- ✅ Docker Compose con MySQL, Redis, backend, frontend y Nginx.
- ✅ Dockerfiles multi-stage para backend y frontend.
- ✅ Nginx como proxy (`/api/` → NestJS, resto → Next.js).
- ✅ `.env.example` documentado; `.env` fuera de Git.
- ✅ Repositorio Git único en la raíz, publicado en GitHub.
- ✅ Limpieza de la estructura (archivos de plantilla y scripts obsoletos eliminados, `.gitattributes` global).
- ✅ Backend simulado (`scripts/mock-api.mjs`) y `npm run dev:demo` para desarrollar sin base de datos.

### Backend (NestJS + Prisma)
- ✅ Modelo de datos en `schema.prisma`: Faculty, Career, Subject, User, Course, Enrollment, Post, Comment, Assignment, Submission, SubmissionFile, Notification, Resource, CourseTopic, CourseMaterial, StudyGroup, StudyGroupMember.
- ✅ Migración inicial única `20261120120000_init` (sustituye a las tres anteriores), con tablas y columnas en español.
- ✅ Seed con el catálogo real de la UACH (niveles y carreras), los periodos actuales y el administrador inicial (`SEED_ADMIN_USERNAME`). Faltan las materias.
- ✅ Login, logout y `GET /auth/me`. (El registro abierto se retiró el 2026-11-23: las cuentas se crean al importar el Excel.)
- ✅ Cambio de contraseña (`POST /auth/change-password`) y restablecimiento por un administrador (`POST /users/:id/reset-password`).
- ✅ Contraseña temporal: el backend bloquea con 403 todo excepto las rutas de cuenta hasta que se cambie.
- ✅ Catálogo de niveles y carreras (ya no es público: el registro abierto se retiró).
- ✅ Descarga protegida de archivos de `storage/` con permisos (`X-Accel-Redirect`).
- ✅ Seguridad: validación de variables de entorno al arrancar, cookie `httpOnly`, guards globales (throttler → JWT → roles), CORS restringido.

### Frontend (Next.js)
- ✅ Layouts por grupo: `(auth)`, `(cuenta)`, `(dashboard)`, `(admin)`.
- ✅ Protección de rutas por rol (`middleware.ts`) y navegación según el rol.
- ✅ Cliente HTTP y validación de sesión del lado del servidor (`serverApi`).
- ✅ Ventanas funcionales: inicio de sesión, primer acceso (`/registro`; desde el 2026-11-23 solo explica cómo entrar, no hay registro abierto), recuperar contraseña (instrucciones) y cambiar contraseña.
- ✅ Sistema visual documentado (`frontend/DESIGN.md`) y contexto de producto (`frontend/PRODUCT.md`).
- ✅ Páginas de error: 404, error inesperado y acceso denegado.
- ✅ Páginas restantes creadas con aviso "módulo pendiente". Hoy todas tienen su función; el componente `ModulePending` se borró el 2026-12-01.

---

## Fase 1 — MVP tipo Classroom ✅

### Preparación ✅
- ✅ Migración inicial de Prisma versionada y aplicada.
- ✅ Alcance definido: sin rol `SECURITY` y sin correo (ver *Decisiones de alcance*).

### Entregables
| # | Entregable | Backend | Frontend | Estado |
| --- | --- | --- | --- | --- |
| 1 | **Cursos**: crear (docente), listar, código de invitación, unirse por código, personas | ✅ módulo `courses` | ✅ `/cursos`, `/cursos/[cursoId]`, `/cursos/[cursoId]/personas` | ✅ |
| 2 | **Validación de pertenencia al curso** en el backend (no solo rol global) | ✅ `CourseAccessService` | — | ✅ |
| 3 | **Tablón** con publicaciones y comentarios | ✅ módulo `stream` | ✅ `/cursos/[cursoId]` | ✅ |
| 4 | **Tareas**: crear, editar, fecha de entrega | ✅ módulo `classwork` | ✅ `/cursos/[cursoId]/tareas` | ✅ |
| 5 | **Entregas** con adjuntos (validar tipo y tamaño de archivo, `sha256`) | ✅ (contenido real verificado, hasta 10 archivos de 10 MB; se suben a disco, no a RAM) | ✅ `/tareas/[tareaId]`, `/entregas` | ✅ |
| 6 | **Calificar y devolver** entregas | ✅ | ✅ panel de revisión en la tarea | ✅ |
| 7 | **Calificaciones**: vista alumno, libro del docente, exportación | ✅ (CSV para Excel) | ✅ `/cursos/[cursoId]/calificaciones` | ✅ |
| 8 | **Notificaciones** dentro de la plataforma | ✅ módulo `notifications` | ✅ `/notificaciones` y campana | ✅ |
| 9 | **Dashboard** con resumen de cursos y pendientes | ✅ `/dashboard/student`, `/teacher`, `/admin` | ✅ alumno, docente y admin | ✅ |
| 10 | **Perfil** (datos y avatar) | ✅ módulo `profile` | ✅ `/perfil` | ✅ |
| 11 | **Recuperar contraseña** (restablece un administrador) | ✅ | ✅ `/recuperar-contrasena`, `/cambiar-contrasena`, `/administracion/usuarios` | ✅ |

Todos los entregables se probaron con el backend simulado y después con la base de datos real (2026-11-20 y revisión completa del 2026-11-23).

---

## Fase 2 — Valor institucional ✅

- ✅ Calendario de entregas (`/calendario`): mes en cuadrícula y agenda en móvil.
- ✅ Material del curso (`/cursos/[cursoId]/recursos`): archivos y enlaces, solo para miembros. Desde el 2026-12-01 el docente ya no crea temas nuevos (solo «Nuevo material»); las clases que ya tenían temas los conservan y se pueden renombrar o borrar.
- ✅ Repositorio institucional con búsqueda y moderación (`/repositorio`); archivo subido o enlace de Google Drive. Todo lo que se sube (alumnos y docentes) espera la revisión de un administrador.
- ✅ Vista previa de PDF, imágenes y enlaces de Drive en material y repositorio.
- ✅ Grupos de estudio con miembros y cupo (`/grupos-estudio`).
- ✅ Lugar y horario del curso: texto libre del docente (salón, horario o enlace de reunión) en el encabezado del curso; los enlaces se abren con un clic. También en los grupos de estudio.
- ✅ Reportes (`/administracion/reportes`): por curso (% entrega, sin calificar y alumnos en riesgo, con enlace al Seguimiento) y vista de alumnos en riesgo en varias clases; filtros por periodo y carrera, CSV de ambas vistas y aviso de que los números dependen del uso de la plataforma.
- ✅ Administración: usuarios (importar alumnos y docentes desde Excel, alta de personal), panel con métricas y reportes.
- ✅ Carreras (`/administracion/carreras`, antes «Catálogos»): niveles → carreras → materias, con alta, edición y borrado (solo de lo que no se usa). En la web no se usa la palabra «facultad».
- ✅ Periodos (`/administracion/periodos`): alta con fechas, periodo actual, cerrar y reabrir. Los cursos solo se crean en periodos abiertos.
- ✅ Cursos (`/administracion/cursos`): búsqueda, filtro por periodo y cambiar el docente (con aviso al nuevo docente).
- ✅ Carrera de los alumnos: al importar el Excel o en bloque desde la lista de usuarios (filtro «sin carrera»).

## Fase 3 — Evaluación y seguimiento tipo Moodle ✅

Lo que más usan docentes y alumnos en Moodle. Todo lo que se decidió implementar está hecho y probado:

| # | Funcionalidad | Qué incluye | Notas para el servidor de 4 GB |
| --- | --- | --- | --- |
| 1 | ✅ **Cuestionarios y encuestas** | Hecho (estilo Google Forms): opción múltiple, casillas, verdadero/falso, respuesta corta y párrafo; fechas de apertura y cierre, tiempo límite con envío automático, un intento, guardado automático, calificación automática, revisión manual, cuándo ve el alumno su resultado, resumen por pregunta y CSV. Las calificaciones van aparte. No se publica uno que vale 0 puntos o con el cierre vencido; el editor revisa cada pregunta y publicar pide confirmación con un resumen. **No incluye** (decisión del usuario): varios intentos ni orden aleatorio. | Califica el backend; sin cálculos pesados. |
| 2 | ~~**Asistencia**~~ | **No se implementa** (decisión del 2026-11-23). | — |
| 3 | ✅ **Rúbricas** | Hecho: criterios con niveles y puntos (hasta 20 criterios y 6 niveles); la tarea vale la suma del mejor nivel de cada criterio; al calificar se eligen niveles y la nota se calcula sola; el alumno ve la rúbrica antes y su nivel después. Una rúbrica ya usada no se cambia. Se rechazan niveles con los mismos puntos o nombre, criterios repetidos y criterios que valen 0; el editor marca cada problema en vivo. | Ligero. |
| 4 | ✅ **Libro de calificaciones avanzado** | Hecho: tareas y cuestionarios con pesos por clase (60/40 por omisión), calificación final, aprueba según el nivel (preparatoria 6, licenciatura e ingeniería 7, editable en Carreras), CSV completo y notas bloqueadas con el periodo cerrado. **No incluye:** escalas con letras. | Amplía lo que ya existe. |
| 5 | ~~**Foros por curso**~~ | **No se implementa** (decisión del 2026-11-23). ~~Foros con temas e hilos, suscripción, foro de preguntas y respuestas, calificar participación.~~ | — |
| 6 | ~~**Mensajería directa**~~ | **No se implementa** (decisión del 2026-11-23). ~~Conversaciones docente ↔ alumno y entre compañeros del curso, avisos de mensaje nuevo.~~ | — |
| 7 | ~~**Grupos dentro del curso**~~ | **No se implementa** (decisión del 2026-11-23). ~~Equipos/secciones, tareas por equipo (una entrega por equipo), material visible por grupo.~~ | — |
| 8 | ✅ **Finalización y progreso** | Hecho: completada = tarea entregada, cuestionario enviado o material abierto; barra de progreso del alumno y pestaña «Seguimiento» del docente. | Ligero. |
| 9 | ✅ **Acceso condicional** | Hecho: visible desde una fecha o después de completar otra tarea o cuestionario; se rechazan ciclos; lo bloqueado no aparece en «Lo que sigue», el calendario ni la búsqueda del alumno. **No incluye:** condición por calificación mínima. | Depende de #8. |
| 10 | ~~**Videoclases**~~ | **No se implementa** (decisión del 2026-11-23). Los cursos y grupos de estudio tienen un campo libre de lugar y horario donde se puede pegar un enlace de Meet o Zoom. | — |
| 11 | ✅ **Bitácora de actividad** | Hecho: inicios de sesión, cuentas, importaciones, clases, entregas, calificaciones, publicaciones, material, pesos y periodos. Página en administración (filtros y búsqueda) y por clase en «Seguimiento». | Se purgan solos los registros de más de 180 días. |
| — | ✅ **Errores y reportes de problemas** | Hecho: Administración › Errores. Errores 500 del backend y pantallas que fallan (error.tsx) se registran solos, agrupados con su número de veces; «Reportar un problema» en el menú de la cuenta de docentes y alumnos. Aviso a los administradores y al autor del reporte cuando se atiende. | Como mucho un aviso automático cada 10 min; se purgan a los 90 días. |

## Fase 4 — Actividades y herramientas complementarias de Moodle ✅

Todo lo que se decidió implementar está hecho. Lo marcado «Pendiente» en la tabla es opcional y está en [Funciones opcionales](#4-funciones-opcionales-solo-si-se-necesitan).

| Grupo | Funcionalidades |
| --- | --- |
| ~~**Actividades**~~ | **No se implementa** (decisión del 2026-11-23). ~~Taller (evaluación entre pares), wiki colaborativa, glosario del curso, lección con ramificaciones, libro (páginas de contenido), consulta (votación rápida), encuesta / retroalimentación anónima, base de datos de registros.~~ |
| ~~**Contenido interactivo**~~ | **No se implementa** (decisión del 2026-11-23). ~~H5P (contenido interactivo) y paquetes SCORM / IMS.~~ |
| ~~**Reconocimiento**~~ | **No se implementa** (decisión del 2026-11-23). ~~Insignias por logros y competencias / resultados de aprendizaje ligados a actividades.~~ |
| **Gestión de cursos** | ✅ Reutilizar una clase en un periodo nuevo (temas, material con archivos, tareas con rúbrica sin fecha y cuestionarios como borrador; sin alumnos). Pendiente: plantillas, archivar cursos de periodos cerrados, respaldo y restauración. |
| **Seguimiento** | ✅ Pestaña «Seguimiento» por clase: avance, vencidas, final, última actividad y alumnos en riesgo (2 o más vencidas o promedio bajo el aprobatorio); entregas con el mismo archivo (`sha256`) marcadas al calificar. |
| **Experiencia** | ✅ Búsqueda global (Ctrl+K: clases, tareas, cuestionarios, material; usuarios para la administración), app instalable (manifiesto e íconos, sin modo sin conexión), centro de ayuda (`/ayuda`) y aviso de privacidad (`/privacidad`, borrador). Pendiente: calendario con eventos propios y buscar en el repositorio desde la búsqueda global. |

Fuera del alcance por las decisiones actuales: avisos por correo (no hay correo institucional), el rol `SECURITY`, videollamadas, asistencia, foros, mensajería directa, grupos dentro del curso, las actividades extra de Moodle (taller, wiki, glosario, lección, libro, consulta, retroalimentación, base de datos), H5P/SCORM e insignias/competencias.

---

## Mejoras técnicas

Las que siguen abiertas también están en [Lo que falta](#lo-que-falta).

- ✅ Base de datos MySQL creada, migraciones aplicadas, seed cargado y backend real probado.
- 🔄 Catálogo oficial: niveles y carreras cargados; faltan las materias de cada carrera.
- ✅ Endpoint `GET /health` (BD y storage) y healthcheck del backend en Docker.
- ✅ Sesión deslizante: la cookie se renueva sola mientras el usuario está activo (cada token dura 8 h; límite absoluto `SESSION_MAX_DAYS`, 14 días). Respeta la revocación por `sessionVersion`.
- ✅ Invalidar las sesiones abiertas al desactivar una cuenta o restablecer o cambiar su contraseña (`sessionVersion`).
- ✅ Subidas escritas a disco (no a RAM) y pantallas de carga al cambiar de pestaña.
- 🔄 Swap documentada en el README (falta aplicarla en el servidor).
- 🔄 Respaldos automáticos: `scripts/respaldo.sh` (base con `mysqldump` + copia de `storage/` con enlaces duros, 14 diarios y 12 mensuales, se niega a respaldar en el mismo disco) y `scripts/restaurar.sh` (`--probar` sin tocar la plataforma, o restauración real con respaldo previo). Probados el 2026-11-29 en Linux contra la base local y un MySQL desechable. Falta programarlos con cron en el servidor.
- ✅ Validaciones para evitar errores del docente: tareas sin entrega en el pasado ni apertura posterior a la entrega; con el periodo cerrado no se crean actividades ni se cambian rúbricas, puntos o pesos; confirmación al cambiar pesos.
- ✅ Auditoría de seguridad completa (2026-11-29) y sus 10 correcciones (commit `b57e5e0`).
- ✅ Pruebas automatizadas: 135 unitarias y 32 e2e contra una base de pruebas aparte (`npm --workspace=backend run test:e2e`).

---

## Lo que falta

Revisado el 2026-12-01. Orden sugerido: primero lo que impide usarla con personas reales.

### 1. Antes de usarla con personas reales
- ⬜ **Quitar la contraseña de demostración.** Hoy la contraseña inicial de un alumno importado es su matrícula, y la de un docente importado, su número de empleado (`importAccounts` en `backend/src/users/users.service.ts`, marcado «DEMOSTRACIÓN»). Hay que volver a `generateTemporaryPassword()`, restaurar el aviso de `AccountImport.tsx`, las pruebas (`account-import.spec.ts`, `flows.e2e-spec.ts`) y el backend simulado, y **restablecer la contraseña** de los alumnos y docentes que se importaron durante la demostración y no la han cambiado.
- ⬜ **Borrar los datos de demostración antes de subir la versión final** (creados el 2026-12-02 para las capturas y la presentación): la clase «Metodología de la Investigación» (`2026-C3`) del docente `DEMO-DOC01` y las cuentas `DEMO-DOC01`, `9990002`, `9990003` y `9990004` (`9990001` ya se borró). La plataforma no tiene función para borrar cuentas: se hace por SSH con `DELETE` en MySQL, como con `9990001` (ver `BITACORA.md`, 2026-12-02). Primero la clase (`DELETE FROM cursos WHERE docente_id = <id de DEMO-DOC01>`; se llevan en cascada inscripciones, avisos, tareas, entregas, material y cuestionarios), porque el docente tiene sus clases y tareas con `onDelete: Restrict`, y después las cuentas.
- ⬜ **Revisión a mano** de lo nuevo de las fases 3 y 4 como docente y como alumno: rúbricas y cuestionarios (con los avisos y confirmaciones del 2026-11-25), condiciones, pesos, Seguimiento, Reutilizar clase, búsqueda y app instalable. También los permisos del administrador, la revisión del repositorio, las descargas con nombre original, «Liberar espacio» en Periodos y la página de Errores con «Reportar un problema».
- ✅ **Instalar en el servidor** (primero como demostración). El servidor es de un amigo y se llega por Tailscale (`sistemas.tailee641f.ts.net`); él lo instala como administrador con `sudo bash scripts/instalar-servidor.sh` (2026-12-01), que lo publica con Tailscale Funnel. **Instalada el 2026-12-01** en `/opt/plataforma-uach` (los 5 contenedores sanos, login de `ADMIN` comprobado). **Publicada el mismo día** con Tailscale Funnel en `https://sistemas.tailee641f.ts.net`: probada desde fuera de Tailscale, con certificado válido. Para la instalación definitiva en el Debian de 4 GB: Docker Compose con Nginx (`npm run docker:build` y `npm run docker:up`), migraciones con `prisma migrate deploy`, certificados TLS en `nginx/certs/` (HTTPS ya es obligatorio: sin ellos Nginx no arranca y el backend exige `COOKIE_SECURE=true`) y `CORS_ORIGINS` del dominio real.
- ⬜ **Swap** de 4 GB en el servidor, antes de compilar: pasos en el README («Servidor Debian: swap»).
- 🔄 **Respaldos automáticos:** los scripts ya están (`scripts/respaldo.sh` y `scripts/restaurar.sh`, pasos en el README, «Servidor Debian: respaldos automáticos»). Falta en el servidor: montar el disco de respaldos, programar el cron y correr `restaurar.sh --probar`. Necesarios antes de usar «Liberar espacio» con datos reales.
- ⬜ **Probar desde otra computadora y desde un celular**, incluida la instalación como app (Android e iPhone).

### 2. Datos y contenido
- ⬜ Capturar las **materias reales** de cada carrera (hoy hay 6 de ejemplo para 19 carreras).
- ⬜ **Revisión jurídica** del aviso de privacidad (`/privacidad`, hoy borrador).
- ⬜ Ponerle nombre y fechas al periodo `2026-2` (se creó automáticamente y está cerrado) o dejarlo así si ya no se usa.
- ⬜ Decidir qué hacer con la cuenta de prueba `PRUEBA-DOC` (desactivada) y con `DOCENTE-PRUEBA` antes de abrir la plataforma.
- ⬜ Importar los alumnos y docentes reales desde Excel y dar de alta a los administradores.

### 3. Mejoras técnicas pendientes
- ✅ Descargas con el **nombre original** del archivo (`Content-Disposition`): PDF e imágenes se abren en el navegador; lo demás se descarga.
- ✅ Borrar los archivos de periodos cerrados para no llenar el disco («Liberar espacio» en Periodos). Archivarlos en otro disco queda para los respaldos automáticos.
- ⬜ Aviso a los alumnos cuando se abre una tarea con «Visible desde» futura (hoy no se avisa: no hay tareas programadas en el servidor).
- ⬜ Optimizar Reportes con muchas clases: el riesgo se calcula clase por clase (`ProgressService.studentRows`); agregarlo en SQL si la página se vuelve lenta.
- ⬜ Revisar las rúbricas creadas antes del 2026-11-25: si alguna tiene niveles con el mismo puntaje, habrá que corregirla al editarla.
- ✅ Borrar el componente `ModulePending` (2026-12-01).
- ⬜ Corregir el **centro de ayuda** (`frontend/src/app/(info)/ayuda/page.tsx`): dice que una entrega admite «hasta 5» archivos, pero admite hasta 10 en total, adjuntados de 5 en 5 (`MAX_FILES_PER_SUBMISSION = 10` en `submissions.service.ts`; el interceptor de `classwork.controller.ts` acepta 5 por subida). El manual del alumno ya está corregido (2026-12-02).
- ⬜ Agregar a `npm run dev:demo` (backend simulado) los cuestionarios y lo de las fases 3 y 4, si se quiere seguir usando para demostraciones.

### 4. Funciones opcionales (solo si se necesitan)
- ⬜ Libro de calificaciones: escalas con letras y ocultar calificaciones al alumno.
- ⬜ Acceso condicional por calificación mínima («aprobar la tarea X con 7»).
- ⬜ Gestión de clases: plantillas, archivar clases de periodos cerrados, respaldo y restauración de una clase.
- ⬜ Calendario con eventos propios (no solo tareas y cuestionarios).
- ⬜ Buscar recursos del repositorio y grupos de estudio desde la búsqueda global.
