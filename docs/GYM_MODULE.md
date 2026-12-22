# Módulo Gimnasio

## Visión General

El módulo de gimnasio es independiente del sistema de pasos. Permite crear rutinas de ejercicios, ejecutarlas con un cronómetro real (basado en `DateTime.now()`) y llevar un registro de la racha semanal de entrenamiento.

---

## Modelos Backend

### Exercise (`backend/models/Exercise.js`)

```javascript
{
  name:        String,      // "Flexiones de Brazos"
  category:    String,      // "warmup" | "strength" | "cardio" | "flexibility"
  imageUrl:    String,      // URL pública del GIF del ejercicio
  defaultSets: Number,      // 3
  defaultReps: String,      // "12" o "30s"
  restTime:    Number,      // segundos de descanso (60)
  description: String       // texto breve de cómo se hace
}
```

Hay **1,327+ ejercicios** sincronizados desde la **WorkoutX API** (`api.workoutxapp.com/v1`) con GIFs animados, más **322 ejercicios predefinidos en español** del seed.
- Seed local: `npm run seed`
- Sync desde WorkoutX: `npm run sync-exercises` (manual, no se ejecuta automáticamente)

### Routine (`backend/models/Routine.js`)

```javascript
{
  user:      ObjectId,       // dueño de la rutina
  name:      String,         // "Full Body", "Push Pull", etc.
  exercises: [{
    exercise: ObjectId,      // ref a Exercise
    sets:     Number,        // 3
    reps:     String,        // "10" o "30s"
    restTime: Number,        // segundos
    order:    Number,        // posición en la rutina
    repsMin:  Number,        // rango para la progresión (null → se deriva de reps)
    repsMax:  Number,        // con rango, reps se guarda también como "6-10"
    incrementKg: Number      // salto de peso (default 2.5)
  }],
  isWarmup:  Boolean         // true = aparece en sección calentamiento
}
```

### Workout (`backend/models/Workout.js`)

```javascript
{
  user:      ObjectId,
  routine:   ObjectId,       // null si fue workout libre
  routineName: String,
  date:      Date,
  duration:  Number,         // segundos totales
  exercises: [{
    exercise:      ObjectId,
    exerciseName:  String,
    setsCompleted: Number,   // con setLogs, lo calcula el servidor
    repsCompleted: String,
    weightKg:      Number,   // peso máximo (PR y logros)
    setLogs: [{ weightKg, reps, seconds, rir }]  // series reales (opcional)
  }]
}
```

### ExerciseProgress (`backend/models/ExerciseProgress.js`)

Estado de progresión por usuario y ejercicio. Índice único `{ user: 1, exercise: 1 }`.

```javascript
{
  user, exercise, exerciseName,
  currentWeightKg,   // peso base; 0 = sin calibrar
  previousWeightKg,  // para volver atrás (R5)
  currentSeconds,    // ejercicios por tiempo
  unit: 'kg' | 'lb', // solo visualización, se recuerda por ejercicio
  loadNote,          // "por lado", "por mancuerna"...
  status: 'calibrating' | 'progressing' | 'bridge',
  bridgeTargetKg, bridgeHeavySets, stallCount,
  lastSession: { date, weightKg, reps: [Number] },
  next: { action, weightKg, targetReps, heavySets, baseWeightKg, targetSeconds, message }
}
```

---

## Endpoints API

| Método | Endpoint | Descripción |
|---|---|---|
| GET | `/api/gym/exercises?category=` | Lista de ejercicios (filtro opcional) |
| GET | `/api/gym/exercises/:id` | Detalle de ejercicio |
| POST | `/api/gym/routines` | Crear rutina |
| GET | `/api/gym/routines?isWarmup=` | Mis rutinas |
| GET | `/api/gym/routines/:id` | Detalle de rutina |
| PUT | `/api/gym/routines/:id` | Editar rutina |
| DELETE | `/api/gym/routines/:id` | Eliminar rutina |
| POST | `/api/gym/workouts` | Registrar sesión. Acepta `routineId` y por ejercicio `setLogs` + `prescription`; responde `progression[]` |
| GET | `/api/gym/progress?exerciseIds=a,b` | Estado y sugerencia vigente por ejercicio |
| PUT | `/api/gym/progress/:exerciseId` | Ajuste manual: `currentWeightKg` (reinicia puente y estancamiento), `unit`, `loadNote` |
| GET | `/api/gym/streak` | Racha de semanas |
| GET | `/api/gym/workouts?limit=` | Historial de entrenamientos |

---

## Progresión de carga (doble progresión)

Motor puro en `backend/services/progressionService.js` (`computeNext(prescription, state, session)`), tests en `backend/tests/progressionService.test.js` (`npm test`). Corre en `POST /workouts` tras guardar; un fallo del motor no impide guardar el workout. La prescripción sale de `exercises[].prescription` (lo usado hoy), si no de la rutina (`routineId`), si no de `setLogs`/`repsCompleted`. Versiones antiguas sin `setLogs`: sesión aproximada solo si `repsCompleted` es numérico y hay peso.

| # | Regla |
|---|---|
| R1 | Base: sin calibrar, la base es la serie con 2-3 reps en reserva (`rir`) o el mayor peso que llegó a `repsMin`. Si no se puede, sugiere un escalón menos (`calibrate`). |
| R2 | Rango `repsMin`-`repsMax` por ejercicio (o derivado de `reps`: `"10"` → 10-10). |
| R3 | Todas las series ≥ `repsMax` → peso + incremento, objetivo vuelve a `repsMin`. |
| R4 | Si no → mismo peso, objetivo = la serie más baja + 1. |
| R5 | Primera serie < `max(5, repsMin - 2)` → volver al peso anterior. |
| R6 | Salto > 20 % → puente: 1 serie pesada; +1 cada vez que la última pesada llega a la tolerancia; con todas pesadas el peso nuevo es la base. |
| R7 | 2 sesiones seguidas, mismo peso, sin sumar reps totales → bajar 10 % (redondeado) y volver a subir. |
| R8 | Por tiempo (`"45s"`): todas las series completas → +5 s. |
| R9 | Siempre en kg; `unit` es solo visualización. |
| R10 | La progresión va por `exerciseId` (cada máquina = un ejercicio). |

Acciones: `calibrate`, `increase`, `hold`, `bridge`, `decrease`, `deload`. Todo peso se redondea al incremento. Si el usuario usa otro peso del sugerido, manda lo que hizo de verdad.

Flutter: `WorkoutScreen` carga `GET /progress` al abrir, precarga el peso por serie (en puente, las primeras `heavySets` con el peso nuevo), muestra "Objetivo de hoy" (`Selector<GymProvider, ExerciseProgress?>`), registra reps por serie (precargadas con el objetivo), pregunta reps en reserva mientras calibra y muestra "Próxima sesión" al terminar. El rango y el incremento se editan en `RoutineBuilderScreen`; la base se ajusta en `ExerciseDetailSheet` ("Tu progresión").

---

## Racha Semanal (Streak)

Se calcula así:
1. Se obtienen todos los `Workout` del usuario ordenados por fecha descendente
2. Se calcula el inicio de la semana actual (lunes)
3. Se verifica si hay un workout en la semana actual
4. Se retrocede semana por semana hasta encontrar una sin workout
5. Cada semana con al menos un workout suma 1 a la racha

Endpoint: `GET /api/gym/streak`

Respuesta:
```json
{
  "streak": 5,
  "currentWeekChecked": true,
  "weekStart": "2026-07-13T00:00:00.000Z"
}
```

---

## Temporizador Real (WorkoutTimer)

### Problema que resuelve

Muchas apps de fitness tienen temporizadores imprecisos porque cuentan "ticks" de `Timer.periodic`, que se atrasan cuando el celular está bloqueado o la app en background.

### Solución implementada

El timer guarda **la hora en que termina** (`endsAt`) y cada 200 ms solo refresca la UI con `endsAt - DateTime.now()`. En pausa guarda los milisegundos que faltan; al reanudar calcula un `endsAt` nuevo. Así el tiempo es correcto con el celular bloqueado, la app en segundo plano o **después de que Android cierre la app**: `WorkoutTimer(endsAt:, pausedRemaining:)` retoma una cuenta atrás guardada y `onStateChanged(endsAt, remaining)` avisa a la pantalla para guardarla.

### Funcionalidades del timer

- **Iniciar / Pausar / Reanudar** (sin `autoStart` muestra INICIAR y "LISTO")
- **Saltar** (texto configurable con `skipLabel`; en ejercicios por tiempo es "TERMINÉ")
- **Alarma**: vibración + beep al terminar (usando `audioplayers`)
- **Auto-descanso**: al completar una serie, empieza el descanso

### Cuenta atrás en ejercicios por tiempo

Los ejercicios con reps tipo `45s` (`RoutineExercise.isTimed`) muestran la tarjeta **CUENTA ATRÁS** (objetivo, anillo, Iniciar/Pausar/Terminé). Al llegar a cero vibra, suena, dice "¡Tiempo!" por voz y marca la serie sola (luego viene el descanso). Si se toca "Terminé" o "Completar serie" antes, se registran los segundos hechos. El `setLog.seconds` guarda los segundos reales (`_setSeconds`), no solo el objetivo.

### Entrenamiento que sobrevive al cierre de la app

Android cierra apps en segundo plano a los pocos minutos (sobre todo Xiaomi/Samsung/Huawei). Para no perder el progreso (`lib/services/active_workout_store.dart`):

- `WorkoutScreen` guarda una foto completa (`ActiveWorkout`: rutina, ejercicio y serie actual, series hechas, pesos, reps, RIR, segundos, unidades, calibración, XP, inicio, fin del descanso y de la cuenta atrás) en SharedPreferences (`gym_active_workout_v1`) con cada cambio (`setState` sobrescrito, máx. 1 vez/s) y **al instante** al pasar a segundo plano (`WidgetsBindingObserver`).
- Todos los tiempos son horas reales (inicio, `restEndsAt`, `timedEndsAt`): al volver, el reloj total, el descanso y la cuenta atrás siguen como si nada.
- Retomar (`lib/screens/gym/active_workout_resume.dart`): diálogo al abrir la app (`MainShell`), aviso **Entrenamiento en curso** arriba de Gimnasio (Continuar / Descartar) y, al empezar otra rutina con uno a medias, pregunta Continuar ese / Empezar nuevo (`startWorkoutSafely`).
- Salir con la X o el gesto atrás (`PopScope`) pregunta: Seguir entrenando / Salir y continuar después / Terminar y guardar lo hecho / Descartar.
- Se borra solo cuando el servidor confirma el `POST /gym/workouts`; si falla, la pantalla final muestra **Reintentar** y queda guardado. Los guardados de más de 18 h se descartan.

### Avisos con la app cerrada y audio que no corta tu música

`lib/services/workout_alerts.dart` (usa `flutter_local_notifications`, ya instalado; ids 9000–9009):
- Al pasar a segundo plano: notificación fija con la **cuenta atrás del descanso** (cronómetro del sistema, se ve en la barra y en la pantalla bloqueada) o el reloj del entrenamiento; tocarla vuelve al entrenamiento (`payload: 'workout'` → `MainShell`).
- **Aviso programado con sonido** al terminar el descanso o la cuenta atrás ("¡Descanso terminado! Sigue: serie 3 de Sentadilla"). Suena aunque Android haya cerrado la app. Alarma exacta si hay permiso (`SCHEDULE_EXACT_ALARM`, se pide una vez con explicación al primer entrenamiento); si no, aproximada.
- Al volver a la app, terminar o descartar se cancelan.
- **Audio sin cortar**: el pitido (`audioplayers` con `AndroidAudioFocus.gainTransientMayDuck` / iOS `duckOthers + mixWithOthers`), la voz (`flutter_tts` `speak(focus: true)`, categoría iOS con `duckOthers`) y la notificación (uso `notification`) **bajan el volumen** de la música un momento; ya no la pausan.

### Wakelock

```dart
// En WorkoutScreen.initState:
WakelockPlus.enable();   // Mantiene pantalla encendida

// En WorkoutScreen.dispose:
WakelockPlus.disable();  // Libera cuando se sale
```

---

## Importar / exportar rutinas en CSV

Botón «⇅ Importar» junto a «GIMNASIO» → **importar con tu IA** (copias un prompt, pegas la
respuesta; trae gym + plan de carrera + series en un solo pegado, ver `docs/PANEL.md` fase 4),
importar un .csv, exportar mis rutinas o descargar la plantilla
(`lib/screens/gym/routine_import_screen.dart`; el formato queda tras «Ver formato»). La lógica de
vista previa y guardado está en `backend/services/routineImport.js` (la usan
`POST /api/gym/routines/import` y `POST /api/import`).

**Formato** (`backend/services/routineCsv.js`): una fila por ejercicio. Columnas reconocidas por
encabezado (en español o inglés): `Rutina`, `Ejercicio`/`Nombre`, `Series`, `Repeticiones`,
`Peso`, `Descanso`, `Notas`. Separador `;`, `,`, tab o `|` (se detecta); sin encabezado se toma
`Nombre, Repeticiones, Peso, Series, Descanso`. También vale texto pegado
«Sentadilla - 4x8 - 60 kg». Las rutinas se separan con la columna `Rutina` o con líneas
`# Pierna` / `Rutina: Pierna`.

- Repeticiones: `10`, `8-12` (→ `repsMin/repsMax`), `4x10` (series × reps), `45s`, `al fallo`.
- Peso: `60`, `60 kg`, `135 lb` (→ kg), `corporal` (0 kg), `20 c/lado` (nota «por lado»),
  `12 c/u` («por mancuerna»).
- Máx. 200 KB, 20 rutinas, 50 ejercicios por rutina, 300 filas.

**Búsqueda del ejercicio**: el nombre se traduce con un diccionario español→inglés de gym
(`ES_EN`, más equivalencias como press militar ↔ overhead press) y se compara con el catálogo
con imagen (coeficiente de Dice por palabras; bonus si coinciden todas). Confianza `high`
(≥ 0,7), `low` (≥ 0,45, se muestra «¿Es este?») o `none`. Lo que no se encuentra se guarda con
el nombre del usuario y id `custom_<nombre>` (sin imagen; el entrenamiento lo admite).

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/api/gym/routines/template` | `{csv, filename}` de ejemplo |
| GET | `/api/gym/routines/export?ids=a,b` | `{csv, filename, count}`; todas si no hay ids; incluye el peso actual (`ExerciseProgress`) |
| POST | `/api/gym/routines/import` | `{text, defaultName?, defaultUnit?: kg\|lb, preview?, choices?}`; `choices["ri:fila"]` = `{exerciseId, exerciseName}` \| `{custom: true}` \| `{skip: true}`. Con `preview` devuelve filas con `exercise {id, name, imageUrl}`, `confidence` y `suggestions`; sin él crea las rutinas («Nombre (2)» si ya existe) y deja el peso en la progresión de carga |

La app siempre previsualiza antes de guardar: el usuario puede cambiar el ejercicio
(sugerencias + búsqueda en el catálogo), dejarlo sin imagen u omitir la fila.

---

## Pantallas Flutter del Módulo Gym

| Archivo | Widget | Descripción |
|---|---|---|
| `lib/screens/gym/gym_screen.dart` | GymScreen | Tab principal: racha, acciones, lista rutinas |
| `lib/screens/gym/exercise_library_screen.dart` | ExerciseLibraryScreen | Grid ejercicios con filtros, modo selección |
| `lib/screens/gym/routine_builder_screen.dart` | RoutineBuilderScreen | Crear/editar rutina, elegir ejercicios, configurar |
| `lib/screens/gym/workout_screen.dart` | WorkoutScreen | Ejecutar rutina paso a paso con timer |
| `lib/screens/gym/routine_import_screen.dart` | RoutineImportScreen | Importar CSV con vista previa e imágenes; exportar y plantilla |
| `lib/widgets/workout_timer.dart` | WorkoutTimer | Cuenta atrás por hora real (descanso y ejercicios por tiempo) |
| `lib/services/active_workout_store.dart` | ActiveWorkoutStore | Guarda el entrenamiento en curso en el teléfono |
| `lib/screens/gym/active_workout_resume.dart` | ActiveWorkoutBanner | Retomar/descartar el entrenamiento guardado |

---

## Paquetes Flutter Nuevos

| Paquete | Propósito |
|---|---|
| `wakelock_plus` | Mantener pantalla encendida durante el workout |
| `audioplayers` | Reproducir sonido de alarma al terminar timer |
