# Duelos (repeticiones contadas con la cámara)

Series de **60 s** de flexiones, sentadillas, abdominales o saltos de tijera
contra alguien de **tu liga** (la de tu nivel, ver `docs/LEAGUES.md`). El que
hace más repeticiones gana puntos de rango y el que pierde resta; un empate no
cambia nada. Diseño propio de la app (no imita ningún juego).

## Modos

- **Buscar rival (diferido)**: si hay un reto abierto de tu liga con ese
  ejercicio, lo aceptas, ves la marca a batir y tienes 15 min para hacer tu
  serie (si no, pierdes). Si no hay, haces tu serie y queda abierta 24 h.
  Nadie lo acepta → vence sin puntos. Puedes retirarlo mientras esté abierto.
- **En vivo**: si alguien de tu liga busca el mismo ejercicio en los últimos
  45 s, se emparejan y los dos empiezan a la misma hora del servidor (cuenta
  atrás de 10 s). Las marcas se ven al final. Quien no envía su serie a tiempo
  cuenta 0.

## Puntos

`stake(nivel) = max(20, 5 % de 1000·(nivel+1))`: el ganador suma el de su nivel
y el perdedor resta el del suyo (`User.rankAdjust`, nunca por debajo de 0
puntos). Para que no se regalen puntos: máximo 10 duelos por día y no se repite
rival en 12 h.

## La cámara

- `lib/services/pose_source.dart`: cámara frontal + ML Kit Pose Detection
  (`google_mlkit_pose_detection`), todo en el teléfono: no se graba ni se sube
  video. Solo Android e iOS (iOS 15+); en web/escritorio la serie no se puede hacer.
- `lib/utils/rep_counter.dart` (puro, con pruebas): mide el codo (flexiones),
  la rodilla (sentadillas), la cadera (abdominales) o la apertura de brazos y
  piernas (saltos de tijera). Cuenta una repetición al completar el recorrido,
  con histéresis y un mínimo de 400 ms entre repeticiones. Hay que partir de la
  posición inicial y el cuerpo debe verse (si no, avisa «No te veo completo»).
- La app envía `{verified: true, reps, repTimes}`. El backend
  (`utils/duels.js · validateSet`) rechaza series sin cámara, con más
  repeticiones de las creíbles en 60 s o con repeticiones demasiado seguidas.

## Archivos

| Capa | Archivo |
|---|---|
| Modelo | `backend/models/Duel.js` |
| Reglas | `backend/utils/duels.js` (`validateSet`, `stake`, `outcome`, `lapse`) |
| Rutas | `backend/routes/duels.js` → `/api/duels` (`GET /`, `POST /find`, `POST /`, `POST /live`, `GET /:id`, `POST /:id/play`, `POST /:id/cancel`) |
| App | `lib/screens/duels/duels_screen.dart`, `lib/screens/duels/rep_session_screen.dart`, `lib/services/duels_api.dart` |

Los vencimientos se aplican al leer (perezoso) y el reparto de puntos es
idempotente (`settled`). Al borrar la cuenta se borran sus duelos.
