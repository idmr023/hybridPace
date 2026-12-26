# Amigos y retos entre amigos

Fase 1 de «Retos entre amigos». Las siguientes fases son retos de varios tipos
(flexiones, sentadillas, km…), retos en grupo y retos personales con niveles.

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

## App

`lib/screens/social/friends_screen.dart` (Menú → Comunidad → Mis amigos, y el
botón 👤+ del feed de Amigos): buscador, solicitudes, amigos y enviadas.
