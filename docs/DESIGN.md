# Sistema de diseño

Estilo **duro y minimalista**: plano, sin adornos, con jerarquía tipográfica clara.
Todo sale de `lib/config/theme.dart` (`AppTheme`) y de las piezas de
`lib/widgets/ui_kit.dart`. No uses colores, radios ni fuentes sueltos.

## Reglas

| Tema | Regla |
|---|---|
| Color | Con el tema de serie (los demás, en `docs/THEME.md`): fondo `#0B0B0C`, superficies `surface`/`surfaceAlt`, bordes de 1 px (`border`). **Un solo acento**: `primary` naranja señal `#FF5A1F` (acción principal, selección, dato clave); en «modo club» `primary` toma el color del club principal (paleta fija `AppTheme.accents`, `AppTheme.brand` = naranja fijo) y por eso no es `const`. `secondary` es la variante clara del acento. Verde/ámbar/rojo (`tertiary`/`gold`/`error`) solo con significado. |
| Forma | Esquinas rectas: `AppTheme.radius` = 4 (2 en chips y segmentos). Sin sombras, sin degradados, sin desenfoque. Paneles: `AppTheme.panel()`; destacado: `AppTheme.accentPanel()` (filo izquierdo, sin radio). |
| Tipografía | Empaquetada en `assets/fonts` (OFL): **Inter Tight** (texto, títulos con tracking negativo) y **JetBrains Mono** (etiquetas de sección y cifras de tabla, `AppTheme.mono()`). Cifras grandes con dígitos tabulares (`counterLarge/Medium`). Nada de `letterSpacing` ≥ 1: estira las letras. Botones en tipo oración ("Crear reto"), no en mayúsculas. |
| Botones | Primario `ElevatedButton`/`NeonButton` (bloque naranja, 46–54 px de alto); secundario `OutlinedButton` (borde fino); terciario `TextButton`. Sobre mapas y 3D: `MapPillButton` (tamaño de letra fijo, sin escalado del sistema). |
| Navegación | `NavigationBar` sin indicador; el ícono activo va en acento y la etiqueta en blanco. En escritorio (≥ 900 px), `DesktopSideNav`: mismo criterio + filo naranja de 2 px a la izquierda del destino activo (ver `docs/PANEL.md`). |

Texto mínimo: 12 px; 11 px solo en gráficas, tablas y celdas estrechas (PDF, imágenes exportadas y vista 3D aparte). Todo `IconButton` lleva `tooltip`: es lo que lee el lector de pantalla.

## Piezas (`ui_kit.dart`)

- `PageHeader(title, subtitle, actions)`: cabecera grande de cada pestaña.
- `SectionLabel('Entrenar', trailing:)`: etiqueta mono en mayúsculas.
- `RowGroup([NavRow(...)])`: lista agrupada con separadores (menús de Correr y Perfil).
- `StatBlock(value, unit, label)`: cifra con unidad.
- `MapPillButton`: botón compacto sobre mapas (Seguir, Repetir, Satélite, Ampliar).
- `pushScreen(context, screen)`: navegar con la transición del tema.

`TrackingViewSwitcher` (Mapa · Satélite · 3D · Seguir) es un control segmentado
propio: bloque oscuro, la vista activa en blanco, sin escalado de texto.

## Navegación (celular: Hoy · Entrenar · Anotar · Menú)

| Botón | Contenido |
|---|---|
| **Hoy** (`HomeScreen`) | La montaña de la semana de portada y, debajo, lo que toca entrenar. Ver `INICIO.md` |
| **Entrenar** | Selector Deportes · Gimnasio · En vivo (`SportsScreen`, `GymScreen`, `LiveHubScreen`), según lo que usa la cuenta. Recuerda la última |
| **Anotar** (`QuickAddSheet`) | Una hoja con lo que se registra: carrera, archivo del reloj, comida, agua, peso… |
| **Menú** (`MenuScreen`) | Cuatro grupos (Entrenar, Mi cuerpo, Mi gente, Jugar y compartir), buscador y Mi cuenta. Sale de `AppPlaces.all` |

El coach es un botón flotante en todas. En escritorio (≥ 900 px) hay menú lateral y el Panel (`PANEL.md`).

## Movimiento (`lib/widgets/motion.dart`)

- `Appear`: lo que llega entra con un fundido corto y 12 px de subida, en orden (`index`).
- `PressScale`: un botón grande se hunde un poco al tocarlo.
- Las pestañas entran desde su lado de la barra; el selector de Entrenar se desliza.
- La montaña abre siempre **de cerca, mirándote**, y el botón dice «Ver toda». La cámara te sigue (si subes, sube contigo) hasta que la mueves o pides verla toda; entonces dice «Volver a mí». En Hoy, si subiste desde la última vez, sube desde donde estabas.
- Todo dura entre 200 y 400 ms (la cámara, hasta 1,9 s) y con «reducir movimiento» no se anima nada.

## Excepción: los paisajes

La montaña y las paradas usan el cielo, el suelo y las plantas de su lugar (`SummitPlace`), no los colores del tema. Encima van letreros oscuros fijos y el texto usa `AppTheme.inkOn`.

El visor web (`backend/public/track.html`) sigue la misma línea: grises
neutros, acento `#FF5A1F`, esquinas de 2–4 px y la vista activa en blanco.
