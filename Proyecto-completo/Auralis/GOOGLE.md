# Conectar tu cuenta de YouTube a Auralis 1.1

Auralis usa YouTube Data API v3 y OAuth 2.0 para aplicaciones de escritorio. No pide contraseña, códigos de verificación, cookies ni tokens copiados. La integración es de solo lectura; no escribe en tu cuenta. No hay un cliente OAuth registrado incluido en el ZIP: hay que registrar uno para uso personal antes de poder conectar.

## Configuración inicial (una vez)

1. En https://console.cloud.google.com/ crea un proyecto propio para Auralis (si tu cuenta tiene permisos para hacerlo).
2. En la biblioteca de APIs habilita **YouTube Data API v3**.
3. En Google Auth Platform configura la marca y la audiencia. Para una aplicación personal en modo de prueba, añade tu propia cuenta como usuario de prueba si Google lo permite. No publiques el proyecto ni solicites permisos innecesarios.
4. En Clientes, crea un cliente OAuth de tipo **Aplicación de escritorio**. Descarga su JSON desde la consola. No uses una API key ni un cliente de tipo aplicación web.
5. Guarda ese JSON junto a `server.mjs` con el nombre exacto `google-oauth.json`. No compartas ese archivo, no lo subas a GitHub ni lo pegues en un chat. No se sirve mediante HTTP.
6. Cierra el servidor anterior y ejecuta `INICIAR.bat` o `ABRIR_COMO_APP.bat`.
7. En YouTube Music pulsa **Conectar con Google**, luego **Continuar en Google**. Revisa que la página abierta sea accounts.google.com y que el permiso sea de lectura de YouTube. Si Google deniega la autorización, no intentes sortear la restricción. Usa el sitio oficial directamente.
8. Tras autorizar, cierra la pestaña de confirmación local y pulsa **Actualizar conexión**. Pulsa **Me gusta musicales** o **Mis playlists**. Puedes cargar más páginas y reproducir videos compatibles. Puedes desconectar cuando quieras.

## Alcance y privacidad

- El permiso solicitado es `https://www.googleapis.com/auth/youtube.readonly`. Es acceso de lectura de datos de YouTube, no exclusivamente de canciones. Los Me gusta musicales se filtran por la categoría Música de YouTube; algunos temas podrán no aparecer. Se consultan playlists propias y sus elementos. No hay acceso garantizado a la biblioteca exclusiva de YouTube Music, historial, radio personalizada, álbumes guardados ni recomendaciones de su página principal.
- Se usa PKCE S256, estado aleatorio de un solo uso, caducidad del intento de 5 minutos y callback en 127.0.0.1:5178. No se solicita acceso offline; el token permanece en memoria del servidor y caduca. Al cerrar el servidor se pierde la sesión local. Desconectar intenta revocar el token; también se pueden revisar permisos en https://myaccount.google.com/connections. Cerrar el servidor por sí solo no revoca el permiso concedido a Google.
- No se guardan títulos obtenidos de Google en IndexedDB, ni se incluyen en backups. Las playlists y videos se consultan según disponibilidad y cuota de la API. Algunos videos no admiten reproducción insertada, y los controles multimedia del audio local no controlan el iframe oficial. No se eluden anuncios, controles de edad, cuentas supervisadas ni funciones de pago.
- La aplicación no tiene una suscripción propia. Se utiliza la cuota disponible de la API. No hace falta comprar una suscripción para probar el software; si Google solicita un requisito que no puedes cumplir, no continúes.
- Código y documentación: https://developers.google.com/identity/protocols/oauth2/native-app y https://developers.google.com/youtube/data/guides/authentication.
- La autenticación real contra Google no se ha probado; las pruebas incluidas simulan las respuestas de Google y verifican el flujo local. Esta no es una aplicación verificada por Google.
