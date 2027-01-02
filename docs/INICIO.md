# Hoy: la montaña y lo que te hace subirla

La pestaña **Hoy** tiene dos cosas, en este orden: la montaña de la semana, grande, y **lo que toca entrenar hoy con un toque**. La montaña engancha, pero la app es para entrenar: «Empezar» se ve sin deslizar en un celular normal (probado desde 360×720).

De arriba abajo (`lib/screens/home_screen.dart`):

| Bloque | Widget | Cuándo sale |
|---|---|---|
| Saludo y avatar (abre Mi cuenta), sobre el cielo de la montaña | `HomeScreen` | Siempre |
| **La montaña**: tú de cerca, tu barra y una línea (tu puesto, la parada, el premio o «Subiste 180 m»). Tocarla abre La Expedición | `SummitHero` | Siempre |
| **Lo de hoy**, con cuánto te sube hacerlo | `TodayCard` | Si la cuenta corre, monta bici o va al gimnasio, o si tiene algo planeado |
| Mis atletas | `NavRow` → `CoachHomeScreen` | Si la cuenta es de coach |
| Tu club | `ClubHomeCard` | Si corre con un club |
| Tus retos | `HomeChallenges` | Solo con retos en curso o invitaciones |
| Tres accesos: Duelos, Entrenamiento y Afiches, hasta que se sepa qué usa más | `HomePlaces` | Siempre |

**Antes de agregar un bloque aquí, pregúntate qué se quita.** Abajo hay cuatro botones: **Hoy · Entrenar · Anotar · Menú** (`MainNavBar`). Entrenar junta Deportes, Gimnasio y En vivo con un selector; Anotar abre `QuickAddSheet`; Menú (`MenuScreen`) tiene cuatro grupos y el buscador.

## Tarjeta de hoy

Lee `GET /api/coach/today` (el mismo estado del coach, ver `COACH_COMPANION.md`) a través de `TodayLive`. Qué muestra lo decide `todayView()`:

| Vista | Cuándo | Qué se puede hacer |
|---|---|---|
| `start` | Toca entrenar y no hay nada hecho | **Empezar**, Ya lo hice, Hoy no puedo, Ver mi plan |
| `how` | Hay un entreno de hoy sin respuesta, o tocó «Ya lo hice» | Mal, Normal o Bien (`feeling` 2, 3 o 4) |
| `done` | Ya respondió | Qué dice el coach, qué toca después, el gimnasio si era doble, «Anotar mis km» si no hay carrera grabada |
| `skipped` | Hoy no pudo | Qué dice el coach y qué toca después |
| `rest` | Día libre | Qué toca después, «Igual entrené» |
| `recover` | El check-in del domingo mandó parar | Hablar con el coach |
| `empty` | Sin plan ni semana tipo, o sin internet | Salir a correr, Ir al gimnasio, Armar mi plan |

- **Correr y gimnasio el mismo día**: salen los dos («Hoy te tocan dos»), con un botón para cada uno, y se empieza por cualquiera. Si el gimnasio ya está, queda con su visto y el botón vuelve a ser «Empezar». El servidor manda `kind: 'run'` y `gym: <rutina>` (`plannedFor`, `backend/services/coachCompanion.js`): **nunca se pierde uno de los dos**, aunque la carrera no tenga km exactos, venga de la semana tipo o de una rutina de correr con el día en el nombre.
- **Empezar**: correr abre En vivo y arranca (`LiveHubScreen.startRequest`); gimnasio abre la rutina de hoy; otro deporte, la pestaña Deportes.
- **«Hacerlo te sube unos 400 m»** (`climbPromise`) usa los km o el gimnasio de hoy, el tope del día y el equipo. Con una parada pendiente no promete nada.
- **Ya lo hice** marca la sesión del plan, pero no te sube en la expedición: esa solo cuenta actividad registrada. Por eso ofrece anotar los km y nunca dice que subiste.
- **Hoy no puedo**: «Pasarlo a mañana» solo sale si el plan es propio, mañana está libre y no es la carrera ni va después de ella (`moveTarget`). Con mañana ocupado no se ofrece: lo perdido no se acumula. El plan de un grupo lo mueve su coach.
- **Sin internet**: `TodayLive` guarda la última respuesta y la muestra si es de hoy. Si no hay, se puede empezar a entrenar igual.
- Se pone al día al abrir la app, al volver a ella, al volver a la pestaña Hoy, al cerrar el coach y al deslizar hacia abajo.

Del servidor viene `card` (`backend/services/todayCard.js`, puro): `{sessionId, minutes, moveTo, gymDone, status, next, runRoutines}`. `runRoutines` son los ejercicios de técnica (o las series) de hoy: el botón «Ver los 8 ejercicios» abre la lista (ver `PANEL.md`). `minutes` sale de los ritmos del perfil o de la mediana de las últimas 5 carreras de la bitácora; sin datos es `null` y no se muestra.

### Palabras

`lib/utils/today_text.dart` traduce el plan a frases que entiende cualquiera: «Correr 8 km, suave» y no «Rodaje suave · 8 km». Reglas: sin siglas ni inglés, sin género («Siento cansancio», no «Estoy cansado»), coma decimal, y «unos» si los km son aproximados. Si el plan trae su propia descripción, se muestra esa.

## Accesos y buscador

`lib/services/app_places.dart` es la **única lista** de lugares de la app. Cada `AppPlace` tiene título, nombre corto, una frase de para qué sirve, otras palabras con las que alguien lo buscaría («kilos» → Peso y medidas, «dieta» → Nutrición) y cuándo se muestra según las funciones de la cuenta. **Una pantalla nueva que alguien quiera encontrar va aquí.**

- **Buscar** (en el Menú): sin tildes ni mayúsculas, desde el comienzo de la palabra. Sin resultados, ofrece preguntarle al coach.
- **Lo que más usas**: cuenta las últimas 40 aperturas en ese celular (`PlaceUses`). Hace falta abrir algo 3 veces para que entre, y se calcula una vez por apertura: los botones no cambian de sitio mientras se usan. No repite lo que ya está en la barra de abajo.
- Todo se borra al cerrar sesión.

## Para todas las edades

- Botones de 48 px o más (Empezar mide 52), con texto: ningún icono solo.
- Texto de 16 px o más. Con la letra del celular grande o pantalla angosta, lo que iba en fila pasa a columna; probado en 320 px con la letra al 200 %.
- El texto sobre el color del tema usa `AppTheme.inkOn(color)`, que elige la tinta con más contraste (4,5:1 o más en todos los temas y colores de club).
- Los cambios de la tarjeta se anuncian a los lectores de pantalla, y las animaciones respetan «reducir movimiento».

## Pruebas

`backend/tests/todayCard.test.js`, `backend/tests/todayCard.db.test.js` (con `TEST_MONGODB_URI`) y `app_pasos/test/home_today_test.dart`, `app_pasos/test/menu_test.dart` y la portada en `app_pasos/test/summit_test.dart`.
