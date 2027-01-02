# La Expedición (la montaña de la semana)

Cómo se nombra: **La Expedición** es la competencia; cada semana lleva el nombre de su montaña («Expedición Huascarán», `SummitMountain.expedition`); **la montaña** es lo que se sube y **la cumbre**, la meta. En el código y la API sigue siendo `summit`.

Una montaña por semana que se sube **entrenando**, y **gana quien planta primero su bandera arriba**. También funciona a solas: llegar siempre da premio. Es la única competencia de la app: las ligas, el ranking y los juegos sueltos se unieron aquí, y el resto de la app (entrenar, el plan, las comidas, los duelos, los afiches) la alimenta.

Dónde está en la app: es la portada de **Hoy** (`SummitHero`); tocarla abre `SummitScreen`. También en Menú → Jugar y compartir.

**Regla de diseño: la montaña no se tapa.** La pantalla tiene la montaña, una línea con lo más importante (`summitLine`) y **un** botón según el momento: cobrar lo pendiente → plantar la bandera → pasar la parada → compartir → entrenar. Puestos, mochila, reglas y fichas son hojas que se abren solo si se piden. Nada de tarjetas encima.

## Reglas

Lógica pura en `backend/utils/summit.js` (tests: `backend/tests/summit.test.js`). La altura se lleva como fracción 0..1 (0 = base, 1 = cumbre) y se enseña en metros reales de la montaña.

| Regla | Valor | Constante |
|---|---|---|
| Semana | lunes a lunes, hora de Lima (`leagueService.weekInfo`) | — |
| Lo que sube un día | como mucho el 20 % de la montaña → la cumbre pide **≥ 5 días activos** | `DAY_CAP` |
| Puntos que llenan el día | 150 (≈ 8.000 pasos + un entrenamiento) | `FULL_DAY_POINTS` |
| Sin la pieza del tramo | se sube **a la mitad** en ese tramo (no se detiene) + aviso | `NO_GEAR_FACTOR` |
| Descanso | 2 días seguidos sin entrenar no bajan | `REST_DAYS` |
| Cansancio | desde el 3.er día sin entrenar baja un 4 % al día | `SLIDE` |
| Campamento | no se baja del inicio del tramo más alto alcanzado | `campFloor` |
| Duelo ganado | +3 % cada uno, máximo 5 por semana; perder no baja | `DUEL_BONUS`, `MAX_DUEL_BONUS` |
| Ganador | más alto → quien llegó antes (día) → quien plantó antes su bandera → más puntos | `rankClimbers` |
| Premio por el puesto | 2.000, 1.000 o 500 pasos extra para los tres primeros, si suben al menos 3 personas | `PLACE_BONUS`, `MIN_RACE` |
| Cumbre | planta bandera, ya no baja y cobra 3.000 pasos (una vez por semana; si no lo cobró antes del lunes, tiene toda la semana siguiente) | `SUMMIT_REWARD` |
| Aviso | `trainBy`: último día en que entrenar evita la bajada | `lastRestDay` |

**Puntos del día** (`dayPoints`): los del ranking semanal, pero por día y con los km de todos los deportes — pasos 1 pt/100 (tope 30.000), entrenamiento de gimnasio 50 (máx. 2), prueba personal 15 (máx. 3), cumplir lo de hoy y contárselo al coach 20, jugar un duelo 15 (máx. 3), Sprint 10 (máx. 5; solo apps viejas) y km: correr 20, trail 24, montaña 16, caminar 12, bici 6, natación 80 (tope 50 km/día). La misma salida en vivo e importada cuenta una vez (el mayor por deporte y día).

**El día de hoy nunca cuenta como «sin entrenar»** hasta que termina: nadie baja por no haber entrenado todavía. Los días parados de antes del lunes sí cuentan para el cansancio.

## Paradas

Al final de cada tramo (menos el último) hay una **parada** (`MOUNTAINS[].stops`): se dibuja como una valla en el sendero y, al pasarla, como una carpa. En una parada se espera, **pero no se pierde nada**: lo que entrenas se guarda (`waitingM`) y se sube de golpe al pasar. Mientras esperas no te cansas ni bajas. Se pasa de una de dos formas (`SummitStopScreen`):

1. **Moviéndose**, con el celular en la mano: `jump` (8 saltos), `march` (40 pasos en el sitio) o `balance` (20 s en un pie). Lo cuenta `lib/utils/move_detector.dart` con el acelerómetro: un salto es un vuelo (casi sin peso ≥ 90 ms) seguido del golpe al caer; un paso, un pico de peso con su bajada, máx. uno cada 240 ms; el equilibrio suma mientras no hay sacudidas. Sin sensor (computadora), o si la persona lo prefiere, se juega con el dedo o la barra espaciadora. Quien quiera hacer trampa puede agitar el celular: es a propósito, no vale la pena perseguirlo.
2. **Con una tarea de la app** (`TASKS`): crear un afiche, anotar lo que come, hacer una prueba, contarle al coach, animar a dos personas o entrar a un duelo. Solo se ofrecen las que la cuenta usa. El servidor comprueba todas menos el afiche, que se hace en el celular (`PosterLog`).

Lo pasado se guarda en `SummitStop` (usuario, semana, parada, cómo y día). Las apps sin actualizar no tienen paradas: empiezan la primera vez que una app nueva pide `GET /?stops=1` (`User.summitStopsFrom`), y las que ya quedaron atrás se dan por pasadas, así nadie baja al actualizar.

## Montañas y tramos

Rotan en orden, una por semana (`mountainForWeek`), todas del Perú: Huascarán, Gran Duna (Cerro Blanco, en Nazca), Misti, Montaña Machu Picchu, Vinicunca y Alpamayo. La respuesta trae también el de **la próxima semana** con las piezas que pedirá («Lleva: abrigo, cuerda»).

| Tramo | Pieza (artículo de la tienda) |
|---|---|
| Base | — |
| Calor | `gear_gorro` Gorro y cantimplora · 5.000 |
| Lluvia | `gear_impermeable` Impermeable · 5.000 |
| Frío | `gear_abrigo` Abrigo · 6.000 |
| Nieve | `gear_crampones` Crampones · 8.000 |
| Pared empinada | `gear_cuerda` Cuerda · 8.000 |

**El equipo no hace más fuerte: permite pasar.** Con la pieza se sube normal, nunca más rápido (test «nunca más rápido…»). Se compra con pasos en la billetera (`walletService.CATALOG`, tipo `gear`) y vale **desde el día de la compra** (fecha de la operación en `Wallet.ops`). No se vende por dinero real.

## Avatar

Dibujado por código (`lib/widgets/climber_avatar.dart`, formas planas, sin imágenes):

- **Ropa de la tienda** (`skin_*`): va por encima del color elegido y la ven todos (`look.outfit`). La **estela** (`trail_*`) pinta el camino que ya subiste.
- **Aspecto** (`User.look`): piel (6), cara (5), peinado (6), color de pelo (6) y color de ropa (6). Se elige al crear la cuenta (primera pantalla) y se cambia en Editar perfil (`ClimberLookPicker`). Catálogo en `backend/utils/climberLook.js` ↔ `lib/models/climber_look.dart` (**mantener sincronizados**). `POST /auth/register` y `PUT /auth/profile` aceptan `look`; el usuario lo trae en `user.look`.
- **Forma** (`bodyStage`, 0–4): días con actividad de los últimos 28 → 0–3 días = 0, 4–9 = 1, 10–15 = 2, 16–21 = 3, 22+ = 4. Deja de entrenar y pierde forma sola.
- **Estado**, siempre con buena cara: poniéndole empeño (tramo sin su pieza) o tomando aire (días sin entrenar). Lleva puestas las piezas de la montaña que tiene, y la bandera si hizo cumbre.

El `avatar` de antes (runner/fire/star/crown y los de nivel) sigue existiendo como insignia.

## Quiénes suben conmigo

`summitService.companyOf`: mis amigos aceptados (`Friendship`, hasta 40) y mi grupo de la semana, gente de mi nivel (`ensureMembership` → `LeagueGroup.members`, hasta 20). Cada escalador dice si es `isFriend` o `isRival`. En la app se elige en **Puestos**: «Amigos» o «De mi nivel» (`SummitLive.rivals`, se recuerda en el celular; con menos de dos amigos abre en «De mi nivel»). Lo elegido cambia la tabla y quién sale en la montaña (hasta 12: yo, los tres primeros y los más cercanos, `onMountain`).

Con la gente de mi nivel, al cerrar la semana los primeros ganan puntos de nivel y los últimos pierden algunos (`LEAGUES.md`): desde la semana `2027-W01` ese ranking es la altura en la montaña. Cómo quedaste se cuenta una vez al entrar (`result`, se confirma con `POST /leagues/ack-result`).

- **Animar** (`POST /api/summit/cheer`): uno por persona y día, solo a quien sube en mi montaña. Modelo `SummitCheer`.
- **Retar**: a un amigo abre crear reto (`ArenaCreateScreen(friendId)`); a alguien de tu nivel, Duelos.

## API (`/api/summit`, con login)

| Ruta | Qué hace |
|---|---|
| `GET /?stops=1` | `{ week, mountain {zones[], stops[]}, next, me {frac, altitudeM, zone, stage, todayFilled, canClaim, placeBonus, trainBy, stop {index, title, text, game, goal, waitingM, task} o null…}, lastWeek {key, mountain, reward} o null, result, group {size, promote, demote}, climbers[], gear[], cheers[], rules }`. Sin `stops` responde como antes (apps viejas) |
| `POST /stop {stop, how}` | Pasa la parada: `how` es `game` o el id de la tarea. Devuelve la montaña al día |
| `POST /claim {week?}` | Cobra el premio de la cumbre y el del puesto (`{reward, bonus, position, racers}`) (`applyOp` con clave `summit:<semana>`, tipo `summit_reward`); con `week: 'last'`, el pendiente de la semana pasada. 400 sin cumbre, 409 si ya se cobró |
| `POST /cheer {userId}` | Anima. 403 si no sube en mi montaña, 409 si ya lo animé hoy |

No se guarda el avance (solo las paradas pasadas): se **calcula en cada consulta** a partir de la actividad (28 días) y del equipo, así nunca se desincroniza. Borrar una actividad puede bajar la altura.

## Flutter

```
lib/models/climber_look.dart         → ClimberLook (aspecto, paletas)
lib/models/summit.dart               → SummitState, SummitMountain, SummitZone, SummitClimber, SummitGear
lib/services/summit_api.dart         → SummitApi (current, claim, cheer)
lib/utils/summit_text.dart           → la línea que lo resume, con quién se compite y cuánto sube lo de hoy (pura)
lib/utils/move_detector.dart         → saltos, pasos en el sitio y equilibrio con el acelerómetro (pura)
lib/utils/shop_colors.dart           → colores de la ropa y las estelas de la tienda
lib/widgets/climber_avatar.dart      → ClimberAvatar + ClimberLookPicker
lib/utils/summit_3d.dart             → montaña en 3D: cámara, mallas y reparto de la gente (pura)
lib/widgets/summit_3d_view.dart      → SummitMountain3D (se recorre con el dedo; `preview` para Hoy, `still` para el afiche) y ClimberAvatar3D
lib/services/summit_live.dart        → SummitLive: avance para Inicio y aviso local
lib/widgets/summit_hero.dart         → portada de Hoy: la montaña conmigo de cerca y cuánto subí desde la última vez
lib/screens/summit/summit_screen.dart → SummitScreen
lib/screens/summit/summit_stop_screen.dart → SummitStopScreen (la parada y sus tres retos)
lib/screens/summit/summit_share_screen.dart → SummitPoster (afiche 1080×1920) y compartir
```

**Reparto en el 3D** (`climberAngles`): yo voy en mi sitio del sendero y la montaña abre mirándome; a quienes caerían detrás se los trae a la cara visible. Solo cuando ya no caben quedan «al otro lado».

**Mensajes siempre en positivo.** Todo lo que dice la montaña (`summitLine`, estados, mochila, avisos) cuenta **qué se gana y qué hacer**, nunca qué se pierde: «Con abrigo subes el doble en este tramo», no «Sin abrigo subes a la mitad»; «La montaña te espera. Un entreno hoy y vuelves a subir», no «estás bajando». Las reglas completas (que se baja si se para mucho) solo se explican en «¿Cómo funciona?». Hay una prueba que lo vigila (`summit_test.dart`, «siempre en positivo»).

**Aviso local** (`SummitLive`, solo celular): a las 18:00 de `trainBy`, «La montaña te espera. Muévete un rato hoy y sigues subiendo». Se reprograma al abrir la app y al entrar a La Expedición; no se avisa si la bajada caería el domingo (el lunes cambia la montaña) ni si no hay altura que perder.

Tests: `test/summit_test.dart` (aspecto, reparto, cámara, aviso, portada, puestos y pantalla) y `test/summit_stop_test.dart` (señales de movimiento simuladas y la parada); backend `tests/summit.test.js` (reglas), `tests/summitService.test.js` (servicio con modelos simulados), `tests/summitRace.db.test.js` (paradas, puestos y cierre de semana) y `tests/summitActivity.db.test.js` (consultas contra MongoDB de verdad, con `TEST_MONGODB_URI`).

## Ideas

- Álbum de cumbres: las montañas que ya subiste.
