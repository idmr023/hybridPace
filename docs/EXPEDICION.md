# La Expedición (la montaña de la semana)

Cómo se nombra: **La Expedición** es la competencia; cada semana lleva el nombre de su montaña («Expedición Huascarán», `SummitMountain.expedition`); **la montaña** es lo que se sube y **la cumbre**, la meta. En el código y la API sigue siendo `summit`.

Una montaña por semana que se sube **entrenando**. En la montaña salen tus amigos (y, si son pocos, tu grupo de liga), cada uno a su altura. No es de suma cero: **todos pueden hacer cumbre**.

Dónde está en la app: Inicio → tarjeta de la expedición (`SummitHomeCard`), y Perfil → Comunidad → «La Expedición» (`SummitScreen`).

## Reglas

Lógica pura en `backend/utils/summit.js` (tests: `backend/tests/summit.test.js`). La altura se lleva como fracción 0..1 (0 = base, 1 = cumbre) y se enseña en metros reales de la montaña.

| Regla | Valor | Constante |
|---|---|---|
| Semana | lunes a lunes, hora de Lima (la misma de las ligas: `leagueService.weekInfo`) | — |
| Lo que sube un día | como mucho el 20 % de la montaña → la cumbre pide **≥ 5 días activos** | `DAY_CAP` |
| Puntos que llenan el día | 150 (≈ 8.000 pasos + un entrenamiento) | `FULL_DAY_POINTS` |
| Sin la pieza del tramo | se sube **a la mitad** en ese tramo (no se detiene) + aviso | `NO_GEAR_FACTOR` |
| Descanso | 2 días seguidos sin entrenar no bajan | `REST_DAYS` |
| Cansancio | desde el 3.er día sin entrenar baja un 4 % al día | `SLIDE` |
| Campamento | no se baja del inicio del tramo más alto alcanzado | `campFloor` |
| Duelo ganado | +3 % cada uno, máximo 5 por semana; perder no baja | `DUEL_BONUS`, `MAX_DUEL_BONUS` |
| Cumbre | planta bandera, ya no baja y cobra 3.000 pasos (una vez por semana; si no lo cobró antes del lunes, tiene toda la semana siguiente) | `SUMMIT_REWARD` |
| Aviso | `trainBy`: último día en que entrenar evita la bajada | `lastRestDay` |

**Puntos del día** (`dayPoints`): los del ranking semanal, pero por día y con los km de todos los deportes — pasos 1 pt/100 (tope 30.000), entrenamiento de gimnasio 50 (máx. 2), Sprint 10 (máx. 5), prueba personal 15 (máx. 3) y km: correr 20, trail 24, montaña 16, caminar 12, bici 6, natación 80 (tope 50 km/día). La misma salida en vivo e importada cuenta una vez (el mayor por deporte y día).

**El día de hoy nunca cuenta como «sin entrenar»** hasta que termina: nadie baja por no haber entrenado todavía. Los días parados de antes del lunes sí cuentan para el cansancio.

## Montañas y tramos

Rotan en orden, una por semana (`mountainForWeek`), todas del Perú: Huascarán, Gran Duna (Cerro Blanco, en Nazca), Misti, Montaña Machu Picchu, Vinicunca y Alpamayo. La respuesta trae también el de **la próxima semana** con las piezas que pedirá («Lleva: abrigo, cuerda»).

| Tramo | Pieza (artículo de la tienda) | Sin ella el avatar… |
|---|---|---|
| Base | — | — |
| Calor | `gear_gorro` Gorro y cantimplora · 5.000 | suda |
| Lluvia | `gear_impermeable` Impermeable · 5.000 | se empapa |
| Frío | `gear_abrigo` Abrigo · 6.000 | tirita |
| Nieve | `gear_crampones` Crampones · 8.000 | resbala |
| Pared empinada | `gear_cuerda` Cuerda · 8.000 | resbala |

**El equipo no hace más fuerte: permite pasar.** Con la pieza se sube normal, nunca más rápido (test «nunca más rápido…»). Se compra con pasos en la billetera (`walletService.CATALOG`, tipo `gear`) y vale **desde el día de la compra** (fecha de la operación en `Wallet.ops`). No se vende por dinero real.

## Avatar

Dibujado por código (`lib/widgets/climber_avatar.dart`, formas planas, sin imágenes):

- **Aspecto** (`User.look`): piel (6), cara (5), peinado (6), color de pelo (6) y color de ropa (6). Se elige al crear la cuenta (primera pantalla) y se cambia en Editar perfil (`ClimberLookPicker`). Catálogo en `backend/utils/climberLook.js` ↔ `lib/models/climber_look.dart` (**mantener sincronizados**). `POST /auth/register` y `PUT /auth/profile` aceptan `look`; el usuario lo trae en `user.look`.
- **Forma** (`bodyStage`, 0–4): días con actividad de los últimos 28 → 0–3 días = 0, 4–9 = 1, 10–15 = 2, 16–21 = 3, 22+ = 4. Deja de entrenar y pierde forma sola.
- **Estado**: sufriendo (tramo sin su pieza) o cansado (bajando). Lleva puestas las piezas de la montaña que tiene, y la bandera si hizo cumbre.

El `avatar` de antes (runner/fire/star/crown y los de nivel) sigue existiendo como insignia.

## Quiénes suben conmigo

`summitService.companyOf`: mis amigos aceptados (`Friendship`, hasta 40). Con menos de 5 amigos se completa con mi grupo de liga de la semana (`ensureMembership` → `LeagueGroup.members`) hasta 20 personas.

- **Animar** (`POST /api/summit/cheer`): uno por persona y día, solo a quien sube en mi montaña. Modelo `SummitCheer`.
- **Retar**: a un amigo abre crear reto (`ArenaCreateScreen(friendId)`); a alguien de la liga, Duelos. La pantalla propone a quien va **justo arriba**.

## API (`/api/summit`, con login)

| Ruta | Qué hace |
|---|---|
| `GET /` | `{ week, mountain {zones[]}, next, me {frac, altitudeM, zone, stage, warnings[], todayFilled, canClaim, trainBy…}, lastWeek {key, mountain, reward} o null, climbers[], gear[], rival, cheers[], rules }` |
| `POST /claim {week?}` | Cobra el premio de la cumbre (`applyOp` con clave `summit:<semana>`, tipo `summit_reward`); con `week: 'last'`, el pendiente de la semana pasada. 400 sin cumbre, 409 si ya se cobró |
| `POST /cheer {userId}` | Anima. 403 si no sube en mi montaña, 409 si ya lo animé hoy |

No se guarda el avance: se **calcula en cada consulta** a partir de la actividad (28 días) y del equipo, así nunca se desincroniza. Borrar una actividad puede bajar la altura.

## Flutter

```
lib/models/climber_look.dart         → ClimberLook (aspecto, paletas)
lib/models/summit.dart               → SummitState, SummitMountain, SummitZone, SummitClimber, SummitGear
lib/services/summit_api.dart         → SummitApi (current, claim, cheer)
lib/utils/summit_layout.dart         → geometría de la montaña y reparto de escaladores (pura)
lib/widgets/climber_avatar.dart      → ClimberAvatar + ClimberLookPicker
lib/widgets/summit_mountain.dart     → SummitMountainView (tramos, sendero, campamentos, escaladores)
lib/utils/summit_3d.dart             → montaña en 3D: cámara, mallas y reparto de la gente (pura)
lib/widgets/summit_3d_view.dart      → SummitMountain3D (gira al arrastrar) y ClimberAvatar3D
lib/services/summit_live.dart        → SummitLive: avance para Inicio y aviso local
lib/widgets/summit_home_card.dart   → tarjeta de Inicio: dónde vas, tus amigos y quién está arriba
lib/screens/summit/summit_screen.dart → SummitScreen
lib/screens/summit/summit_share_screen.dart → SummitPoster (afiche 1080×1920) y compartir
```

**Reparto en el 3D** (`climberAngles`): yo voy en mi sitio del sendero y la montaña abre mirándome; a quienes caerían detrás se los trae a la cara visible. Solo cuando ya no caben quedan «al otro lado».

**Aviso local** (`SummitLive`, solo celular): a las 18:00 de `trainBy`, «Si hoy no entrenas, mañana empieza a bajar». Se reprograma al abrir la app y al entrar a La Expedición; no se avisa si la bajada caería el domingo (el lunes cambia la montaña) ni si no hay altura que perder.

Tests: `test/summit_test.dart` (aspecto, geometría, reparto, aviso, modelos y pantalla); backend `tests/summit.test.js` (reglas), `tests/summitService.test.js` (servicio con modelos simulados) y `tests/summitActivity.db.test.js` (consultas contra MongoDB de verdad, con `TEST_MONGODB_URI`).

## Ideas

- Álbum de cumbres: las montañas que ya subiste.
