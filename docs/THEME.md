# Temas de la app

Cada persona elige cómo se ve la app en **Menú → Jugar y compartir → Temas** (`ThemeScreen`). El cambio se aplica al tocar, sin reiniciar, y se guarda en la cuenta (`User.theme`), así que es el mismo en el celular y en la web.

## Los temas

Salvo el clásico, cada uno es una montaña de La Expedición y trae su paisaje detrás del saludo de Inicio (`ThemeScene`).

| Clave | Nombre | Tipo | Fondo | Acento | Texto |
|---|---|---|---|---|---|
| `clasico` | HybridPace | oscuro | `#0B0B0C` | `#FF5A1F` | `#F2F2F2` |
| `nevado` | Nevado | claro | `#F3F7FB` | `#1767AE` | `#10202F` |
| `desierto` | Desierto | claro | `#FBF3E4` | `#B2450F` | `#33220E` |
| `volcan` | Volcán | oscuro | `#130A09` | `#F0442D` | `#F8EEEB` |
| `selva` | Selva | oscuro | `#07130D` | `#1E9E58` | `#EEF7F0` |
| `arcoiris` | Arcoíris | oscuro | `#150D17` | `#E64C86` | `#F9F0F8` |
| `noche` | Noche | oscuro | `#090F1E` | `#5B7CF8` | `#EEF2FB` |

`semana` («Cambia solo») no es una paleta: cada lunes usa la de la montaña de esa semana (`AppPalette.ofWeek`, misma cuenta que `mountainForWeek` del servidor).

## Cómo funciona

- `lib/config/app_palette.dart`: las paletas (`AppPalette`). Un color nuevo para la app se agrega aquí, en todas.
- `lib/config/theme.dart`: `AppTheme.background`, `.primary`, `.white`… son **getters** de la paleta activa. Por eso no pueden ir dentro de un `const`, ni guardarse en un `static final`. `AppTheme.white`/`grey`/`darkGrey` son la tinta del tema: en uno claro, `white` es casi negro. Para blanco de verdad (texto sobre un botón de color) usa `Colors.white`.
- `AppTheme.apply(theme:, clubAccent:)` cambia el tema y repinta toda la app sin perder la pantalla abierta. El **color del club** solo manda con el tema de serie: un tema elegido a propósito no se pisa.
- `with AlwaysDark` en el `State` de una pantalla que siempre va en oscuro (cámara, juego, 3D, estudio de portadas): mientras está abierta se usa el clásico.
- Lo que se exporta como imagen (Rewind, afiche de la cumbre) usa `AppPalette.classic` fijo.
- `AppTheme.info` y `.special`: azul y violeta para distinguir tipos de dato.

## Reglas

Todo texto debe tener contraste ≥ 4,5:1 sobre fondo, superficie y superficie alterna, y el blanco sobre el acento ≥ 3:1. Lo comprueba `test/app_palette_test.dart` en todas las paletas.

## Servidor

`PUT /api/auth/profile { theme }` (400 si no existe). Claves en `backend/utils/appTheme.js`; `tests/appTheme.test.js` revisa que coincidan con las de la app.
