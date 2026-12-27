# Ensayo medible de conducción — bloque 1

Fecha: 27-12-2026 (Canarias). Godot 4.7.2 estable, física a 60 Hz. Ensayos sobre el mapa y las escenas de vehículo existentes; no hay cambios de físicas, geometría, Dyna principal, guardado, cámara ni HUD de producción.

## Reproducción

Desde la raíz del proyecto (Godot debe ser la versión fijada):

> godot --headless --path . --fixed-fps 60 --script res://tools/validate_driving_comparison.gd -- --output=build/driving-comparison.json

El archivo JSON contiene únicamente resultados de simulación. La prueba completa es costosa: tres recorridos de aproximadamente 6,1 km y ensayos controlados. La CI conserva la prueba completa previa de la Dyna y añade una comparación breve de los tres vehículos, más los escenarios controlados:

> godot --headless --path . --fixed-fps 60 --script res://tools/validate_driving_comparison.gd -- --quick

Para obtener capturas, crea previamente el directorio de salida y ejecuta con el dispositivo gráfico activo:

> godot --path . --windowed --disable-vsync --fixed-fps 60 --script res://tools/validate_driving_comparison.gd -- --capture-only --capture-dir=build/drive-comparison-captures --output=build/drive-comparison-captures/capture-metadata.json

El modo de capturas recorre 15 s desde aproximadamente el PK 0+900, utiliza los nodos de luz y ambiente de la escena de conducción y guarda una imagen por vehículo. No equivale al recorrido completo y no se usa para inferir su duración. Las imágenes se conservan fuera de Git; se regeneran con la orden anterior.

## Método y criterios

- Vehículos: Dyna vacía (1.270 kg), Dyna con seis piñas (1.474 kg), Opel Corsa CICAR de Thrixel sin ocupantes/carga adicional (1.090 kg).
- Se carga directamente la escena de mapa publicada, la ruta LP-1 real y sus anchos almacenados por punto. Se coloca cada vehículo en el mismo carril al inicio y se espera contacto con la carretera. Desde ese momento no se teletransporta ni se alteran recursos de físicas.
- Conductor automático reproducible mediante controles normales de VehicleDrive; mismo objetivo de velocidad conservador (fracción normalizada al límite de cada coche, entre unos 8 y 30,5 km/h según curvatura). No es una competición de potencia ni una simulación de piloto humano.
- Avance por estación del eje vial, aproximado por el punto de carril más próximo; tramos delimitados cada kilómetro y último parcial. Tiempo medido en ticks físicos, no reloj ni FPS. El recorrido de control es desde el punto 3 hasta el antepenúltimo tramo válido, no una vuelta completa a La Palma.
- Balanceo medido en el eje Z local del nodo visual de suspensión existente, no como inclinación absoluta del suelo. Se registra el máximo en los tramos donde el rumbo próximo cambia más de 0,25 radianes (~14,3°). El pico de pendiente del solucionador de contacto puede incluir normales de aristas y **no** es una pendiente cartográfica.
- Éxito esperado del recorrido: cubrir la estación final, 100 % de condición, carga intacta, cero ticks en pared o sin contacto con suelo y cero caídas bruscas de velocidad (de ≥8 a <3 km/h en un tick). Si falla, se guarda posición/tick del primer contacto anómalo, y debe investigarse sin modificar automáticamente el juego.
- Ensayos adicionales: carriles sintéticos controlados separados del mapa real, superficie seca, reposición íntegra del estado entre maniobras. Arranque desde reposo durante dos segundos en rampa de +12 %; frenada a fondo tras alcanzar aproximadamente 40 km/h en descenso de -12 % (distancia horizontal); badén unilateral de 7 cm a 9 km/h, bordillo de 12 cm a 8 km/h y tentativa peligrosa a 40 km/h. El Corsa se mide sin carga adicional. El ensayo peligroso no es una recomendación de conducción.

## Resultados de carriles sintéticos

| Indicador | Dyna vacía | Dyna 6 piñas | Corsa CICAR |
|---|---:|---:|---:|
| Salida +12 %, velocidad a los 2 s (km/h) | 36,65 | 31,56 | 32,98 |
| Avance inicial (m horizontales) | 10,67 | 9,17 | 9,37 |
| Retroceso (m) | 0,00 | 0,00 | 0,00 |
| Entrada a frenada -12 % (km/h) | 39,96 | 39,91 | 40,10 |
| Distancia de frenada (m horizontales) | 6,45 | 7,64 | 7,80 |
| Tiempo de frenada (s) | 1,18 | 1,40 | 1,43 |
| Pico de diferencia de altura de ruedas en bache unilateral (m) | 0,0398 | 0,0398 | 0,0366 |
| Bache 7 cm, condición % / carga restante | 100 / 0 | 100 / 6 | 100 / 0 |
| Bordillo 12 cm lento, condición % / carga restante | 100 / 0 | 100 / 6 | 97,78 / 0 |
| Bordillo 12 cm a velocidad excesiva, condición % / carga restante | 67,78 / 0 | 67,78 / 6 | 62,22 / 0 |

La carga alarga la frenada de la Dyna aproximadamente un 18,4 % y reduce la velocidad tras dos segundos un 13,9 %. Ambos estados de Dyna cruzan el bordillo lento, pero el Corsa se detiene por encima de su altura de bordillo calibrada de 9 cm y sufre daño leve. Al intentar atravesar el bordillo a 40 km/h se observan daños y pinchazo (máscara 1), sin atravesarlo. El golpe fuerte no pierde piñas en la Dyna: conserva 6/6 aun con condición 67,78 %. Es una observación reproducible que conviene valorar como diseño de pérdida de carga; no se ha alterado el comportamiento para forzar otra cifra. El bache lento no produce pérdidas ni daño.

## Capturas

En las tres muestras, el avance de referencia fue 118,77 m en 15 s, con velocidad máxima de aproximadamente 30,49–30,50 km/h. Cero choques/despegues y 100 % de condición. Dyna cargada mantiene 6/6 piñas. Capturas auténticas del render local con la misma carretera, cámara y luz del juego:

- dyna-empty.png.
- dyna-loaded.png.
- corsa.png.

El veredicto visual y de tacto humano corresponde a Sergio. No se modifican las físicas en esta fase.



## Resultados del recorrido completo LP-1

Mediciones de la escena actual (código de vehículos en 8a4835a), con repetición de los carriles de contraste al final. **37/37 comprobaciones superadas tanto en el recorrido completo como en el modo rápido.** Las tres configuraciones completaron el avance de referencia de 6.119,06 m; no hubo bloqueos ni contactos anómalos registrados. El tiempo es simulado, no la duración real de ejecución del programa.

| Indicador | Dyna vacía | Dyna 6 piñas | Corsa CICAR |
|---|---:|---:|---:|
| Tiempo total simulado (s) | 768,97 | 769,20 | 767,87 |
| Ticks físicos | 46.138 | 46.152 | 46.072 |
| Velocidad máxima (km/h) | 30,65 | 30,68 | 31,22 |
| Balanceo máximo en curvas cerradas (°) | 0,681 | 1,067 | 0,630 |
| Aceleración lateral máxima (m/s²) | 3,436 | 3,369 | 3,488 |
| Distancia máxima al punto de carril más próximo (m) | 1,270 | 1,245 | 1,280 |
| Ticks en pared / sin suelo / caídas de velocidad | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| Condición al llegar (%) | 100,00 | 100,00 | 100,00 |
| Carga al llegar (unidades) | 0/0 | 6/6 | 0/0 |

| Tramo desde el inicio del ensayo (m) | Dyna vacía (s) | Dyna 6 piñas (s) | Corsa (s) |
|---|---:|---:|---:|
| 0–1.000 | 130,97 | 131,13 | 130,82 |
| 1.000–2.000 | 124,83 | 124,83 | 124,60 |
| 2.000–3.000 | 128,80 | 128,82 | 128,58 |
| 3.000–4.000 | 122,93 | 122,97 | 122,83 |
| 4.000–5.000 | 123,12 | 123,12 | 122,97 |
| 5.000–6.000 | 122,78 | 122,80 | 122,58 |
| 6.000–6.119,06 | 15,53 | 15,53 | 15,48 |

El mismo controlador conservador produce tiempos muy próximos; no se puede colegir de estos que los tres vehículos tengan igual potencia. El balanceo visual máximo de la camioneta cargada aumenta alrededor del 57 %. La Dyna registra un pico aislado de pendiente de contacto de 91,66 % vacía y 91,67 % cargada; el Corsa registra 20,82 %. Es una lectura del solucionador físico, no una inclinación oficial ni una observación de caída o bloqueo. El programa guarda ahora también la estación de ese pico para futuras investigaciones; no fue registrada por la primera ejecución completa. Se deja como observación para verificar manualmente si aparece una lectura incoherente en el HUD.

La validación rápida de los tres vehículos más los carriles controlados se incluye en CI y en la validación local habitual; no se obliga al CI a repetir tres recorridos largos además del recorrido completo de Dyna ya existente. Los resultados detallados quedaron en build/driving-comparison.json y las imágenes en build/drive-comparison-captures; ambos se ignoran en Git.
