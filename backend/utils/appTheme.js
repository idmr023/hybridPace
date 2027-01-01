// Temas de la app (Menú → Jugar y compartir → Temas). Mismas claves que `AppPalette` de la app
// (lib/config/app_palette.dart): mantener sincronizadas. Los colores viven en
// la app; aquí solo se guarda cuál eligió cada cuenta.
const APP_THEMES = ['clasico', 'nevado', 'desierto', 'volcan', 'selva', 'arcoiris', 'noche', 'semana'];

/** Tema de cada montaña de La Expedición («semana» = el de la montaña que toca). */
const THEME_BY_MOUNTAIN = {
  huascaran: 'nevado',
  cerro_blanco: 'desierto',
  misti: 'volcan',
  machu_picchu: 'selva',
  vinicunca: 'arcoiris',
  alpamayo: 'noche',
};

/** Clave de tema válida, o null. */
function cleanTheme(value) {
  return APP_THEMES.includes(value) ? value : null;
}

module.exports = { APP_THEMES, THEME_BY_MOUNTAIN, cleanTheme };
