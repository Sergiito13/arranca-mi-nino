# Bloque 3 — Las Angustias a Puerto de Tazacorte

Revisión local del 27 de diciembre de 2026 con Godot 4.7.2. Se conserva la escala 1:1 del mapa y el datum de 259,909 m. Solo se regenera la ampliación Puerto y sus rutas; no hay cambios de Dyna, Corsa, HUD, sonidos, físicas, arranque ni misiones. El generador incremental conserva la escena Time, los grupos de otras zonas y sus recursos.

## Fuentes y método

- Nueva consulta de OSM Overpass (843 elementos, 27/12/2026); trazado LP-120 y conexiones, puentes, huellas de edificios y cultivos. Nueva extracción MDT05 de IGN/CNIG/SCNE, 5 m; ortofoto PNOA mayo 2024, 0,2 m nativo (muestras solicitadas 0,125 m): **83 secciones** de anchura, **8 ensanches/apartaderos** y continuidad interpolada. La resolución de la imagen no es una precisión topográfica; anchos, cotas y alturas son estimados entre observaciones. Se conserva la información de cultivo oficial de 2022 previamente descargada; no representa medición de campo 2026.
- Inventario de palmeras del Cabildo, 9 posiciones adicionales delimitadas por el estudio; huellas de tejados y árboles observados en la ortofoto. GRAFCAN/IDECanarias consultada solo visualmente por limitaciones de reutilización. No se empotran fotografías ni mapas de teselas.
- Panoramax obtenido el 27/12/2026: fotos de calle del 20 y 24/12/2025, autor EXIF mcliquid, proveedores motocultrice y mcliquid, CC BY-SA 4.0. Las 10 vistas principales y vistas auxiliares aportan evidencias de marcas, muros, pretiles, fachadas y mobiliario. Fuente, fechas, enlaces, coordenadas y azimut individual en `game/world/subida_al_time/port/reference_points.json`. Metadatos de adquisición, huellas SHA-256, mediciones y condiciones de uso en `port/survey_20261227.json`, `port/sources.json` y `assets/LICENCIAS.md`.
- Nuevas secciones de pintura por distancia real, bordes y eje blancos, marcas de estacionamiento, paso peatonal, flechas, ceda el paso, parada y cebreado; nuevos pretiles, tramos metálicos, muros y verjas, aceras texturizadas con geometría, accesos, luminarias, paneles locales, mejoras de vegetación y elementos marítimos. Los elementos y alturas no confirmados son interpretaciones low-poly; no afirmamos que el mapa completo sea calcado.
- Regeneración incremental: 295 recursos, 14 mallas de terreno, 8238 triángulos nuevos de colisión de terreno, 24 cintas de carretera, 4346 triángulos de carretera, 37 tramos visuales, 95 edificios, 1151 plantas en 50 celdas, 169 elementos marítimos. No se eliminaron emplazamientos de plantas existentes.

## Reproducción

Desde el repo, con Godot 4.7.2 y los archivos normalizados versionados:

```powershell
& $godot --headless --path . --script res://tools/generate_time_port.gd
& $godot --headless --path . --script res://tools/bake_terrain_lods.gd -- --apply --port-only
& $godot --headless --editor --import --path .
& $godot --headless --path . --fixed-fps 60 --script res://tests/time_tazacorte_port.gd -- --drive
& $godot --path . --script res://tools/capture_port_reference.gd -- --input=game/world/subida_al_time/port/reference_points.json --output=build/port-reference-block3
.\tools\compose_port_reference.ps1 -Captures build/port-reference-block3 -Photos <carpeta-local-de-fotos-Panoramax>
```

La última orden requiere las fotos separadas obtenidas de los enlaces registrados, con nombres del índice local. Nunca se incorporan como texturas, ni se añaden al repositorio. La cámara compara cada posición WGS84 transformada a UTM28 local, conservando el azimut registrado; por incertidumbre GPS y perspectiva de cámara dentro del coche, se ajusta al carril correspondiente a su sentido o al centro de un carril único. Se precargan los sectores según cada cámara usando la lógica nativa. Altura 1,65 m y FOV vertical 53° estimados; la inclinación sigue la pendiente y un desplazamiento de −2°. Precisión horizontal publicada 4 m: ajuste efectivo 0,40–5,75 m, **P10 especialmente impreciso**. El campo visual de las fotos reales no se conoce, por lo que la coincidencia del encuadre no constituye una comprobación métrica. Fotos con tamaños originales variables, sin recorte y redimensionadas; los archivos comparativos conservan atribución junto a cada foto.

## Validación física y no regresión

| Comprobación | Resultado local |
|---|---|
| Soporte del Puerto (tres rayos por cada 0,75 m) | 8904/8904, sin huecos ni terreno/obstáculos en trayectoria válida; pendiente máx. 12,20 % |
| Conducción Dyna cargada (trazado completo, controlador automático) | 2965/2967 estaciones (fin objetivo), 26529 ticks, 2218,274 m recorridos, 0 muros, 0 pasos en el aire, 6/6 piñas, condición 100 % |
| Longitud de curva hor. y 3D del Puerto | Curva Godot 2224,515 m; no confundir recorrido del vehículo con longitud del eje |
| Time — soporte y clearance | 18.393 comprobaciones, 15.330 consultas chasis/neumáticos; 0 fallos, 0 solapamientos, 0 intrusiones; altura máx. error 0,033 m |
| Geodatos LP-1 | PASS, desviación 0,123 %, máxima 1,55 m, 0 incidencias |
| Angustias visual | 0 fallos |
| Streaming | 331 celdas, 69 residentes inicialmente, 243 cuerpos de colisión sin cambios en el ciclo de streaming |
| Importación Godot | OK |
| Capturas GPU | 10/10, RTX 3070 Ti, sin imágenes simuladas fuera del motor |

La primera prueba detectó 35 coincidencias con `PortSidewalks_1391` entre aproximadamente 2187,75 m y el final de ese tramo. La ortofoto `pn12` y las fotografías muestran un **acceso de un solo carril**, no de dos: las secciones de `atlas.json` miden 4,4 m (2155), 4,5 m (2178), 3,6 m (2192), 3,7 m (2206), 4,1 m (2216); excluyen el cebreado. La prueba anterior exigía la cabida de dos carriles de camioneta en una aproximación unidireccional. Se conservan las tres sondas de soporte y terreno en toda la ruta y las comprobaciones de chasis en las franjas central y laterales anteriores a la transición; solo se transita al centro entre s=2160 y 2180 m de la curva horneada, en vez de pedir una trayectoria sobre el bordillo. No se han eliminado colisiones ni ensanchado el carril para aprobar. Con la trayectoria central la Dyna llegó sin impactos ni pérdidas. Esto no sustituye una prueba manual de maniobras en el puerto.

## Comparaciones de calle (P01–P10) y diferencias pendientes

| Punto / foto | Progresiva | Evidencia contrastada | Diferencia visible pendiente |
|---|---:|---|---|
| P01 / A117 | 126,3 m | Cierre blanco a la izquierda, muro oscuro y cultivos a derecha | Fachada y muro simplificados, silueta de ermita y aparcamiento por afinar |
| P02 / A144 | 272,3 m | Límite 50, cambios de pretil y dirección descendente | Proporción y textura de roca y plantas distantes no idénticas |
| P03 / A170 | 488,0 m | Mampostería/celosía y paredes del barranco | Tamaño y aspecto de las piedras, vegetación baja y material de pretil |
| P04 / A193 | 665,8 m | Garganta con caseta clara y muro alto | Caseta y horizonte están simplificados; mampostería más regular que la real |
| P05 / A220 | 847,6 m | Panel verde de entrada al municipio, dos postes y ensanche | Panel/alturas y texturas de terreno son aproximados |
| P06 / A236 | 960,0 m | Señal 40, nave blanca, margen y barranco | Detalle de la nave, verjas, vegetación y faroles todavía menor |
| P07 / A296 | 1337,6 m | Paso peatonal a la derecha y señal, aceras | Fachadas y cubiertas simplificadas; entorno urbano requiere más volumen |
| P08 / A346 | 1682,1 m | Bifurcación y rejilla transversal | Trama urbana y horizonte, mobiliario/vegetación por afinar |
| P09 / A400 | 1862,9 m | Puente, acera, faroles y paredón rocoso | Altura y perfil del paredón, pretil, volumen de edificios y vegetación |
| P10 / B130 | 2200,0 m | Flechas, cebreado, ceda y entrada al puerto | Muro y elementos portuarios simplificados, encuadre con desplazamiento GPS mayor que 4 m |

Las diez comparativas reproducibles se entregan en `build/port-reference-block3/P01-comparison.png` a `P10-comparison.png`, no se versionan por tamaño/licencia. Se debe decidir visualmente si el nivel low-poly logrado es aceptable. Las fachadas, contornos del barranco, texturas, vegetación y señales aún pueden diferir en detalle y posición; los anchos y alturas no se verifican con estación total. No se inicia ninguna misión hasta aprobación de Sergio.

Corrección CI posterior: el horneado incremental elimina LOD de los recursos visuales regenerados; el paso `bake_terrain_lods.gd --apply --port-only` restaura únicamente los LOD ausentes del Puerto y conserva sus vértices/índices base y fronteras exactos. 10 recursos, 184266 a 69570 triángulos en el nivel mínimo; no se modifican colisiones ni el Time.
