import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// Idioma de lo que pone Flutter y no la app: calendarios, relojes, botón
/// "Atrás", menú de copiar y pegar… La app solo está en español, así que se
/// fija aquí y no depende del idioma del celular. Con Perú la semana empieza en
/// lunes y las horas van de 0 a 24, como en el resto de pantallas.
const appLocale = Locale('es', 'PE');

const appLocalizationsDelegates = <LocalizationsDelegate<Object>>[
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
