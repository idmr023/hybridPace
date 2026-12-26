# Amigos y retos entre amigos

Tres piezas: la red de amigos, los retos entre amigos de 10 tipos y las
pruebas personales con niveles. Todo depende de activar «Retos entre amigos».
Las apuestas de pasos siguen solo en los retos de pasos de siempre
(`models/Challenge.js`, `docs/WALLET.md`).

## Activar

Es el uso `steps` de la cuenta (`utils/signup.js` / `lib/models/app_features.dart`),
que ahora se llama **«Retos entre amigos»**. Se elige al registrarse y se cambia en
Perfil → Funciones de la app. Las cuentas sin lista de usos lo tienen activo.

Sin él: no apareces en la búsqueda, nadie te puede enviar solicitud y tú no puedes
enviar ni aceptar.

## Modelo

`Friendship {a, b, requester, status: pending|accepted, acceptedAt}`. Un documento
por pareja: `a`/`b` son los dos ids ordenados con índice único, así no puede haber
dos solicitudes cruzadas. Reglas puras en `backend/utils/friendships.js`.

- Límites: 200 amigos y 50 solicitudes enviadas sin responder.
- Si te envían una solicitud y tú pides amistad a esa persona, se acepta.
- Al borrar la cuenta se borran sus amistades (`services/accountDeletion.js`).
- Los amigos aceptados cuentan en `utils/friends.js` (feed de carreras y
  reacciones), junto con compañeros de club y rivales de retos.

## API (`routes/friends.js`)

| Endpoint | Qué hace |
|---|---|
| `GET /api/friends` | `{enabled, friends, incoming, outgoing}`; cada uno `{id, user, since}` |
| `GET /api/friends/search?q=` | Hasta 10 cuentas (usuario o nombre, mín. 2 letras) con `relation`: none, outgoing, incoming, friends |
| `POST /api/friends/request {userId \| username}` | Envía la solicitud (o acepta la cruzada) |
| `POST /api/friends/:id/accept` | Solo quien la recibió |
| `DELETE /api/friends/:id` | Rechazar, cancelar o quitar (cualquiera de los dos) |

De otra cuenta solo se muestra usuario, nombre, avatar y nivel.

## App (amigos)

`lib/screens/social/friends_screen.dart` (Menú → Comunidad → Mis amigos, y el
botón 👤+ del feed de Amigos): buscador, solicitudes, amigos y enviadas.

## Retos entre amigos (`/api/arena`, `routes/arena.js`)

Reglas puras en `backend/utils/arena.js` (`TYPES`).

| Tipo | Se anota | Tope por registro / día |
|---|---|---|
| Pasos | el total del día (el podómetro lo propone; si anotas más, se reemplaza) | 100.000 |
| Kilómetros | km (2 decimales) | 100 / 150 |
| Flexiones, Sentadillas, Abdominales, Burpees, Dominadas, Zancadas | repeticiones | 200–1.000 / 800–3.000 |
| Plancha | minutos (1 decimal) | 30 / 120 |
| Días activos | «Hoy entrené», uno por día | 1 |

- **1 vs 1** (2 personas) o **grupo** (hasta 20). Duración 1, 3, 7, 14 o 30 días,
  empieza al crearlo.
- **Entrar**: con el código de 7 letras (los de pasos con apuesta tienen 6; la
  pantalla «Unirme» de Inicio acepta los dos) o aceptando la invitación de un
  amigo. Solo se invita a amigos aceptados. Se entra con `findOneAndUpdate`
  atómico que revisa el cupo.
- Cada uno anota lo suyo dentro del reto (`ArenaLog {challenge, user, day, amount}`,
  día local con `tz`). Se puede deshacer lo de hoy.
- Ranking por total (empate: comparten puesto). Al consultarlo después de
  `endDate` se cierra una vez y se guardan `winners` (ninguno si nadie sumó).
- Salir borra lo tuyo; si quedas solo, se borra el reto. Máximo 20 retos
  activos por persona.
- Al borrar la cuenta: sale de todos los retos (los vacíos se borran) y se
  borran sus registros.

## Pruebas personales (`SkillAttempt`)

8 pruebas (`TESTS`): flexiones, sentadillas, abdominales, burpees y jumping
jacks en 1 minuto; plancha y sentadilla en pared (aguantar, en segundos);
dominadas seguidas. El nivel sale de la mejor marca con los colores de la liga:
**Bronce, Plata, Oro, Platino, Diamante, Leyenda** (5 umbrales por prueba). El
nivel general es el promedio de los niveles de las pruebas hechas.

- Cada intento suma **15 pts a la liga semanal** (máx. 3 por día,
  `leagueService.computePoints`). Máximo 30 intentos en 24 h.
- La respuesta dice si fue récord (`isRecord`) y si subiste de nivel (`levelUp`).
- Los umbrales son una guía para adultos, sin distinguir edad ni sexo; la app
  lo aclara junto al aviso de calentar y parar si hay dolor.

## App (retos)

- Inicio, sección **Retos** (`lib/widgets/home_challenges.dart`, solo con
  «Retos entre amigos»): invitaciones y retos activos de cualquier tipo (también
  los de pasos con apuesta) y «Elige un reto»: cada tipo abre «Nuevo reto» con
  ese tipo ya elegido; más «Pasos con apuesta» y «Pruebas personales».
- `lib/screens/arena/arena_screen.dart`: Menú → Comunidad → Retos, y «Ver todos»
  en Inicio. Pestañas **Con amigos** (invitaciones, en curso,
  terminados, unirme con código, «Nuevo reto») y **Personales** (cada prueba con
  nivel y barra hacia el siguiente).
- `arena_create_screen.dart`: tipo, 1 vs 1 o grupo, duración, nombre e
  invitados; al crear muestra el código. Desde Mis amigos, «Retar» lo abre con
  ese amigo elegido.
- `arena_detail_screen.dart`: anotar (+10/+20/+50 o escribir), deshacer,
  ranking con barras, código, invitar más y salir.
- `skill_test_screen.dart`: 3-2-1 y luego 60 s con un círculo que cuenta cada
  toque (vibra en los últimos 5 s), cronómetro para las de aguantar, o escribir
  la marca en dominadas. Al final se puede corregir el número antes de guardar.
- Cliente: `lib/services/arena_api.dart`.
