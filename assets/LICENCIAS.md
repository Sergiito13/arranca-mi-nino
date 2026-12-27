# Registro de licencias y procedencia

Presupuesto cero. No incorporar assets de terceros sin licencia y fuente
comprobadas. Por defecto, modelos de primitivas generados por el proyecto;
si se incorporan CC0 posteriormente se registrará autor, URL, licencia,
versión y ficheros concretos.

| Asset | Procedencia | Condiciones |
|---|---|---|
| `docs/portada.jpg` | Portada aportada y aprobada por Sergio, generada con asistencia de IA | Autorizada para uso en este proyecto; no se atribuye CC0 ni licencia de reutilización no confirmada. |
| Primitivas del prototipo | Geometría generada por el proyecto | Sin modelos descargados ni marcas reales. |

## Criterios de procedencia del mapa real

Muse deberá identificar cada dataset, fecha/versión, URL de origen, licencia,
transformaciones y archivos derivados antes de incorporar datos. No mezclar
datos incompatibles ni afirmar una licencia única para todos los productos.

- OpenStreetMap: datos bajo ODbL 1.0; atribución «© OpenStreetMap contributors»,
  enlace a [copyright](https://www.openstreetmap.org/copyright) y obligaciones
  de la base derivada cuando correspondan.
- IGN/CNIG: verificar condiciones del producto concreto; la licencia aplicable
  a productos incluidos en la Orden FOM/2807/2015 es CC BY 4.0 según
  [condiciones de uso](https://www.ign.es/resources/licencia/Condiciones_licenciaUso_IGN.pdf).
  Registrar identificador del producto, fecha, productor y si se ha transformado.
- GRAFCAN/IDECanarias: registrar fuente y términos específicos del dataset,
  productor, fecha, licencia y atribución exigida por su catálogo/servicio.
  No asumir CC0. Mostrar las atribuciones que correspondan en los créditos
  del juego y con los datos/mapas distribuidos.

## Versión histórica de subida_al_time (2026-12-23, sustituida)

- OpenStreetMap: geometría de la LP-1 y huellas de edificios, descargados el
  2026-12-23 vía Overpass. © OpenStreetMap contributors, ODbL 1.0.
  Transformación: marco métrico local, compresión uniforme x0.5, casas low poly
  generadas por código sobre cada huella.
- Open-Meteo elevation API: elevaciones de terreno y carretera muestreadas el
  2026-12-23. Datos bajo CC BY 4.0 según https://open-meteo.com/en/terms ;
  atribución: «Elevation data by Open-Meteo.com».
- Archivos derivados: `game/world/subida_al_time/subida_al_time.tscn`,
  `game/world/subida_al_time/manifest.tres`,
  `game/world/subida_al_time/manifiesto-mapa.json`.

## UI-1 — pantalla de título

- `assets/textures/ui/title-warehouse.png`: edición con IA de la referencia
  aprobada por Sergio `docs/arte/Amanecer_en_la_plantaci_n_bananera-1.jpg`.
  Solo ilustración y marca del juego, sin instrucciones UI incrustadas. Uso en
  este proyecto autorizado; no se atribuye CC0 ni licencia de reutilización no confirmada.
- `assets/textures/ui/title-brush.svg`: vector original creado por el proyecto.
- Tipografía: SystemFont de Godot (fuentes disponibles en el sistema); no se
  redistribuyen archivos de tipografía de terceros.
- `assets/textures/ui/menu-landscape.png`: edición con IA de la referencia
  aprobada por Sergio `docs/arte/Men__de_carreras_en_La_Palma-1.jpg`, sin
  texto de opciones ni controles incrustados. Uso autorizado en el proyecto;
  no se atribuye CC0 ni licencia de reutilización no confirmada.
- `assets/textures/ui/menu-brush.svg` y `menu-icons.svg`: vectores originales
  creados por el proyecto.
- `assets/textures/ui/settings-landscape.png`: edición con IA de la referencia
  aprobada por Sergio `docs/arte/Ajustes_de_v_deo_del_arcade_de_camiones-2.jpg`,
  fondo sin controles incrustados. Uso autorizado en el proyecto, sin afirmar
  CC0 ni licencia de reutilización no confirmada.
- `assets/textures/ui/settings-icons.svg` y `slider-knob.svg`: vectores originales.
- `assets/textures/ui/loading-time.png`, `loading-clouds.png`,
  `loading-fajana.png` y `loading-tajogaite.png`: ediciones con IA de las
  correspondientes referencias visuales aprobadas por Sergio en `docs/arte/`
  (Subida al Time, mar de nubes, lava negra y Tajogaite histórico 2021).
  Solo ilustraciones, sin textos ni controles. Uso autorizado para el juego;
  no se atribuye CC0 ni licencia de reutilización no confirmada.
- `assets/textures/ui/loading-truck.svg` y `location-pin.svg`: vectores originales.
- `assets/textures/ui/hud-preview-art.png`: edición con IA de la referencia
  aprobada por Sergio `docs/arte/Br_jula_y_tablero_del_cami_n_bananero.jpg`.
  Fondo artístico de revisión visual, exclusivamente en la escena de prueba
  `hud_preview.tscn`; no se usa en la conducción ni representa el mapa real.
- `assets/textures/ui/hud-icons.svg`: vectores originales creados por el proyecto.

## Reconstrucción histórica del Time (23/12/2026, sustituida)

- `game/world/subida_al_time/generated/*.res` y la escena generada: geometría original del proyecto derivada del manifiesto ya atribuido de OpenStreetMap (ODbL 1.0) y Open-Meteo (CC BY 4.0). Se conserva el manifiesto sin alterar. El terreno interpolado no aumenta la precisión del DEM; el fondo fuera de cobertura, materiales y vegetación son artísticos. No se han descargado nuevos datos ni modelos.

## Camioneta y arte procedimental (23/12/2026)

- Modelo genérico original en `game/vehicles/truck_visual.gd` y
  `truck_mesh_builder.gd`: proporciones basadas en las dimensiones y fotografías
  aportadas por Sergio (referencia visual del vehículo cab-over 2008). No se
  copian ni distribuyen fotografías, texturas, matrícula, logotipos o marcas.
- Materiales de pintura, cielo, terreno, carretera y mar: shaders originales
  del proyecto (`cab_paint.gdshader`, `diorama_*.gdshader`). Vegetación y
  mampostería generadas por código; mismos datos geográficos atribuidos.
- Los paneles de curva, reflectores, puertas, contraventanas, matorral,
  aves del paraíso, piñas independientes y acabado de la camioneta son
  geometría y materiales originales generados por código. No se añaden
  archivos de terceros ni se modifican las atribuciones del mapa.

## Referencias diurnas de la LP-1 (24/12/2026)

- `docs/referencias-mapillary-dia.zip`: 132 fotografías diurnas de Mapillary,
  diciembre de 2025, licencia [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/),
  según el `indice.json` de la colección. Solo referencia visual, sin incorporar
  píxeles al juego ni exportar las imágenes como texturas. Atribución: autores
  de las imágenes de Mapillary; los identificadores, secuencias y fechas del
  índice identifican cada contribución (`https://www.mapillary.com/app/?pKey=<id>`).
  La extracción local queda excluida de Git y de la importación de Godot.

## Audio de camioneta (24/12/2026)

Los siguientes archivos de `assets/audio/dyna/` son copias de la colección
aportada por Sergio en `docs/sonidos-dyna.zip`:

| Ficheros | Fuente y licencia |
|---|---|
| `motor_diesel_ralenti.mp3`, `motor_aceleraciones_suaves.mp3`, `motor_aceleraciones_fuertes.mp3` | Joseph Sardin / BigSoundBank, sonidos [1145](https://bigsoundbank.com/truck-engine-s1145.html), [1146](https://bigsoundbank.com/truck-engine-small-accelerations-s1146.html), [1147](https://bigsoundbank.com/truck-engine-big-accelerations-s1147.html), CC0 (Iveco Daily diésel 3.0 usado como aproximación sonora, no grabación de una Dyna). |
| `arranque_y_parada_diesel.mp3`, `bocina_camion.mp3` | BigSoundBank, sonidos [0967](https://bigsoundbank.com/big-diesel-engine-s0967.html) y [2721](https://bigsoundbank.com/truck-horn-s2721.html), CC0; arranque de Kia Carnival diésel 2.9 (Joseph Sardin) y bocina de camión (Pierre Sibanarco). |
| `derrapes_neumaticos.mp3` | Joseph Sardin / [BigSoundBank 0500](https://bigsoundbank.com/tire-squeal-s0500.html), CC0. SHA-256 comprobado idéntico al MP3 oficial: AF16113A4A279CA8A87B41727684AFBA2840A7FF00E8E7BA6B3291E8FEAD01FA. |
| `impacts/impactMetal_{light,medium,heavy}_000...004.ogg` | Kenney, [Impact Sounds](https://kenney.nl/assets/impact-sounds), CC0-1.0; licencia confirmada en el sitio del autor. |

No se incorporan los restantes efectos de impacto que no utiliza el juego.
Se reproducen fragmentos y se ajustan volumen/tono/mezcla en tiempo de
ejecución; las grabaciones fuente no se alteran.

## Rediseño chibi de camioneta (24/12/2026)

- Geometría procedural original y materiales generados por código, inspirados
  en la ilustración aportada por Sergio para el rediseño. No se distribuye
  la ilustración, ni se incluyen marcas, logotipos o matrículas reales.

### Recortes y mezcla de vehiculo v3

Los WAV de `assets/audio/dyna/cuts/` son ediciones de las grabaciones CC0 ya
citadas de `docs/sonidos-dyna.zip`, sin audio externo. `idle`, `cruise` y `load`
proceden respectivamente del motor 1145, 1146 y 1147; `ignition`, `horn` y
`slip` de 0967, 2721 y 0500. `brush`, `panel`, `crush` derivan de metal ligero,
medio y fuerte de Kenney; `board` y `splinter` de madera media y fuerte;
`glass` de impacto de cristal medio (todos de Impact Sounds, CC0-1.0).
Se aplicaron recortes, ecualizacion, ajuste de amplitud, retiming y crossfades
sobre el PCM original para reducir transitorios artificiales y costuras.
El modelo de revoluciones sigue siendo una estimacion acustica de cinco
marchas de la Dyna 150, no una grabacion de ese vehiculo.

## Subida al Time 1:1 (24/12/2026)

La base de entrada y sus derivados están en `game/world/subida_al_time/`.
Consulta y descarga de cartografía el 24/12/2026. Se conserva la procedencia
por producto en `manifiesto-mapa.json`. El origen local es REGCAN95 UTM 28N
(EPSG:4083). Las cotas del terreno y las medidas visuales tienen incertidumbre.

- © OpenStreetMap contributors, [ODbL 1.0](https://www.openstreetmap.org/copyright).
  [Overpass](https://overpass-api.de/api/interpreter), consulta en el manifiesto.
  Ejes, enlaces, cruces, puentes y polígonos, reproyectados, recortados y con
  etiquetas seleccionadas. La base derivada de OSM se ofrece bajo ODbL 1.0
  en `manifiesto-mapa.json`, `buildings.json` y `osm_features.json`.
- PNOA-LiDAR IGN/CNIG/SCNE, [WCS MDT](https://servicios.idee.es/wcs-inspire/mdt),
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). MDT05
  Elevacion4083_5 en `terrain.json` y MDT25 Elevacion4083_25 en `horizon.json`
  (media 2 × 2). Filas sur a norte, cotas redondeadas al centímetro. Muestreo
  bilineal del eje y estimación de los tableros a partir de sus accesos.
- [PNOA Ortofotos de máxima actualidad](https://www.ign.es/wms-inspire/pnoa-ma),
  IGN/CNIG/SCNE, CC BY 4.0. En `road_widths.json` se conservan 28 lecturas
  visuales de secciones a 0,20 m/píxel, las peticiones y sus incertidumbres.
  Se interpolan los bordes, con extensión longitudinal estimada de los ensanches.
- [Gobierno de Canarias, Mapa de Cultivos de Canarias, La Palma 2022](https://datos.gob.es/es/catalogo/a05003638-mapa-de-cultivos-de-canarias1),
  [Canarias Datos Abiertos, CC BY 4.0](https://datos.canarias.es/portal/aviso-legal-y-condiciones-de-uso).
  `cultivos.json` reúne anillos en metros locales y clasificaciones agrícolas
  del recorte de LP_MCultivos_2022. El año de cultivo puede diferir del actual.
- Contribuyentes de Mapillary, diciembre de 2025, colección ya inventariada
  el 24/12/2026, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
  `survey.json` conserva identificadores 000–103, progresivas y observaciones
  por lado en subida bajo esa licencia. [Visor de la primera referencia](https://www.mapillary.com/app/?pKey=1405011341343631).
  Para las demás se sustituye pKey por el campo id. El índice carece de nombres
  de autor. Se usan observaciones visuales, sin imágenes ni texturas añadidas.

La escena, `manifest.tres` y los recursos de `generated/` combinan las mallas
con geometría y materiales originales del proyecto. Ninguna altura de edificio,
detalle de fachada ni posición individual de planta procede de un levantamiento.

- Mirador El Time: contornos aproximados de los aparcamientos digitados de IGN/CNIG/SCNE, PNOA Ortofoto máxima actualidad, CC BY 4.0; recorte adicional y referencia reproducible en `game/world/subida_al_time/mirador_layout.json`. Vías de acceso y huella del edificio: OpenStreetMap contributors, ODbL 1.0, IDs del mismo fichero. Decoración y geometría generadas por código; fotos de referencia no incorporadas ni publicadas, sin logos.- Aparcamiento de inicio y acceso sur al primer puente: contornos digitados a partir de PNOA máxima actualidad (IGN/CNIG/SCNE, CC BY 4.0), URL, recorte y SHA-256 en `game/world/subida_al_time/bridge_parking_layout.json`. Vías de referencia OSM (ODbL 1.0) identificadas en el mismo archivo. Geometría generada; no se incluyen ortofotos ni capturas de Street View.
- Cruce LP-1/LP-120 y Santuario de Las Angustias: IGN/CNIG/SCNE PNOA máxima actualidad CC BY 4.0, recorte, URL y hash en `game/world/subida_al_time/angustias_layout.json`. Vías y huella del templo OSM, ODbL 1.0. Arquitectura interpretada por código usando referencias públicas y aportadas, sin incorporar imágenes originales.

## Las Angustias – Puerto de Tazacorte · 25/12/2026

`game/world/subida_al_time/port/atlas.json` contiene datos locales en metros.
`port/sources.json` registra la consulta, URL, identificadores, autoría,
licencias y huellas SHA-256 de los insumos. Las mallas de `port/generated/`
son reconstrucciones del proyecto. No se redistribuyen fotos ni teselas WMS.

- © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright),
  ODbL 1.0. Ejes, sentidos, huellas y elementos costeros de la consulta
  Overpass del 25/12/2026 reproyectados en UTM 28N y recortados. La base
  derivada OSM del atlas se ofrece bajo ODbL 1.0.
- IGN/CNIG/SCNE, PNOA-LiDAR [MDT05](https://servicios.idee.es/wcs-inspire/mdt)
  y [PNOA Ortofotos de máxima actualidad](https://www.ign.es/wms-inspire/pnoa-ma),
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Cotas bilineales y
  20 lecturas visuales de bordes a 0,20 m/píxel, con incertidumbre declarada.
- La base agrícola de La Palma 2022 del Gobierno de Canarias coincide con la
  ya atribuida al Time, incluida su huella SHA-256. Se reutilizan los anillos.
- [Callejero IDECanarias, GRAFCAN](https://idecan2.grafcan.es/ServicioWMS/Callejero),
  seis consultas EPSG:32628 como referencia visual para interpretar los cruces.
  No se incorpora la cartografía del servicio ni se atribuye una licencia libre.
- Wikimedia Commons, referencias de Falk2, Frank Vincentz y Mike Peel
  (www.mikepeel.net), consultadas el 25/12/2026. En `port/sources.json` se
  incluyen para cada fotografía su página de origen, fecha, autor y enlace a
  su licencia. Se consultan para interpretar formas, colores y arquitectura.
  No representan posiciones de cámara coincidentes con la carretera completa.

## Flota chibi — 26/12/2026

Geometría, llantas, rotulación y materiales generados por código en game/vehicles. Las cuatro hojas privadas suministradas por el usuario son referencias visuales y no se incorporan como texturas ni archivos al repositorio. Los emblemas de fabricantes se estilizan; las denominaciones y rotulaciones históricas/de operadores se representan como referencias visuales, sin atribuirles licencia libre ni respaldo de sus titulares. Revisar uso de marcas antes de distribuir. No se incorporan nuevos recursos descargados ni sonido.

## Corsa CICAR Thrixel - 26/12/2026

Modelo original aportado por Sergio desde Thrixel: `game/vehicles/corsa_cicar_thrixel.glb`,
commit 8b14706, SHA-256 31a132c5e9462e540fb3ecf206b49b97edf858698c855af32983cfda1786897.
Se conserva sin modificar. El derivado `corsa_cicar_thrixel_polished.glb` se genera
con `node tools/polish_corsa_thrixel.mjs`: solo deformacion de los parachoques,
rejillas y difusor originales, y contraste de la rotulacion de puerta existente.
No se añaden modelos, fotografias ni marcas nuevas. Dos texturas incrustadas.
La licencia de redistribucion de Thrixel y las marcas comerciales no estan
verificadas: revisar antes de cualquier distribucion externa o release.

## Puerto de Tazacorte — actualización 27/12/2026

- OpenStreetMap contributors, ODbL 1.0, [atribución](https://www.openstreetmap.org/copyright). Nueva consulta Overpass, 843 elementos, 27/12/2026. Geometría vectorial derivada; conservar la atribución y las obligaciones ODbL.
- IGN/CNIG/SCNE, PNOA-LiDAR MDT05 y OrtoPNOA (mosaico 2024-05), CC BY 4.0. [MDT](https://servicios.idee.es/wcs-inspire/mdt), [ortofoto](https://www.ign.es/wms-inspire/pnoa-ma). Transformación: recorte, interpolación y secciones aproximadas de la carretera. No se incluyen ortofotos como texturas.
- Cabildo Insular de La Palma, inventario de palmeras (Gobierno de Canarias, Bejeque Medio Ambiente y Diseño SLL, FEDER de la Unión Europea), CC BY 4.0; fuente y términos detallados en `port/survey_20261227.json`.
- GRAFCAN/IDECanarias: solo consultas visuales; no se reutilizan imágenes, cartografía o geometría de su servicio de uso restringido.
- Panoramax / OpenStreetMap France: fotos de mcliquid (autor EXIF), publicadas por motocultrice y mcliquid (proveedores), [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). 20 y 24/12/2025, consultadas el 27/12/2026. Enlaces, autoría, fechas y coordenadas de las diez fotos utilizadas en `game/world/subida_al_time/port/reference_points.json`. Solo observación de características visibles, no texturas ni archivos fotográficos en el repo. Las láminas de comparación externas conservan esta licencia/atribución para la parte fotográfica y se entregan sin recortar las fotos, solo redimensionadas.
- Metadatos de adquisición, huellas SHA-256, mediciones y limitaciones en `game/world/subida_al_time/port/survey_20261227.json` y `sources.json`.

## Aparcamiento, puente y cruce de Las Angustias – 27/12/2026

- IGN/CNIG/SCNE, OrtoPNOA 2024-05, 0,20 m, CC BY 4.0: recortes WMS de referencia consultados el 27/12/2026; no se incrustan fotografías ni ortofotos. GRAFCAN/IDECanarias solo referencia visual, sin reutilización ni licencia libre atribuida. Consultas y hashes en `game/world/subida_al_time/start_survey_20261227.json`.
- Panoramax/OpenStreetMap France, imágenes de mcliquid y publicadas por motocultrice y mcliquid, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), 20/12/2025, consultadas el 27/12/2026. Fotos solamente de referencia, no activos. Enlaces, autoría, GPS y azimut detallados en `docs/revision-inicio-las-angustias.md`. Las comparativas externas llevan atribución y conservan la licencia de las fotografías.
