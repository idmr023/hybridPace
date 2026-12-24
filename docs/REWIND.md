# Rewind (resumen del año)

«Tu Rewind 2026», «Tu Rewind 2027»…: historias a pantalla completa con el año de cada usuario y una tarjeta 9:16 para compartir.

## Cuándo y quién

- **Temporada:** del 1 de diciembre al 31 de enero, hora de Perú. En diciembre se ve el año que termina; en enero, el anterior. De febrero a noviembre no aparece la entrada (`currentRewindYear`). Los años pasados se pueden pedir siempre por `GET /api/rewind/:year`. La primera edición es 2026 (`FIRST_YEAR`).
- **Quién:** cualquier cuenta con al menos 1 actividad en el año (carrera de la app, sesión de Strava/.gpx/manual o entreno de gimnasio) o 7 días con pasos. Si no, `rewind: null` y la app no muestra nada.
- No hace falta hacer nada cada año: el año sale solo de la fecha.

## Qué cuenta

`backend/services/rewind.js` (lógica pura) y `backend/routes/rewind.js` (consultas):

- Carreras de la app completadas y no eliminadas, sin las salas «Prueba simulada» del simulador de GPS.
- `TrainingSession` (Strava, .gpx, manual) sin repetir las que ya están como carrera de la app (`sameActivity` de `services/weekCalendar.js`).
- `Workout` (gimnasio): volumen = peso × reps de las series reales (sin calentamiento); ejercicio del año sin contar calentamientos ni movilidad.
- `DailyStepCredit` (pasos por día), `RunRecord` (récords hechos ese año, también los superados después), ánimos de espectadores en sus carreras del año (`LiveMessage` `powerUp`).
- Equivalencias: km → viaje por carretera desde Lima (aprox., `PERU_TRIPS`); volumen → autos de 1,2 t.
- Desnivel: el de Strava/.gpx y, en las carreras de la app, el calculado desde la altitud del GPS (media móvil de ±30 puntos y subidas de 5 m o más; sin filtro el ruido del celular lo triplicaba).
- `timeline`: las salidas del año con distancia (no gimnasio), en orden, hasta 400: día del año, deporte, km, segundos, desnivel y `shape` (≤ 40 puntos normalizados al círculo de radio 1, norte arriba; null sin GPS). Formas en `services/rewindShapes.js`: las carreras de la app la calculan desde `TrackingLocation` la primera vez y la guardan en `TrackingSession.rewindShape`; las de Strava salen de su ruta en `Route` (`stravaActivityId`). `place` = provincia o departamento y país del perfil.
- Tipo de atleta (`persona`): Atleta híbrido, Madrugador, Fondista, De hierro, Rodador, Pez, Constante o En marcha.

## App

- Entrada: tarjeta en Inicio y fila en Perfil → Actividad (`RewindEntry`), solo en temporada y con datos. `RewindApi` guarda la respuesta en memoria durante la sesión (se borra al cerrar sesión).
- **Póster «año en movimiento»** (`RewindPoster`, `lib/screens/rewind/rewind_poster.dart`; datos en `RewindTimeline` de `rewind_slides.dart`): primera historia si hay salidas, dura 24 s. Anillo con los meses (enero arriba) y una marca por salida en su fecha, más larga cuantos más km; dentro, cada recorrido escalado según sus km. Se arma salida a salida: la nueva en el acento con un punto en la punta, las 8 anteriores se apagan y las viejas quedan grises, mientras suben salidas, distancia, tiempo en movimiento y desnivel y la línea `> 06.12 CORRER 37,7 KM`. Al final todo se enciende, vuelve a gris y aparece la cifra de kilómetros. Cabecera con iniciales, nombre, lugar y mejor marca del año (5K, si no 10K, media, maratón o 1K); lema propio «SALIR/SUDAR/VOLVER/OTRA VEZ». Fases en `RewindPosterPhase`. Sin salidas con distancia (solo gimnasio o pasos) abre con la historia del año.
  - **Animación fluida:** cada salida se dibuja en una ventana corta de la fase de armado (`RewindPosterPhase.window`, ~6 a la vez con muchas salidas) y las ventanas se solapan, así que varias rutas se trazan al mismo tiempo, cada una con brillo y punto blanco en la punta. El trazo avanza por longitud (`PathMetric.extractPath`) sobre una curva suavizada, no punto a punto; las recién terminadas se apagan del acento a gris. Los contadores suman lo que lleva dibujado cada ruta (`RewindPosterPhase.totals`), sin saltos. Curvas, medidas y etiquetas de meses se calculan una vez por año (`_PosterGeometry`, en caché por `RewindTimeline`).
- `RewindScreen` (`lib/screens/rewind/rewind_screen.dart`): avanza sola cada 6 s (el póster, 4 veces eso); tocar a la derecha pasa, a la izquierda vuelve, mantener pausa, deslizar cambia. Las historias sin datos no salen (`rewindSlides` en `lib/utils/rewind_slides.dart`).
- Última historia: el póster terminado (`RewindPoster(still: true)`) o, sin salidas, `RewindShareCard`; lienzo fijo de 360×640 exportado a PNG de 1080 px y compartido con `share_plus`.
- **Compartir como video** (Android/iOS, `lib/services/rewind_video.dart`): «Compartir» abre Compartir video / Guardar video en la galería / Compartir imagen. El video graba la animación del póster cuadro a cuadro (se ve en pantalla con barra de avance y «Cancelar»): 20 s a 30 fps = 600 PNG de 720×1280 en una carpeta temporal (~190 MB, se borran al terminar) y los une el codificador nativo con `pro_video_editor` (`renderStopMotionToFile`, ya instalado; sin FFmpeg). En web solo imagen. Mientras graba no se puede cambiar de historia.
- Usa el acento activo (modo club incluido) y las fuentes empaquetadas. Sin música (derechos).

Tests: `backend/tests/rewind.test.js`, `app_pasos/test/rewind_test.dart`.
