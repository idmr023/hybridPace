# Mi panel

Una pantalla con cinco vistas. Cada una abre con una frase que la resume y sigue con sus gráficos. En el teléfono las vistas van en una columna; en pantallas anchas, en dos o tres. El estilo es oscuro azul con tarjetas de vidrio.

| Vista | Frase de ejemplo | Datos |
|---|---|---|
| Recuperación (estimada) | «La recuperación va bien. Preparación 81.» | Carga de carrera (ACWR, solo con 4 semanas de historial), sensación y dolor de los últimos «¿cómo te fue?», sueño anotado (check-in semanal o perfil) y si ayer fue duro. Incluye los minutos de carrera y gimnasio de los últimos 14 días. |
| Plan | «4 de 5 sesiones hechas este mes.» | Plan activo: sesiones hechas frente a las que ya tocaban, la próxima, días a la carrera y el calendario del mes. |
| Mapa muscular | «Las piernas llevan la carga.» | Series duras (sin calentamiento) por zona en 28 días. El músculo sale del catálogo (`Exercise.target`); en ejercicios propios o importados, del nombre (`musclesFor`): la zona principal cuenta 1 y las secundarias 0,5. Incluye volumen semanal y el mejor 1RM estimado (Epley). |
| Última carrera | «Rodaje: 6 km en 30:30.» | Prefiere la última carrera de la semana que tenga parciales. Muestra ritmo y pulso por km y la deriva cardiaca (eficiencia de la 1.ª mitad frente a la 2.ª; necesita al menos 4 parciales con pulso). |
| Nutrición | «70 g de proteína hoy. Faltan 40 g.» | Las comidas de hoy frente a `dailyTargets` del tipo de día, y la proteína de los últimos 7 días. |

Las funciones puras están en `backend/utils/dashboard.js`, con pruebas en `tests/dashboard.test.js`. La lectura de datos está en `backend/services/dashboardData.js`.

## API

- `GET /api/dashboard?tz=` devuelve tu panel, incluidos los datos de Strava, y `shareWithCoach`.
- `PUT /api/dashboard/share {shareWithCoach}` activa o desactiva lo que ven tus coaches.
- `GET /api/clubs/:id/groups/:gid/athletes/:uid/dashboard?tz=` es solo para coaches del grupo. Siempre incluye el plan (sin lo que vino de Strava) y la última carrera que no sea de Strava. Gimnasio, nutrición y recuperación aparecen solo si el atleta activó `User.shareDashboardWithCoach`, que está apagado por defecto; si no, llegan como `null` y `shared: false`.

Los términos de Strava solo permiten mostrar esos datos al propio usuario, así que el panel del coach nunca los incluye.

## App

- Entrada: Menú → «Mi panel» (`lib/screens/dashboard/dashboard_screen.dart`). Al final hay un interruptor para compartir con tus coaches.
- Coach: en la ficha del atleta, el botón de panel en la barra superior.
- La silueta (`lib/widgets/dashboard/body_map.dart`) es un dibujo propio, de frente y de espalda, en un solo tono: más intenso significa más series.

## Pendiente (segunda fase)

El sueño del reloj y el pulso en reposo necesitan Health Connect, una dependencia nueva que hay que aprobar antes. Cuando esté, la recuperación los usará en lugar del sueño anotado a mano.
