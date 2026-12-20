# M-06 · Licencia de los GIF de ejercicios

Fecha: 16/12/2026. Fuentes:
- los términos oficiales de Gym visual;
- el repositorio `hasaneyldrm/exercises-dataset` (commit `7455efa`, 16/07/2026: `LICENSE`, `NOTICE.md` y `README.md`);
- el Backend `Fitsense-Real/Backend` (`develop` `36a34d2`), revisado sin modificarlo;
- el código de Mobile.

## Resultado

**Kora no tiene derecho de uso documentado de las animaciones.** Por eso, desde esta PR, la versión para
participantes (`KORA_ENV=production`) **no muestra medios de terceros**. Solo mostrará medios alojados en un
almacenamiento propio cuando conste la licencia que los cubre.

## 1. Términos oficiales de Gym visual

- Página: https://gymvisual.com/content/3-terms-and-conditions-of-use
- Leída el 16/12/2026 a las 15:06 UTC con una sola petición, que respondió HTTP 200.
- SHA-256 del HTML: `44746b89e0f06632ba566eca2825a037ff09501ab0985c0835ae21d2fdf7608a`. Los términos cambian sin aviso, así que esta huella identifica la versión leída.
- Abajo se citan los pasajes que afectan a Kora, en su idioma original (prevalece la versión inglesa).

| Cláusula | Texto (cita literal) | Consecuencia para Kora |
|---|---|---|
| 2. Use of this site | «All Media … are owned by Aliaksandr Makatserchyk. All Media is protected by international copyright laws.» | Los GIF tienen dueño; no son de dominio público |
| 2 | «All rights not specifically granted under this Agreement are reserved to Aliaksandr Makatserchyk.» | Sin licencia expresa, no hay derecho de uso |
| 2 | «we do not allow the use of automated software or other crawling techniques for searching our web site and/or retrieve Media» | Kora no debe descargar medios automáticamente del sitio |
| 4. Watermarked Media | Licencia limitada «solely for evaluating/comping»; no se pueden usar «in any materials distributed outside of your company or to the public» ni «in any online or other electronic distribution system» | La versión de muestra no sirve para una app |
| 5. Account | «These licenses are awarded to the account owner … This is a one-person license … for the company`s own projects or clients and cannot be transmitted to another party.» | **El permiso o la licencia de otra persona (el autor del dataset) no se transmite a Kora** |
| 5 | «None of our Media may be resold or redistributed by any means … without Aliaksandr Makatserchyk separate written consent.» | La copia de GitHub existe por un permiso escrito al autor del dataset, no a Kora |
| 6. N-CRFL | Pago único, mundial y perpetuo, «granted ONLY for the non-watermarked Media you buy; all the other versions (small … thumbnails which are visible on the public site) are entirely copyrighted» | Hay que **comprar** cada medio que se use |
| 6.1 | Permite usar los medios comprados «to illustrate and visually enhance: Android or iOS mobile application (apps)» | Una app como Kora está permitida **con la licencia comprada** |
| 6.2 | No se permite, entre otros: «to resell or redistribute», «to make available on a website for download», «to assign rights to third parties», «to post, distribute or sell on any Artificial Intelligence (AI) platform» | Los archivos no pueden quedar descargables ni cederse a terceros. El almacenamiento propio debe servirlos solo a la app |
| 7. Unauthorized Use | «Unauthorized use of these Media constitutes copyright infringement …» | Riesgo legal si se usan sin licencia |
| 8. Sensitive Subjects | Requiere acuerdo escrito aparte para usar los medios con «sensitive topics», que incluyen «models with mental or physical health issues» | **Debe consultarse** a Gym visual si un estudio de salud entra en esta cláusula |

**Lo que los términos no dicen:**
- no recogen un uso académico o de investigación gratuito;
- no exigen un texto de atribución. La atribución «© Gym visual — https://gymvisual.com/» es condición del permiso del dataset, y se mantiene igualmente.

**Cómo obtener la licencia:** crear una cuenta en gymvisual.com, que el sitio aprueba a su criterio (§5), y
comprar la N-CRFL de cada medio. Para dudas, el sitio remite a «email support» y a «Contact us» (§6.1).

## 2. Lo que dice el dataset

| Pregunta | Respuesta | Evidencia |
|---|---|---|
| Licencia del dataset | MIT **solo** para el código, la estructura de los datos y los textos de las instrucciones | `LICENSE`, apartado «MEDIA EXCEPTION» |
| GIF e imágenes | «© Gym visual», incluidos «with the rights holder's written permission» a 180×180 | `LICENSE`, `NOTICE.md` |
| ¿Cubre a Kora? | **No.** «Cloning this repository does not grant you any license to the media; obtain your own from Gym visual.» | `LICENSE` |
| Backend | Guarda `gif_path`, `image_path` y `media_attribution` (V2/V9). No aloja los archivos | `Exercise.java:68-73` |

## 3. Qué hace Mobile (corregido en esta PR)

### Modo deshabilitado, por defecto en la versión para participantes

`EXERCISE_MEDIA_LEGACY_SOURCE` vale ahora `false` por defecto cuando `KORA_ENV=production`, y `true` en las
versiones de desarrollo. El flujo de producción además lo fija explícitamente en sus parámetros (`DEFINES`).

| Ruta posible | Modo deshabilitado |
|---|---|
| Construir la dirección del dataset a partir de `gifPath`/`imagePath` | Imposible: la rama queda inalcanzable y el compilador elimina el constructor. En la compilación web de producción, `hasaneyldrm`, `raw.githubusercontent`, `exercises-dataset` y `gymvisual` aparecen **0 veces**; en la de desarrollo, sí (control) |
| `gifPath` con una URL completa (GitHub, jsDelivr…) | Ignorado |
| `gifUrl`/`imageUrl` que envíe el Backend | Solo `https` y solo en los hosts autorizados al compilar (`EXERCISE_MEDIA_HOSTS`). Por defecto la lista está vacía, así que no se muestra ningún medio |
| `http`, otro host, la copia de GitHub o el sitio de Gym visual | Rechazados |
| Otras cargas de imágenes en la app | No existen: `Image.network` solo aparece en `exercise_media.dart` |

El verificador del APK (`tool/release/verificar_apk_produccion.sh`) falla si `libapp.so` contiene `hasaneyldrm` o
`exercises-dataset`. Lo ejecuta la CI en cada PR (job `comprobacion`) y lo ejecutará la compilación oficial.

### La app sin GIF

- Cada ejercicio muestra un aviso compacto: «Este ejercicio no tiene animación disponible.».
- Se mantienen el nombre, la prescripción, el descanso, el equipo, «Ver instrucciones» y el registro.
- En la ficha no aparecen «Pausar animación» ni «Ampliar». Las instrucciones del catálogo, la navegación anterior/siguiente y la vuelta a la rutina funcionan igual.
- Pruebas: `test/exercise_without_media_test.dart` (rutina, ficha y una sesión completa registrada y finalizada sin medios, y comprobaciones del modo deshabilitado).

### Con licencia documentada

- El flujo acepta `KORA_EXERCISE_MEDIA_HOSTS` (almacenamiento propio) **solo** si también está `KORA_EXERCISE_MEDIA_LICENSE_REF`, que debe indicar qué licencia, de qué fecha y dónde está archivada. Sin esa referencia, la compilación falla.
- La copia de GitHub y el sitio de Gym visual quedan rechazados como hosts.
- El Backend tendría que entregar `gifUrl`/`imageUrl` `https`. Es un **cambio de contrato** que se acuerda con Backend; Mobile ya lo soporta.
- La atribución completa del Backend (`mediaAttribution`) se muestra en **todo** uso del medio: en la tarjeta de la rutina, en la ficha y en la vista ampliada. No se corta ni a 320 px. Sin medio, no se muestra.

### Pruebas que antes dependían del dataset

Cinco pruebas fallaban con `EXERCISE_MEDIA_LEGACY_SOURCE=false`: cuatro ya en `develop` `99e197b` y una añadida por
la versión anterior de esta PR. Ahora usan un almacenamiento autorizado de prueba (`medios.kora.test`), o comprueban
el comportamiento que corresponde a cada compilación, así que pasan con los GIF activados y desactivados.

## 4. Opciones para el equipo

| Opción | Qué requiere | Efecto en Mobile |
|---|---|---|
| A. Sin medios (estado por defecto desde esta PR) | Nada. Es lo que verán los participantes si no se decide otra cosa | Ninguno |
| B. Licencia N-CRFL de Gym visual + almacenamiento propio | Cuenta aprobada, compra de cada medio usado, consulta sobre la cláusula 8, archivo de la factura o licencia, almacenamiento que no permita descargas públicas (§6.2) y `gifUrl`/`imageUrl` del Backend (contrato) | Cargar `KORA_EXERCISE_MEDIA_HOSTS` y `KORA_EXERCISE_MEDIA_LICENSE_REF` |
| C. Medios de otra fuente con licencia compatible | Elegir el catálogo y revisar que cada animación corresponde a su ejercicio (por seguridad) | Igual que B |

Decidir entre A, B y C, y saber si la intervención del estudio cambia sin animaciones, corresponde al equipo
investigador.

## 5. Pendiente

- Decisión del equipo (A/B/C).
- Si B: respuesta de Gym visual sobre la cláusula 8 y licencia archivada.
- Si B o C: contrato `gifUrl`/`imageUrl` con Backend.
