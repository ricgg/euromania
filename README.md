# Euromania

App para coleccionistas de monedas de euro, para Android y iPhone. En español e inglés.

*Tracks a collection of euro coins, on Android and iPhone (Flutter). In Spanish and English.*

## Qué hace

- **Qué colecciono:** solo las conmemorativas de 2 €, solo las series (las ocho monedas de cada país y año, de 1 céntimo a 2 €) o todo.
- **Series:** año a año por país, o país a país por año. Se toca una moneda para añadirla, o un botón para añadir las que faltan.
- **Explorar:** 4.416 emisiones de 25 países, por país, año, tema y tipo, con fecha, tirada, cecas alemanas y rareza por tirada.
- **Rareza:** cinco clases según la tirada, con su explicación, un filtro y las más raras primero.
- **Precios:** valor estimado por estado, de Numista, con la clave gratuita de cada uno (2.000 consultas al mes, con su contador). Se puede pedir solo al abrir una moneda y poner al día la colección entera, repartida por días, y un enlace a las ventas cerradas en eBay.
- **Mi colección:** por país, por año, por valor o por rareza, cuántas te faltan y cuáles tienes repetidas. Cada moneda tiene su ficha, con un ID fijo como «2023 DE J #2»: estado, ceca, fotos, cómo la conseguiste, de quién, cuándo, dónde y notas. O, si se prefiere, solo la cantidad.
- **Colecciones propias:** pesetas, plata, otros países o lo que sea, con monedas que crea cada uno: fotos, país, año, metal, ley, valor y procedencia, o apuntadas como «me falta». Con su número de Numista, el precio se pide igual que el de los euros: al abrir la moneda. Van aparte de los euros y no se comparten.
- **Fotos:** con la cámara o de la galería. Si se quiere, el móvil busca la moneda, la recorta y deja el mismo fondo y la misma luz en todas; el recorte se puede corregir. Se hace en el móvil.
- **Copia de seguridad:** todo en un archivo, con fichas, fotos y colecciones propias, o una sola colección. Al importarlo se añade lo que falte, sin borrar ni cambiar nada.
- **Analíticas:** valor facial y potencial (los precios de Numista según el estado) a lo largo del tiempo, cuándo se añadió cada una y un mapa de Europa con las que hay de cada país. El gráfico se amplía con TradingView Lightweight Charts™: regla, líneas, rectángulos, imán y medias móviles.
- **Qué cuenta como una moneda:** cada usuario elige entre contar por diseño, o por diseño, año y ceca. Cambiarlo no pierde nada.
- **Amigos:** cada uno crea su ID y lo pasa a quien quiera; con él se ve su colección siempre al día, sin poder tocarla, y la app dice qué repetidas os podéis cambiar. También se puede pasar en un archivo.

Los datos se guardan en el móvil. Solo si el usuario comparte, su nombre, sus monedas y su estado se suben cifrados a Firebase; nunca las fotos, las notas ni la procedencia.

## Partes

- `lib/domain.dart`: monedas, huecos, progreso, rareza y el archivo compartido. Sin pantallas y con pruebas.
- `lib/items.dart`: la ficha de cada moneda y las versiones de la base de datos.
- `lib/item_page.dart`: su pantalla.
- `lib/own.dart` y `lib/own_pages.dart`: las colecciones propias, datos y pantallas. `lib/photos.dart`: hacer, elegir y ver fotos. `lib/coin_crop.dart` y `lib/crop_page.dart`: encontrar la moneda, recortarla e igualar la luz.
- `lib/backup.dart` y `lib/backup_view.dart`: la copia de seguridad.
- `lib/privacy.dart`: la política de privacidad, igual que [PRIVACY.md](PRIVACY.md); una prueba las compara.
- `lib/stats.dart` y `lib/stats_page.dart`: las analíticas, cálculos y pantalla.
- `chart-web/` y `lib/full_chart_page.dart`: el gráfico ampliado. Tras un cambio, `npm ci`, `npx jest` y `npm run build` en `chart-web/`; lo que genera en `assets/chart/` se guarda en Git.
- `lib/store.dart`: lo que se guarda (SQLite, ajustes y fotos).
- `lib/numista_page.dart`: qué es Numista y cómo sacar la clave, paso a paso.
- `lib/prices.dart`: los precios de Numista.
- `lib/live.dart`: la colección compartida por ID. El documento se llama como el hash del ID y se cifra con una clave que sale de él, así que en Firebase no se puede leer. Reglas en `firestore.rules`, que se publican a mano en la consola; `python tools/check_rules.py` las comprueba en el proyecto real.
- `lib/coin_art.dart`: la imagen de cada moneda, o su dibujo si no la hay.
- `lib/nav_pill.dart`: la barra flotante de abajo, como la de Eraria.
- `lib/screens.dart`: las pantallas.
- `tools/build_catalogue.py`: genera `assets/catalogue.json`, que no se edita a mano.

## Datos e imágenes

- **Conmemorativas:** [Banco Central Europeo](https://www.ecb.europa.eu/euro/coins/comm/html/index.en.html), que pide citar la fuente y no alterar la información. El tema del dibujo y unos pocos títulos en español son nuestros.
- **Series (1 céntimo a 2 €):** tiradas de la Wikipedia en inglés sobre las monedas de cada país y, para los años que le faltan, de la italiana (CC BY-SA 4.0). Llegan a 2025 en casi todos; Andorra, Chipre, Estonia y Lituania se quedan en 2023 o 2024.
- **Mapa:** [Natural Earth](https://www.naturalearthdata.com), de dominio público. Lo prepara `tools/build_map.py`.
- **Imágenes:** las del BCE y, donde no las tiene, de la Comisión Europea y de Gerd Seyffert en la Wikipedia alemana, recortadas y con el mismo tono. En algunos céntimos de Finlandia y Bélgica se usa la de otra moneda con el mismo dibujo. **No están en Git y no se pueden publicar todavía:** cada cara nacional tiene derechos de su país emisor y muchos exigen permiso. Se descargan con `tools/fetch_pictures.py`; sin ellas, la app dibuja una ilustración propia.
- **Antes de Google Play o App Store:** conseguir los permisos, o dejar solo las imágenes de los países que lo autoricen. Los contactos están en el [documento de la Comisión Europea](https://economy-finance.ec.europa.eu/euro/euro-coins-and-notes/copyright-and-reproduction-rules-euro-coins-and-notes_en).
- **Numista:** solo para los precios. Guardarlos en el móvil vale únicamente mientras la app sea personal. **Antes de publicarla** hay que dejar de guardarlos y poner la clave en un servidor ([condiciones](https://en.numista.com/api/license.php)).

## Actualizaciones

La app mira al abrirse si hay una versión más nueva en [Releases](https://github.com/ricgg/euromania/releases) y ofrece descargarla e instalarla. Solo acepta el archivo de este proyecto, comprobado con su huella SHA-256, y Android solo lo instala si lleva la misma firma.

Para publicar una: subir los dos números de `version` en `pubspec.yaml`, hacer commit y push, y ejecutar `tools/release.sh "Qué hay de nuevo"`.

- **Las versiones publicadas van sin las fotos de las monedas.** Un móvil que ya las tenía las conserva; en uno nuevo salen los dibujos, o se cargan desde un zip en Ajustes.
- **No hay que perder la clave de firma** (`~/.android/debug.keystore`): sin ella no se puede actualizar la app sin desinstalarla.
- **Google Play no permite** que una app se actualice así. `tools/play.sh` prepara su versión, sin ese permiso y con otra firma (`android/key.properties`, que no va a Git). No sube nada. Como la firma cambia, hay que guardar una copia, desinstalar la app de GitHub e importarla en la de Google Play.

## Compilar

Hace falta Flutter, JDK 21 y el SDK de Android 36. La versión de iPhone solo se compila en un Mac.

```bash
flutter test
flutter analyze
flutter build apk --release --target-platform android-arm64
```

La versión final se firma por ahora con la clave de pruebas; Google Play necesita una propia.
