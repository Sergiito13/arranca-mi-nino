# Subida al Time y Puerto de Tazacorte a escala 1:1

El eje LP-1 de `subida_al_time.tscn` empieza en el puente del Barranco
de Las Angustias (nodo OSM 294775726) y termina a la salida del Mirador
(nodo 9329894678). La ruta fuente mide **6.118,119 m** en planta. El eje
jugable, centrado entre los bordes de paso, mide **6.110,562 m** en planta.
La diferencia de 7,557 m (0,124 %) proviene del redondeo de vértices y el
centrado lateral. El factor uniforme es 1,0. El ramal de la LP-120 enlaza el cruce
con la playa, la Plaza de Canarias y el muelle del Puerto de Tazacorte.

`MapRoot` conserva la transformación identidad y el contrato de
[`MAP_CONTRACT.md`](../MAP_CONTRACT.md). Los grupos `Geometry/Terrain`,
`Roads`, `Buildings` y `Props` usan las máscaras de colisión 1, 2, 4 y 8.
`PlayerStart` conserva la posición de la explanada de acceso al puente.
Los identificadores de recogida y entrega se mantienen. La escena no controla misiones, vehículo, cámara, HUD ni iluminación.

## Regeneración sin red

Desde la raíz del proyecto con Godot 4.7.2 estable en el PATH, en un
checkout nuevo importa primero para registrar las clases del proyecto.

```powershell
godot --headless --path . --import
godot --headless --path . --script res://tools/generate_time_map.gd
godot --headless --path . --script res://tools/generate_time_port.gd
```

El tercer comando añade el Puerto y se puede ejecutar por separado sobre la
escena versionada. El segundo reconstruye la base y usa exclusivamente los JSON versionados en este
directorio. Escribe la escena y los `ArrayMesh` y `ConcavePolygonShape3D`
comprimidos en `generated/`. Se fija la semilla de las distribuciones.
Los identificadores internos de recursos y nodos de Godot pueden cambiar
entre guardados aunque las posiciones coincidan. El generador comprueba el
manifiesto, el límite de pendiente y `MapRoot.validation_errors()` antes de
guardar la escena. El diagnóstico de salida describe la geometría generada.
La revisión de conducción y las comparativas fotográficas son independientes.

Para actualizar deliberadamente la base desde los productos locales ya
normalizados se ejecuta primero el importador opcional y luego el horneado.

```powershell
godot --headless --path . --script res://tools/generate_time_map_source.gd
godot --headless --path . --script res://tools/generate_time_map.gd
```

El importador lee `.time-review/geodata/{normalized_map.json,photo_points.json,osm_query.txt}`
y `.time-review/photo-survey/typed-observations.json`. Usa `road_widths.json`
en el directorio de geodatos cuando existe, o el objeto integrado
`road_widths`. Descarta las rutas locales, las imágenes y las referencias
posteriores a la 103. Para hornear con otro suplemento explícito, añade
`-- --widths=res://.time-review/geodata/road_widths.json` al comando de
generación. Sin secciones disponibles el generador advierte y marca en el
Path3D una estimación de 6,2 m. El horneado entregado usa las 28 secciones.

## Geometría y límites

- Origen geográfico 28,6625° N, 17,9375° O. REGCAN95 UTM 28N, EPSG:4083,
  E 212894,8699 m, N 3174126,5569 m, cota interpolada 259,909 m. Las
  coordenadas de la escena son este local, cota menos el origen y norte
  local negado. Unidades métricas en los tres ejes.
- `generate_time_map_route.gd` retiene los 333 nodos OSM en la base y parte
  de las 1.556 muestras espaciadas como máximo 5 m. Sitúa 3.066 secciones
  cada 2 m como máximo, incluyendo estaciones de anchura y límites de puente.
  Redondea en planta con pesos 1, 4, 6, 4, 1 cada 2 m y desplaza el eje al
  punto medio de los bordes interpolados. Sobre las 1.556 progresivas, la
  desviación media y máxima antes de centrar son 0,048 y 0,513 m. Después
  de centrar son 0,339 y 1,550 m.
- Las elevaciones se filtran con un núcleo gaussiano de desviación 12 m,
  ajuste local, envolventes de pendiente máxima en ambos sentidos y tres
  pasadas cortas de suavizado. El límite de diseño es 14,5 %. El máximo
  generado es 14,495 %. El cambio absoluto frente a las cotas de entrada
  promedia 0,472 m y alcanza 8,482 m en la progresiva 1.965 m, justo antes
  del tercer tablero, donde el MDT desciende hacia el cauce. Son diferencias
  frente a la base, no errores medidos contra una rasante topográfica.
- `generate_time_map_terrain.gd` indexa los centros originales del MDT05
  (580 × 1.020, 5 m) y el horizonte (485 × 480, 50 m). Las filas avanzan al
  norte. Un recorte rectangular y cuatro bandas trianguladas unen los
  contornos. Se comparten normales y alturas entre teselas. El corredor
  subdivide 13.701 celdas a 1,25 m por interpolación para recortar las
  laderas sin sumar resolución topográfica. El ajuste bajo el asfalto deja
  15 cm de separación y se desvanece entre 1,95 y 5,2 m del borde. En los
  tableros conserva la caída del MDT. El océano se eleva 14 cm sobre la
  cota cero para separarlo de las celdas marinas.
- Resultado de terreno de 127 teselas con 2.054.192 triángulos, más 3.528 en
  las bandas. Los colisionadores de terreno reúnen 522.528 triángulos en el
  corredor y dos parcelas pequeñas. El horizonte y el mar son visuales.
- `generate_time_map_land.gd` extruye 1.138 huellas de edificio y representa
  342 estanques. El Mirador corresponde a la huella OSM 131386204. Se
  colorean 2.881 parcelas según sus anillos, incluidas 474 de platanera.
  Las 98 cubiertas oficiales tienen prioridad sobre OSM, que añade un
  invernadero sin solapamiento. Las cubiertas se recortan por celdas de
  12 m. Los accesos y el espacio de la LP-1 tienen prioridad sobre la
  vegetación y las mallas agrícolas.
- `generate_time_map_plants.gd` distribuye 19.924 instancias en 279 celdas
  MultiMesh de 120 m por especie. Plataneras, árboles, frutales y palmeras
  incluyen dos niveles de detalle. Se conserva `plant_patch.gd` para
  reconstruir en GPU los lotes guardados con el backend sin interfaz.
  Las distancias de descarte varían por especie. Densidades, individuos,
  alturas, materiales, detalles arquitectónicos y colores son artísticos.

## Calzada y referencias

`TrafficRoutes/lp1_principal` usa el centro de paso. Sus metadatos están
alineados con los puntos de `curve`, en orden de subida.

| Metadato | Contenido en metros |
|---|---|
| `road_widths_m` | `PackedFloat32Array` con ancho de paso completo, sin apartaderos |
| `chainage_m` | `PackedFloat32Array` con progresiva horizontal OSM original |
| `axis_offsets_m` | `PackedFloat32Array` con desplazamiento de centrado, positivo a la derecha |
| `extra_pavement_m` | `PackedVector2Array` con asfalto adicional a izquierda y derecha, ambos positivos |

Para obtener cada centro de carril se suma o resta al punto de la curva
el vector derecho horizontal normalizado multiplicado por
`road_widths_m[i] / 4`. La derecha es `Vector3(-d.z, 0, d.x).normalized()`
para la tangente de subida `d`. La distancia 3D horneada por `Curve3D` incluye
la pendiente y difiere de las progresivas cartográficas.

Las 28 secciones de PNOA son lecturas visuales a 0,20 m/píxel, con
incertidumbres declaradas de 0,5 a 1,0 m. El pavimento completo observado
abarca de 5,5 a 12,1 m, mediana 6,4 m. El ancho de paso usado para los dos
carriles va de 5,5 a 7,1 m. En 110, 360, 1.860, 2.110, 4.110 y 6.100 m se
interpoló el paso ordinario y se separaron los ensanches asimétricos. Sus
extensiones longitudinales se estiman localmente. Las referencias 061,
063, 078, 090 y 100–101 aportan otros apartaderos o explanadas con dimensiones
estimadas. Los 56 enlaces registrados producen 57 ramales de acceso, usando
hasta los primeros 24 m de sus vías cartografiadas.

| Vía OSM | Progresivas de tablero (m) | Pavimento aproximado (m) | Cotas ajustadas de extremos (m) |
|---|---:|---:|---:|
| 55759320 | 0–22,971 | 6,1 | 78,99–78,42 |
| 462199828 | 1.284,884–1.303,748 | 6,1 | 168,38–168,41 |
| 996321854 | 1.966,419–1.985,260 | 6,0 | 219,87–222,60 |

Las cotas parten de interpolar el terreno de aproximación a 8 m de cada
extremo y se ajustan con el perfil completo. Tableros, pilas, pretiles y
barandillas son reconstrucciones. Se usa una barandilla neutra en el primer
puente y azul y blanca en los dos documentados. No hay fotos de los primeros
181 m. En ese tramo la colocación se apoya en la cartografía.

`generate_time_map_road.gd` combina las presencias del inventario y los
segmentos de barreras de OSM. Entre fotos usa la observación más próxima
por progresiva y respeta los lados de subida y las aperturas de los cruces.
Los límites, alturas de desmontes, detalles de señales, tuberías, poste
solar y marquesina son aproximaciones. El shader `lp1.gdshader` aplica
bordes blancos y eje blanco discontinuo a la propia superficie, con un trazo
prolongado estimado a la salida del Mirador (102–103). No se reproducen
obras temporales ni vehículos de las referencias.

## Procedencia

El registro completo está en [LICENCIAS.md](../../../assets/LICENCIAS.md).
Los datos cartográficos se obtuvieron el 24/12/2026. El manifiesto JSON
conserva consultas, URL, metadatos de origen y hashes de los productos.

- © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright),
  ODbL 1.0, [Overpass](https://overpass-api.de/api/interpreter). Eje,
  edificios, barreras, cruces y entorno en `manifiesto-mapa.json`,
  `buildings.json` y `osm_features.json`.
- IGN/CNIG/SCNE, PNOA-LiDAR [MDT05 y MDT25](https://servicios.idee.es/wcs-inspire/mdt)
  bajo CC BY 4.0 en `terrain.json` y `horizon.json`. El MDT25 se promedia
  por bloques de 2 × 2. [Ortofotos PNOA](https://www.ign.es/wms-inspire/pnoa-ma),
  CC BY 4.0, secciones y peticiones en `road_widths.json`.
- Gobierno de Canarias, [Mapa de Cultivos de Canarias, La Palma 2022](https://datos.gob.es/es/catalogo/a05003638-mapa-de-cultivos-de-canarias1),
  CC BY 4.0, recorte de polígonos y categorías en `cultivos.json`. El año
  de clasificación limita la correspondencia con las fotos posteriores.
- Contribuyentes de Mapillary, diciembre de 2025, referencias diurnas
  [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
  `survey.json` contiene las observaciones, progresivas geográficas e
  identificadores 000–103 de la colección. Se consultan en
  `https://www.mapillary.com/app/?pKey=<id>`. Sin datos de autor nominal
  en el índice. No se distribuyen píxeles de las fotos en esta escena.

## Revisión local posterior al horneado

- El asfalto tiene una banda de contacto independiente de las subdivisiones de marcado y dos remates de 20 cm exclusivamente en los extremos; el Path3D geográfico no se alarga. Los apoyos de puente terminan bajo la losa. En la prueba de aristas se comprueban cuatro puntos independientes a 2 cm de cada rayo puntual que falle por precisión de coma flotante; se registran por separado y un fallo de cualquiera de los cuatro sigue siendo un fallo real.
- Correcciones a partir de las fotos: roca volcánica más oscura, muros no duplicados sobre cortes observados, mallas de invernadero menos saturadas, marquesina delante de la posición de la foto 061 y torre de celosía ilustrativa conforme a foto 002 y bloques de roca localizados antes de los puentes según fotos 021 y 034; posición/altura de estos hitos aproximadas, no medidas topográficamente.
- Capturas con `tools/capture_time_reference.gd`: rumbo de brújula corregido a rejilla, posición GPS proyectada al mismo punto longitudinal del carril de circulación (se informa el desplazamiento lateral), altura de cámara y FOV estimados, pitch relativo corregido por pendiente. Las imágenes de referencia se consultan localmente, no se incorporan al juego.
Validación del mapa revisado: 18.393 posiciones de calzada (cuatro juntas confirmadas mediante cuatro rayos a 2 cm), 15.330 consultas de chasis y ruedas sin solapamientos, cero intrusiones de terreno/obstáculos; 609 plantas verificadas. En conducción automatizada a 60 ticks/s, 6.083,3 m recorridos desde la primera sección interior hasta la última, 46.150 ticks, cero tirones, contactos de pared o pérdida de contacto con el suelo tras asentamiento inicial verificado; seis piñas y vehículo al 100 %. 144/144 comprobaciones de fase 0. Se capturaron 21 puntos geográficos, con ajuste medio GPS al carril de 2,54 m (máximo 11,52 m en el punto suplementario 103, menos fiable). Recorte central explícito para igualar el formato de la foto, originales conservados localmente. La cobertura de fotos comienza a 181 m; las formas y texturas de los elementos son interpretaciones low poly, no fotogrametría ni topografía de rasante.
- Los desmontes rocosos comparten perfiles entre estaciones y quedan cerrados, con la base y los extremos enterrados en el terreno. Las colisiones coinciden con la geometría visual y las alturas inferidas están limitadas por el relieve (no representan una medición topográfica de las paredes). Para regenerar solamente estos recursos, ejecutar Godot en modo headless con `--script res://tools/rebake_time_cliffs.gd`; la prueba `tests/time_cliff_seams.gd` verifica continuidad global y paridad visual/física. Se validaron 22 bloques, 21.992 triángulos, 32.988 aristas y cero aristas abiertas o no-manifold, además de la cobertura completa de calzada sin intrusiones.

## Mirador El Time y aparcamientos

La huella del local es OSM 131386204. Las dos explanadas se delimitan a partir de un recorte PNOA oficial de 165 × 255 m (CC BY 4.0, URL, coordenadas EPSG:4083 y SHA-256 en `mirador_layout.json`), sin publicar los píxeles. La prolongación jugable de 115 m utiliza los ejes OSM 494810532, 494810534 y 79753615 y conecta los dos extremos del aparcamiento de tierra (parking aisle 838571278). El eje original Path3D y sus colisiones se mantienen, y estos metros no se agregan a la ruta de reparto. El área de cemento aprovecha la rasante suave del ensanche antiguo, con un material limitado al contorno de la explanada. Los niveles se adaptan al MDT05 y se refinan localmente para evitar baches en los accesos. La fachada, cubierta, carpintería, terraza, mástiles, mobiliario, zona de parada y muros son interpretaciones low poly de las referencias visuales; no son una reproducción fotogramétrica ni contienen marcas o fotografías de terceros. Los aparcamientos quedan libres de vehículos estáticos.

El generador `tools/generate_time_map_mirador.gd` se integra en `tools/generate_time_map.gd`. Las pruebas `tests/time_mirador_access.gd` y `tests/time_mirador_drive.gd` comprueban apoyo, pendientes, obstáculos y conducción real hacia las explanadas (una colocación inicial por ensayo); `tools/capture_time_mirador.gd` reproduce los seis puntos de vista de inspección.
## Aparcamiento de inicio antes del primer puente

El nuevo punto de salida está en una plaza de la explanada anterior al puente LP-1 (trazado OSM 218015868, vías del aparcamiento 288717957 y 288717980; puente 55759320). `bridge_parking_layout.json` registra el recorte de ortofoto PNOA IGN/CNIG/SCNE CC BY 4.0, las coordenadas proyectadas en metros del juego, el hash y los contornos digitados. La anchura de asfalto resultante en las secciones del ensanche ronda 10,1–17,1 m (incluye carriles auxiliares y aparcamiento, no es una medición topográfica); el puente conserva los 6,1 m observados. Se representan diez plazas delimitadas por once líneas, doble línea blanca, separaciones discontinuas, flechas, acera, palmeras, bancos y pretil. La rasante estimada del acceso llega a la losa existente sin escalón. El eje `lp1_approach` se añade al minimapa sin modificar el eje `lp1_principal` de 6,11 km. El límite sur sigue siendo el límite del mapa; no se ha creado una segunda ruta de misión ni tráfico.

La prueba `tests/time_bridge_parking.gd` comprueba anchura utilizable, apoyo y volumen del vehículo y conduce desde `PlayerStart` al otro lado del puente con controles normales. El capturador `tools/capture_time_bridge_parking.gd` permite inspeccionar la escena sin alterar la partida. El aparcamiento se regenera con `tools/generate_time_map.gd`; las capturas de calle son referencias visuales privadas, no assets.

## Cruce LP-1 / LP-120 y Santuario de Las Angustias

`angustias_layout.json` conserva el recorte de ortofoto oficial PNOA (IGN/CNIG/SCNE, CC BY 4.0, EPSG:4083, 0,125 m/píxel, hash y URL), contornos, líneas digitizadas y los IDs de las vías de OpenStreetMap ODbL 1.0. El cruce triangular incluye cebreado, trazos de prioridad, líneas discontinuas y continuas, flechas, STOP y acceso a la parcela cercada. Se sustituyen únicamente las secciones de LP-1 entre 32,86 y 100,11 m conservando el eje, alturas de ambos carriles y empalmes; la rama LP-120 se añade al minimapa. El acceso al descampado es transitable con la camioneta. La huella del santuario (OSM 149165308), la plaza, palmeras y árboles son una interpretación low poly sobre la ortofoto; los detalles de fachada se contrastan con [Caminos Naturales, Santuario de Las Angustias](https://caminosnaturales.es/es/red-de-caminos-naturales/poi-detalle/ID.07.01.05.03/15c51126-da1c-48b3-9ba1-4d45148d76d6). No son una reproducción fotogramétrica ni se distribuyen píxeles de Street View o PNOA.

`tests/time_angustias_access.gd` valida las superficies, obstáculos y dos recorridos con física real: hacia el santuario y hacia el descampado. Las nuevas mallas se generan mediante `tools/generate_time_map.gd`; el capturador `tools/capture_time_angustias.gd` permite inspeccionar cada punto. La ampliación al Puerto continúa este ramal desde el borde sur del pavimento.

### Marcas viales y carga grafica local

Las marcas se generan desde `angustias_layout.json` en una mascara R8 de 6000 x 3720 (24 texeles/m), recortada al pavimento, con mipmaps y perfiles suavizados en pantalla. El asfalto conserva una sola superficie: no hay cintas de pintura superpuestas, colisiones adicionales ni sombras de las marcas. Bordes, discontinuas, isleta, cebreado, triangulos de ceda el paso y flechas se contrastan con PNOA. La senal vertical STOP conserva su ubicacion y se renderiza sin iluminacion dependiente del sol. La ortofoto no se distribuye. Para cambiar solamente la pintura: `godot --headless --path . --script res://tools/generate_time_map.gd -- --angustias-markings-only`.

Cuatro teselas visuales DEM cercanas al cruce se subdividen espacialmente en celdas de 105 m; la camara no necesita dibujar todas las caras lejanas de una tesela grande. Se verifico el multiconjunto exacto de las 257.019 caras originales antes de retirar las mallas sustituidas. Las colisiones originales permanecen byte a byte; no se cambia fisica ni relieve. `tests/time_angustias_visual.gd` protege el contrato, numero de triangulos y material de marcas. Las pruebas de acceso validaron 1.638 rayos y dos recorridos con 0 contactos, 0 fotogramas sin apoyo, 6/6 pinas y vehiculo al 100%; cobertura LP-1: 18.393 comprobaciones sin errores y 15.330 consultas de volumen sin solapes.

Medicion local reproducible: `godot --path . --script res://tools/benchmark_time_angustias.gd -- --mode=final --output=...`, Godot 4.7.2 Compatibility, RTX 3070 Ti Laptop, 2560 x 1440, VSync desactivado; seis vistas estaticas, 1,5 s de calentamiento y 3,5 s de muestras cada una. En el cruce 3.438.660 -> 2.532.475 primitivas por fotograma (-26,35 %); FPS medios 283 -> 312; p95 4,25 -> 5,38 ms. El intercambio es mas draw calls por mejor recorte espacial; el p95 no mejoro en esta pasada. No equivale a una medicion en conduccion ni demuestra eliminacion de todos los tirones. Tras la medicion solo se corrigieron las posiciones de unas marcas en la misma mascara/material.
#### Plantillas de señalización españolas

La versión de pintura usa como referencia visual la [Norma 8.2-IC](https://cdn.transportes.gob.es/portal-web-transportes/carreteras/normativa_tecnica/12_equipamiento_vial/8_2ic1987fomento1.pdf) y el [catálogo de marcas del Reglamento General de Circulación actualizado en 2025](https://www.boe.es/eli/es/rd/2025/06/10/465). Se reproducen las plantillas para vías de hasta 60 km/h como criterio artístico del juego, no como certificación de velocidad, diseño o señalización de la LP-1 real. M-1.3: trazo de 2 m y vano de 5,5 m, ancho 0,10 m; M-4.1: línea transversal de 0,40 m, M-4.2: 0,80/0,40 m con ancho 0,40 m; M-5.2: flecha de frente de 5 m, fuste 0,15 m; M-6.5: triángulo de 1,20 x 3,60 m, punta hacia el conductor; M-6.4: inscripción STOP estilizada de 2,09 x 1,6 m; M-7.2B: cheurones 2:1, bandas de 0,40 m y huecos de 1 m recortados al contorno PNOA. Se suavizan los vértices de las líneas y las marcas de giro quedan orientadas con su carril. El acceso de tierra conserva su señal vertical, sin inventar pintura sobre tierra. Las colocaciones son interpretaciones de la ortofoto; no se distribuyen imágenes del catálogo. La prueba visual valida áreas y muestras de la máscara en metros, huecos, orientación y recorte. Nada cambia en la geometría, los materiales de fuera del cruce ni la física.

## Las Angustias → Puerto de Tazacorte

En la misma escena, `TrafficRoutes/lp120_puerto` parte del cruce con la LP-1,
desciende por la LP-120 y continúa por la LP-2 junto a la playa hasta el acceso
rodado al puerto. El mapa conserva el origen REGCAN95 UTM 28N (EPSG:4083),
la escala 1:1 y la transformación identidad. Las cotas usan el mismo origen
de 259,909 m. X apunta al este y Z al sur.

### Horneado incremental

Con la escena versionada y Godot 4.7.2, basta este comando desde la raíz
después de importar por primera vez las clases del proyecto.

```powershell
godot --headless --path . --script res://tools/generate_time_port.gd
```

La pasada reutiliza la escena del Time con el cruce ya construido. Sustituye
los grupos `Puerto` de las cuatro categorías de geometría y las once rutas
que enumera `PATHS`. Para modificar una tesela, recupera su recurso base desde
`port_original`. Guarda las variantes y colisiones en `port/generated/`.
Mantiene el océano, el horizonte, los fragmentos de 105 m del cruce, la
máscara de pintura de Angustias, los prototipos vegetales, los edificios y
los invernaderos originales. Descarta plantas que invadirían el nuevo vial.
El horneado completo de la base con `generate_time_map.gd` requiere ejecutar
a continuación la pasada del Puerto.

El atlas se distribuye en [port/atlas.json](port/atlas.json). Godot solo
necesita los datos versionados. Para actualizar el atlas deliberadamente
desde los productos de adquisición archivados en `.time-review/port-geodata/`,
ejecuta `node tools/normalize_time_port.mjs` antes de hornear. El importador
trabaja sin red. Comprueba el hash de los cultivos, los recortes PNOA y la
proyección de los nodos frente a las coordenadas de adquisición.

### Ejes y medidas

| Ruta | Función | Longitud en planta de referencia |
| --- | --- | ---: |
| `lp120_puerto` | Cruce, LP-120, LP-2 y entrada al puerto | 2.226,65 m |
| `lp120_retorno` | Sentido de vuelta por la isleta de Taburiente | 71,17 m |
| `plaza_acceso`, `plaza_entrada`, `plaza_salida` | Accesos a la glorieta urbana | 17,52 / 61,46 / 63,83 m |
| `plaza_giro`, `plaza_aparcamiento` | Giro y vial de aparcamiento | 31,38 / 91,58 m |
| `puerto_glorieta` | Anillo de circulación del puerto | 43,92 m |
| `puerto_muelle`, `puerto_retorno`, `puerto_salida` | Ramales del muelle y salida | 170,84 / 16,71 / 69,64 m |

Los 1.548 puntos de la ruta principal incluyen 141 muestras de la rama
preexistente `lp120_angustias` en sentido inverso. La unión se apoya en los
bordes del pavimento anterior a 205,37 m del cruce. En esa zona manda la
geometría del cruce existente, con su ensanche y sus marcas. Los accesos
menores son bocas parciales de vías OSM. El paseo peatonal queda fuera
de la red. La longitud de referencia se mide en el trazado fuente, antes
del suavizado y de los ajustes de centrado.

- `chainage_m` contiene la distancia acumulada en planta. Para la LP-120 se
  usan 53 nodos fuente hasta 1.691,298 m y un perfil MDT05 de 363 muestras
  con separación máxima de 5 m.
- `road_widths_m` recoge el ancho de circulación y `axis_offsets_m` el
  desplazamiento del centro ya aplicado. Derecha positiva mirando al puerto.
  En `atlas.widths` cada fila guarda estación, borde izquierdo negativo,
  borde derecho positivo, incertidumbre, nota e índice de ortofoto. Las 20
  secciones visuales a 0,20 m/píxel dan 6,4–7,6 m con incertidumbre de
  0,6–1,0 m. La interpolación se aplica desde la unión tras una transición
  de 13 m. En los primeros 205 m los anchos son orientativos y se conserva
  el eje de Angustias.
- `extra_pavement_m` separa el espacio adicional izquierdo y derecho,
  incluido el aparcamiento longitudinal estimado en 2,05 m. Tras la última
  sección PNOA se estiman anchos según el tipo y sentido de la vía. La LP-2
  se interpreta con 6,7 m y la entrada al puerto con 4,5 m. Las aceras y
  pretiles pertenecen a objetos separados.
- El ajuste vertical suaviza cotas bilineales con pesos triangulares y limita
  el cambio de altura entre muestras al 11,6 % en el eje nuevo. En 315
  muestras MDT05 de la LP-120 desde la unión, el valor cuadrático medio
  de las diferencias de cota es 0,70 m y el máximo absoluto es 3,48 m a los
  223,64 m. Los tableros OSM 56002880 y 997799245 ocupan las estaciones
  1.854,88–1.897,17 y 2.124,71–2.136,27 m. Su altura se estima a partir
  de las aproximaciones. El recorte del relieve respeta la caída inferior.

### Paisaje, fuentes y límites

El horneado modifica 12 fragmentos visuales de terreno y añade 8.225
triángulos de colisión terrestre en el corredor de 23 m alrededor de los
ejes. Mantiene la triangulación original del MDT05. El polígono OSM
239193217 está marcado como río intermitente. La pasada omite el antiguo
estanque aislado `Ponds_28_32` de la escena y usa el contorno para pintar y
poblar el lecho pedregoso seco. Conserva los depósitos agrícolas restantes.

La ampliación incorpora 95 huellas nuevas, 169 elementos portuarios y
1.114 plantas agrupadas en 41 celdas MultiMesh. La silueta blanca de
Nuestra Señora del Carmen respeta la huella OSM 183191626. Se interpretan
el campanario abierto, las celosías, el frontón, la plaza y las pérgolas.
Las alturas sin etiqueta, las fachadas, los postes, las luces, las
protecciones, la pintura y el mobiliario se aproximan con formas propias.
Los puntos de referencia para revisar son el empalme, la curva de entrada
al núcleo en 1.691 m, el STOP junto a 1.748 m, los dos puentes y las
conexiones de la glorieta con el muelle. La validación de contrato del
horneado es independiente de las pruebas de conducción y visibilidad.

[port/sources.json](port/sources.json) registra la adquisición del
25 de diciembre de 2026, consultas, URL, autores y huellas de archivo.
Se usan © OpenStreetMap contributors (ODbL 1.0), IGN/CNIG/SCNE MDT05 y
ortofotos PNOA (CC BY 4.0), y el Mapa de Cultivos de Canarias 2022
(CC BY 4.0). Se consultaron seis hojas del callejero IDECanarias GRAFCAN
en EPSG:32628 y trece fotografías de Wikimedia Commons. Las vistas 00–04
aportan contexto del barranco y 09–12 de la iglesia y la plaza. Tienen
fechas y perspectivas diversas, sin cobertura continua a ras de carretera.
Las imágenes se mantienen fuera del repositorio. Véase
[LICENCIAS.md](../../../assets/LICENCIAS.md).

### Independent verification of the port extension

The normal map entry point passed 170 checks, including the complete route
inventory consumed by the existing minimap. The original LP-1 passed 18,393
road support checks, 15,330 chassis/tyre clearance checks and its geographic
source comparison. The port route passed 8,904 road/terrain/obstacle queries
across the centre and both lanes. The measured maximum sampled longitudinal
grade is 11.82%. A simulated run with the actual truck and existing physics
covered 2,218.69 m in 26,530 physics ticks without wall contacts or airborne
frames, retaining six bunches and 100% condition. This is a controlled static
map test, not traffic testing or a guarantee at every driving speed.

```powershell
godot --headless --path . --script res://tests/time_tazacorte_port.gd
godot --headless --path . --fixed-fps 60 --script res://tests/time_tazacorte_port.gd -- --drive
```

The 14 PNOA comparison stations were rendered north-up with a 360 m square
orthographic crop matched to the actual 0.20 m/pixel references. Four additional
station images around the port are listed in `port/surface_landcover.json`.
Their observed black volcanic beach, marina surfaces and small roundabout
paint were used in a visual correction, without changing collision meshes.
The 14 separate perspective captures are game views, not matched photographs;
KartaView returned no images at seven sampled stations. Commons views are
secondary landmark references and do not establish today's exact lane markings.
Side streets, architecture and parking details remain simplified, and the final
part of LP-2 uses estimated paved widths rather than field-surveyed sections.