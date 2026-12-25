# Rendimiento: mundo, carga, HUD y exportación

## Cambios y límites

- Se reutilizan las 322 celdas de vegetación existentes; el flujo de juego
  activa las cercanas, prepara hasta ocho por refresco, mantiene un margen
  de precarga y libera las lejanas con histéresis. La primera zona se
  prepara durante la pantalla de carga. El editor y las pruebas directas
  del mapa conservan su carga completa.
- Las 88 mallas visuales más pesadas contienen 137 niveles de detalle
  indexados, con error de simplificación máximo 2.0 y bordes idénticos.
  El bake conserva los buffers de vértices, normales, color e índices base.
  No se modifica la topología de carretera, edificios ni la colisión
  del terreno. Los 239 cuerpos estáticos (784.968 triángulos físicos) se
  mantienen disponibles; no se arriesga la continuidad de la conducción
  desactivándolos sin una medición física específica.
- El loader espera carga real del mapa, instancia y valida y precalienta
  las celdas iniciales antes de mostrar 100%. Los porcentajes son pesos
  de fases, no estimaciones de bytes o tiempo. Las solicitudes en segundo
  plano canceladas se drenan sin bloquear. El mapa no se retiene al
  regresar al menú.
- El tacómetro conserva su cara estática y actualiza solo los elementos
  que cambian. El minimapa conserva todos los segmentos y consulta
  una rejilla local de 85 m. El barrido de cámara solo se reutiliza con
  transformación idéntica dentro del mismo tick físico; así se detectan
  incluso obstáculos añadidos o retirados. En movimiento se sigue
  ejecutando el control previo al dibujo.

## Medición local (Godot 4.7.2, RTX 3070 Ti Laptop)

Misma ruta y conducción controlada de unos 39 m por muestra, 1080p,
VSync desactivado, límite 144 FPS, MSAA desactivado. Muestras cortas
orientativas, no son un benchmark certificado ni garantizan un FPS mínimo.

| Zona | Primitivas antes | Primitivas después | FPS antes/después | p95 antes/después (ms) |
| --- | ---: | ---: | ---: | ---: |
| Time | 1.802.110 | 1.503.515 | 143,4 / 143,5 | 10,54 / 9,73 |
| Las Angustias | 2.376.809 | 1.825.807 | 121,9 / 123,4 | 22,45 / 22,99 |
| Puerto | 756.103 | 695.861 | 135,7 / 134,8 | 19,16 / 18,67 |

La reducción en Las Angustias es del 23,2%; el tiempo de fotograma aún
varía y el FPS medio no demuestra una mejora importante. Con límite 60 y
MSAA 4x, la media estuvo cerca de 60 en las tres zonas, pero p95 fluctuó
hasta 36,25 ms en Las Angustias con VSync desactivado. No bajar la calidad
ni afirmar que han desaparecido los tirones. Repetir con VSync real y
muestras más largas antes de ajustar sombras o colisión. Los tres recorridos
conservaron las seis piñas y el 100% de estado, sin impactos ni pérdida de apoyo.

En tres ciclos headless controlados la memoria estática medida por Godot
al volver al menú pasó de ~289,4 a ~48,7 MiB (unos 240,7 MiB liberados,
no es memoria total del proceso). Los recursos al volver son 73 frente
a ~1641 durante la conducción y antes quedaban 1606. No hubo crecimiento
entre reentradas. 69/322 celdas inicialmente residentes; en el benchmark
puerto se observaron 13/322. El índice del minimapa examinó como máximo
349 de 1768 segmentos en 84 posiciones y no perdió ninguno visible.

## Cómo regenerar y verificar

El motor fijado es el de la arquitectura. Los LOD son un posprocesado
reproducible, separado del bake geográfico. Después de regenerar la
geometría, ejecutar:

    godot --headless --path . --script res://tools/bake_terrain_lods.gd -- --apply

Sin --apply, solo informa. Rechaza cualquier candidato cuyos bordes o
datos base difieran. Se conservan intactos los recursos de colisión.

Validación Windows: tools/validate.ps1 -FullRoute; CI en Linux ejecuta
pruebas de lógica, colisión, sectores, reentrada/cancelación, LOD y HUD.
CI headless no mide tiempos de fotograma gráficos. Benchmark local real:

    godot --path . --script res://tools/benchmark_drive.gd -- --cap=144 --seconds=20 --msaa=0 --output=res://.godot/benchmark.json

Para la configuración de 60 FPS y monitor con sincronización vertical,
usar --cap=60 --msaa=2 --vsync. El benchmark registra p95/p99, pico,
FPS, draw calls, primitivas, memoria estática/VRAM del motor, sectores
residentes, distancia y estado de carga. No guarda ajustes ni partidas.
Comparar en igual equipo, visual, recorrido y resolución, idealmente
tres muestras repetidas; los límites absolutos varían con el equipo.

## Exportación

El preset Windows Desktop x86_64 excluye las referencias de desarrollo,
herramientas, pruebas y archivos fuente del bake, y conserva las licencias
y recursos de ejecución. La carpeta build está ignorada. Se necesita
la plantilla oficial de exportación 4.7.2-stable para generar un EXE
autónomo; no instalar otras versiones ni publicar versiones desde aquí.

Paquete PCK de prueba: 65.267.388 bytes (62,2 MiB), ejecutado desde fuera
del checkout con menú → carga → conducción. Licencias presentes y fuentes
Mapillary, pruebas, herramientas y MP3 originales excluidos. EXE autónomo
pendiente de la plantilla oficial de exportación.

Para repetir la exportación y comprobación aislada en Windows: tools/validate_export.ps1.
La prueba gráfica real de arranque mostró progreso 0, 5, 80, 90, 91, 92, 93,
95, 96, 97, 98, 99, 100; terminó directamente en conducción con HUD visible.

Ruta completa LP-1 verificada: 6.083,3 m, 46.150 ticks, sin caídas de
velocidad, contactos con pared ni pérdida de suelo; 6 piñas y 100% de
condición. Cámara 29/29 y manejo 44/44 a 30, 60 y 120 FPS. El recorrido
headless de ticks fijos no hereda el límite gráfico de FPS del jugador.
