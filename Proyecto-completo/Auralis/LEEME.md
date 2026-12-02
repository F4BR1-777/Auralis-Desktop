# Auralis v1.1 — Feel every note.

Reimplementación independiente para PC, inspirada en el proyecto BitChord que se adjuntó y en la estética de Apple Music. No es un producto oficial de Apple, Google o BitChord. Gratis, sin suscripción propia ni dependencias npm. El código incluido es editable.

## Nuevo en 1.1

Conexión opcional con Google OAuth 2.0 / YouTube Data API de solo lectura. Configura tu cliente de escritorio siguiendo `GOOGLE.md`. Las pruebas de OAuth son simuladas; no se ha probado con una cuenta real.

## Iniciar en Windows 10/11

1. Extrae el ZIP en una carpeta, por ejemplo `D:\Proyectos\Auralis`.
2. Necesitas Node.js 22 LTS o posterior (`node -v`). Si no está instalado, usa la web oficial https://nodejs.org/.
3. Ejecuta `INICIAR.bat`. Se abre tu navegador predeterminado en http://127.0.0.1:5178/.
4. Si no se abre automáticamente, copia esa dirección al navegador. Mantén abierta la consola mientras uses la aplicación.
5. Importa tus propios archivos de audio. Se guardan en una base IndexedDB del perfil del navegador. Si cambias de navegador/perfil o borras sus datos, no verás esa biblioteca. No se modifica el archivo original.

También puedes ejecutar `ABRIR_COMO_APP.bat` para abrir una ventana independiente de Microsoft Edge si está instalado. No es un instalador EXE ni una aplicación nativa. No ejecutes ambos lanzadores a la vez.

Opcional: en Edge, abre el menú de aplicaciones del navegador y usa la opción de instalar este sitio como aplicación si está disponible. Es una ventana de navegador, no un ejecutable nativo de Tauri. El servidor debe seguir funcionando. Para detenerlo, cierra la consola o pulsa Ctrl+C.

También puedes usar `node server.mjs` desde la carpeta del proyecto y abrir la dirección manualmente. No se necesita ejecutar npm install ni abrir el servidor a Internet.

## Funciones incluidas en el código

- Diseño Liquid Glass simulado con CSS, paneles y reproductor flotantes, temas oscuro, claro, AMOLED y sistema, opción de reducir efectos, fondos por canción y animación suave.
- Biblioteca local, importación múltiple, búsqueda, edición de título/artista/álbum, portadas locales, favoritos, playlists, historial, cola de reproducción.
- Control local de play/pause, anterior/siguiente, progreso, volumen, silencio, aleatorio, repetición, velocidad, ecualizador de diez bandas y temporizador.
- Vista de reproducción ampliada, visualizador de frecuencias local, importación de letras LRC/TXT autorizadas por el usuario, resaltado por línea cuando el LRC contiene tiempos.
- Estadísticas locales de escucha (tiempo aproximado, días de actividad y ranking), exportación de metadatos en JSON (no incluye audio ni portadas), borrado del historial y de datos. La restauración automática de copias todavía no está implementada.
- Teclas espacio y flechas izquierda/derecha cuando no se está editando; integración Media Session si el navegador la admite.

Los codecs disponibles dependen del navegador. No se extraen metadatos ID3 automáticamente; inicialmente se usa el nombre del archivo, y puedes editarlo. La copia de audio consume almacenamiento del navegador. Las estadísticas cuentan únicamente audio local reproducido por esta aplicación y podrían subestimar tiempo si Windows suspende el navegador.

## Novedades de Auralis v1.0

- Marca propia, icono vectorial de onda y eslogan Feel every note.
- Vidrio con reflejos y capas de brillo, con opción de desactivar efectos.
- Importación por arrastrar y soltar; detección básica de duplicados por nombre, tamaño y fecha de modificación (no por huella acústica).
- Ordenamiento por título, artista, álbum o fecha de incorporación.
- Preajustes de ecualizador local: plano, graves moderados, voces y suave.
- Recuperación local de la última pista, posición y cola, sin reproducción automática.
- Se mantienen el origen localhost, el nombre interno de IndexedDB y la clave de preferencias de la versión anterior para conservar los datos al utilizar el mismo navegador y perfil.

## YouTube Music

La sección permite buscar en music.youtube.com mediante el navegador oficial y abrir videos/playlists compatibles con inserción en un iframe de YouTube (`youtube-nocookie.com`). Pega un enlace HTTPS de YouTube Music o YouTube y pulsa Cargar reproductor oficial. Si YouTube no permite la inserción, abre el enlace oficial que aparece debajo. Los videos mantienen el reproductor y controles propios del proveedor. No se modifica la publicidad, restricciones de edad, licencias ni controles de acceso. No se sincroniza la cuenta, biblioteca ni playlists privadas. El ecualizador, historial, letras y controles locales no gobiernan el iframe. No hace falta introducir contraseñas o claves API.

YouTube sigue siendo un tercero y puede realizar su propio procesamiento de datos cuando se abre el sitio o el iframe. La reproducción real depende de Internet, las políticas de YouTube y la disponibilidad de cada video. La conexión de reproducción externa no se pudo verificar en este entorno.

## Seguridad y privacidad

Servidor HTTP vinculado exclusivamente a 127.0.0.1, puerto 5178, con validación de Host, rutas estáticas permitidas, rutas GET/HEAD, rutas de autorización POST limitadas con validación de origen y cabecera personalizada, y política CSP. No hay extensión de navegador, extracción de cookies, peticiones privadas InnerTube, servidor remoto de la aplicación, almacenamiento de contraseñas ni telemetría propia. Se usan URLs blob locales y se escapa texto importado antes de mostrarlo. No requiere permisos de administrador. El servidor no cifra los datos del perfil del navegador; cualquier persona con acceso a ese perfil podría acceder a ellos. Esta versión no es una auditoría de seguridad certificada.

## Pendientes (no incluidos)

Instalador EXE/Tauri firmado, funcionamiento nativo en bandeja, miniplayer independiente siempre visible, AutoMix/crossfade/gapless real, normalización avanzada, sincronización completa de YouTube Music, traducción automática de letras, estadísticas de servicios externos, restauración completa de backups, integración Discord/Last.fm/Spotify y actualizaciones firmadas. No se incorporó Android, Wear OS o TV.

## Comprobaciones realizadas

- `node --check` para el servidor y JavaScript: correcto.
- Inicio del servidor Auralis en Linux: GET 200; POST y Host externo 403. Cierra la versión anterior antes de iniciar Auralis: ambas usan el puerto 5178.
- Validación aislada de enlaces de YouTube (9 pruebas) y ordenamiento de biblioteca (5 pruebas): ver `tests/`.
- La prueba interactiva en Chromium fue bloqueada por una política del entorno (ERR_BLOCKED_BY_ADMINISTRATOR). No se ha ejecutado la interfaz completa ni probado en Windows o con una cuenta de Google. El usuario debe verificar reproducción, almacenamiento y compatibilidad en su PC.

## Créditos y licencia

Referencia del proyecto original: BitChord (https://github.com/kushagrasinghx/BitChord), GPL v3. Se revisaron su README, `web/docs/apple-music-dom.md`, tokens y estructura web, pero esta edición es una implementación independiente de HTML/CSS/JS y un servidor Node local; no incluye el código del motor original, sus extensiones, fuentes propietarias, ni sus archivos móviles. Se conserva una copia de GPL v3 y este código se distribuye bajo GPL v3. Sin garantía. Cambios y alcance documentados aquí.
