# Contraseña: cambiarla y recuperarla

## Cambiarla (sabiendo la actual)

Menú → Mi cuenta → Editar perfil → candado (arriba a la derecha). `PUT /api/auth/password
{ currentPassword, newPassword }` (6 a 128 caracteres) devuelve un token nuevo y
la app lo guarda: la sesión sigue abierta en este teléfono y las demás se
cierran (`middleware/auth.js` rechaza los tokens con `iat` anterior a
`passwordChangedAt`).

El `iat` de un JWT va en segundos enteros. Por eso el token del cambio se firma
con el segundo **redondeado hacia arriba** (`sessionTokenAfterChange`) y
`passwordChangedAt` siempre queda después del token del cambio anterior
(`nextPasswordChangedAt`). Antes el token nuevo salía "vencido" y la app
cerraba la sesión justo al cambiar la contraseña. Test:
`backend/tests/sessionAfterChange.test.js`.

## Recuperarla (olvidada): código por correo

Login → «¿Olvidaste tu contraseña?» (`lib/screens/forgot_password_screen.dart`):

1. Usuario o correo → `POST /api/auth/forgot-password { identifier }`. Si la
   cuenta tiene correo, se envía un código de 6 dígitos. La respuesta es la
   misma si la cuenta no existe o no tiene correo (no revela quién está
   registrado). No se reenvía antes de 1 minuto.
2. Código y contraseña nueva → `POST /api/auth/reset-password-code
   { identifier, code, newPassword }`. Cierra todas las sesiones abiertas.

| Regla | Valor |
|---|---|
| Vence | 15 minutos |
| Intentos | 5 (luego hay que pedir otro código; responde 429) |
| En la base | solo la huella SHA-256 de `userId:código` (`user.passwordReset`) |
| Límite por IP | el de login: 10 intentos cada 15 minutos (`server.js`) |
| Sin correo configurado | 503 «La recuperación por correo no está disponible» |

El correo sale con el mismo servicio de las inscripciones
(`services/mailer.js`: `BREVO_API_KEY` o `RESEND_API_KEY` y `EMAIL_FROM` en
Render; ver `docs/PANEL.md`). **Sin esas variables la recuperación no funciona.**

El usuario agrega o cambia su correo en Editar perfil (`PUT /api/auth/profile
{ email }`; 409 si ya está en otra cuenta). Quien no tiene correo no puede
recuperar la cuenta sola: la pantalla le dice que escriba a soporte.

La pregunta de seguridad antigua (`/security-question`, `/verify-security`,
`/reset-password`) sigue en el backend por compatibilidad, pero la app ya no la
usa: nunca hubo pantalla para configurarla.

Lógica pura y tests: `backend/services/passwordReset.js`,
`backend/tests/passwordReset.test.js`.
