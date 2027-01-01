# Rango unificado y ranking semanal

> **Desde la semana `2027-W01`** (`RACE_FROM` en `leagueService.js`) el ranking del grupo es la **altura en
> la montaña**: gana quien llega primero. En la app no hay pantalla de ligas: está en La Expedición →
> Puestos → **De mi nivel** ([`EXPEDICION.md`](EXPEDICION.md)). «Liga» ya no se dice en pantalla: se dice
> «tu nivel». Los grupos, el cierre de la semana y los puntos de nivel que se ganan o pierden siguen
> igual. `/api/leagues` se mantiene para las apps sin actualizar.

**Desde dic 2026 hay un solo rango** (`services/xpService.js`):

- **Puntos** = actividad (pasos/10, gimnasio, Sprint y km: correr 100/km,
  trail 120, caminar 60, montaña 80, bici 30, nadar 400) + `User.rankAdjust`
  (lo ganado o perdido en el ranking semanal y, más adelante, en los duelos).
  Nunca bajan de 0. Si el mismo día hay una carrera en vivo y una de Strava,
  cuenta el mayor de los dos totales.
- **Nivel** sale de los puntos (`xpForLevel`). **Liga = tramo de 10 niveles**:
  0-9 Bronce, 10-19 Plata, 20-29 Oro, 30-39 Platino, 40-49 Diamante, 50+ Leyenda.
- Las recompensas y el título dependen de `User.bestLevel`: no se pierden al
  bajar de nivel.
- **Ranking semanal**: grupos de hasta 20 de la misma liga (la de tu nivel al
  entrar la semana). Al cerrar, la zona alta gana `+25 %` del tramo de su nivel
  y la zona baja (o una semana con 0 puntos) pierde `15 %`
  (`weeklyPointsDelta`, guardado en `LeagueMembership.pointsDelta`). Ya no se
  sube ni baja de división por la semana: la liga cambia cuando cambia el nivel.
  Los km semanales incluyen las sesiones de Strava/GPX además de las carreras en vivo.

Lo de abajo describe la mecánica del ranking semanal (grupos, semanas, puntos
de la semana); donde dice ascenso/descenso, hoy significa ganar o perder puntos.

## Archivos

| Capa | Archivo |
|---|---|
| Modelo | `backend/models/LeagueGroup.js` — `{ week, division, seq, members[], finalized, finalizedAt }` |
| Modelo | `backend/models/LeagueMembership.js` — `{ user, week, weekStart, division, group, joinedAt, finalPoints, finalRank, result, nextDivision, resultSeen }` |
| Lógica | `backend/services/leagueService.js` (semanas, puntos, zonas, unión y cierre perezosos) |
| Rutas | `backend/routes/leagues.js` → `/api/leagues` |
| Flutter | `lib/services/league_service.dart`, `lib/providers/league_provider.dart` |
| UI | `lib/screens/leagues/league_screen.dart` (`LeagueScreen()`), `lib/widgets/league_summary_card.dart` (`LeagueSummaryCard()`), `lib/widgets/league_division_badge.dart` |

Ambos widgets públicos no reciben argumentos y toman el token de `AuthProvider` en un post-frame callback (no dependen de `main_shell`).

## Divisiones

`0 Bronce · 1 Plata · 2 Oro · 3 Platino · 4 Diamante · 5 Leyenda`. Usuarios nuevos empiezan en Bronce.

## Semana

- Semana ISO, lunes 00:00 → lunes siguiente 00:00 en **America/Lima** (UTC-5 fijo; Perú no usa horario de verano). Clave `YYYY-Www` (año ISO, p. ej. `2026-W47`; `2027-01-01` pertenece a `2026-W53`).
- Workouts, partidas de Sprint y carreras en vivo se filtran por instante (`[weekStart, weekEnd)`); los topes "por día" usan el día de Lima (`$dateToString` con `timezone: '-05:00'`).
- **Pasos**: `routes/steps.js` guarda `StepEntry.date` como medianoche *local del servidor* (`setHours(0,0,0,0)`). Por eso la ventana de pasos usa los mismos días calendario lunes..domingo, construidos como medianoche local del servidor, para no perder el lunes cuando el servidor está en UTC.

## Puntos (solo lectura sobre datos existentes)

| Fuente | Regla | Tope |
|---|---|---|
| Pasos (`StepEntry`) | 1 pt cada 100 pasos | 30,000 pasos/día |
| Gimnasio (`Workout`) | 50 pts por entrenamiento | 2 por día |
| Sprint (`GameScore`) | 10 pts por partida | 5 por día (además del límite de intentos del juego) |
| Carreras en vivo (`TrackingSession`, `status: 'completed'`, por `endedAt`) | 20 pts por km (`floor(km × 20)`) | 50 km por carrera |
| Pruebas personales (`SkillAttempt`, ver docs/FRIENDS.md) | 15 pts por intento | 3 por día |

**Dedupe de pasos**: el mismo día puede estar registrado en varios retos (son los mismos pasos del podómetro, `StepEntry` es único por `user+challenge+date`). Se toma el **máximo** por `(usuario, día)`, no la suma. Luego se aplica el tope diario y se suma la semana. Puntos de pasos = `floor(pasosSemana / 100)`.

Cálculo: 5 agregaciones por grupo (todas con `user: { $in: miembros }`), usando los índices existentes `{user, challenge, date}`, `{user, date}`, `{user, createdAt}`, `{runner, status}`. Caché en memoria por grupo de 15 s (`LEAGUE_CACHE_MS`, `0` la desactiva).

## Zonas y resultado

Con `n` = tamaño del grupo:

- Ascienden: top `min(5, max(1, floor(n/4)))` — nadie asciende desde Leyenda.
- Descienden: últimos `min(5, floor(n/4))` si `n ≥ 4` — nadie desciende desde Bronce.
- Para ascender hay que tener **> 0 puntos**. Fuera de Bronce, terminar con **0 puntos** también baja (inactividad).
- Desempate: más puntos → quien se unió antes a la semana → id de usuario.
- Grupo de 20: 5 suben / 5 bajan. Grupo de 3 en Bronce: 1 sube.
- Saltarse semanas sin abrir la liga no penaliza: se usa el `nextDivision` de la última semana jugada.

## Unión perezosa (sin cron)

`GET /current` → si el usuario no tiene membresía en la semana:
1. Toma su última membresía anterior; si no está cerrada, cierra ese grupo (ver abajo).
2. Crea `LeagueMembership` (único `{user, week}`) en `nextDivision` (o Bronce).
3. Entra atómicamente a un grupo con cupo (`findOneAndUpdate` con `members.19: {$exists: false}` + `$addToSet`). Si todos están llenos crea el grupo `seq + 1`; el índice único `{week, division, seq}` hace que peticiones concurrentes no creen grupos de más (el perdedor reintenta y entra al grupo nuevo).

## Cierre perezoso e idempotente

La primera petición de un miembro en una semana nueva (o `GET /history`) congela el grupo anterior: calcula puntos/ranking y escribe `finalPoints, finalRank, result, nextDivision` con filtro `result: null` (un resultado congelado nunca se reescribe, aunque lleguen pasos tardíos de esa semana), y marca `LeagueGroup.finalized`. Grupos cuyos miembros nunca vuelven quedan sin cerrar, sin efecto.

El resultado se muestra una vez: `pendingResult` (más reciente con `resultSeen: false`) → la app muestra la celebración → `POST /ack-result`.

## API `/api/leagues` (auth)

| Ruta | Respuesta |
|---|---|
| `GET /current` | `{ week, timezone, weekStart, weekEnd, serverNow, timeRemainingMs, division, divisions[], group: {id, size, maxSize, promoteCount, demoteCount}, pointsRules, me, standings[], pendingResult }`; cada fila: `{ userId, username, displayName, avatar, level, points, rank, zone: promote|stay|demote, isMe, breakdown: {steps:{value,points}, workouts:{count,points}, games:{count,points}, runs:{km,points}, total} }` |
| `GET /history` | `{ history: [{ week, weekStart, current, division, newDivision, finalRank, finalPoints, result, groupSize }] }` (12 semanas) |
| `POST /ack-result` | body `{ week? }` (sin `week` marca todas) → `{ acknowledged }` |

## Tests

Header `x-test-now: <ISO>` reemplaza el "ahora" **solo con `NODE_ENV=test`**. E2E (backend real + mongodb-memory-server): `scratchpad/e2e/leagues_e2e.js <ruta-backend>` — semanas ISO/Lima, dedupe y topes, ranking, 23 uniones concurrentes (20 + 3), cierre y promoción/descenso en 2 semanas, idempotencia con datos tardíos, ack.
