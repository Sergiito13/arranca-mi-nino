# TILP a escala real

Se reconstruye con Blender 5.2 en modo de fondo. Ejecutar desde el repositorio y elegir la fase N.

```powershell
& 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe' -b -t 5 --factory-startup --python-exit-code 1 --python tools/tilp/build.py -- --out "$HOME\Downloads\TILP-Realista-1a1" --phase 2 --views hero,right,left,front,rear,top --width 800 --samples 3
```

Cada ejecución deposita F<N>.json en checks con dimensiones, pivotes en metros, normales, degeneración y duplicación por malla. Los originales editables están en art y las vistas en renders. El eje +Y de Blender se convierte en −Z de Godot. Las referencias externas permanecen intactas.

## F2 · Estructura

Del bloque de 9a7b48f a 95 piezas de chapa, arcos, pasos de rueda, jambas, techo, climatizador y piso recortado, con 2.876 triángulos y auditoría de mallas sin incidencias. X ±1,275, Y −3,34…8,84, Z 0,28…3,37 m. Ejes Y 0 y 6,08. Huecos de 1,29 y 0,94 m únicamente a estribor. Las vistas 04 y 06 difieren entre sí en los cortes de ventanas. Prevalecen las puertas derechas de 06 y la silueta de 01, con la ventanilla baja del conductor en el lado opuesto. La posición del AC sigue 07. Los espesores y el reparto de montantes son estimaciones visuales. Se revisaron las dos vistas laterales, frontal, cenital y tres cuartos. Los paños quedan separados para edición. No hay un sólido interior que tape las ventanas.

## F3 · Exterior

De 2.876 a 12.807 triángulos. La chapa deja espacio para las piezas terminales. De matrícula trasera a labio delantero son 12,180 m, tras corregir una primera medida de 12,198 m. La envolvente nominal transversal sigue siendo 2,55 m, con unos milímetros de relieve en rotulación y herrajes y 3,132 m entre espejos. Los tres pivotes de las dos puertas están en X 1,242, Z 0,304, Y 7,534 / 1,435 / 2,615. Pasan la auditoría individual y la de polígonos coincidentes entre objetos a 0,01 mm. Se revisaron frente, lado derecho, trasera y dos perspectivas contra 01, 03, 05 y 06. Se conserva la placa blanca, sin inventar una matrícula. Solo figura TILP como destino. La estrella sin círculo y con barra inferior sustituye a la del concepto. El esquema del escudo lateral es una simplificación. Cristales provisionales transparentes y luces de geometría fija. En esta fase las puertas están cerradas.

## F4 · Rodadura y bajos

De 12.807 a 34.103 triángulos. La vista inferior sigue la disposición de 08 con dos largueros, transmisión, tirantes, ejes, cajas, depósito nominal de 340 litros y huecos despejados para los peldaños. La posición mecánica se interpreta de la lámina. No representa una instalación de fábrica homologada. Se compararon el lateral y los tres cuartos con 01 y 06 y se verificó la cara inferior.

Seis gomas de 1,0435 × 0,295 m. Los centros delanteros están en (±1,04, 6,08, 0,52175), los conjuntos traseros en (±0,93, 0, 0,52175). Cada gemela se desplaza ±0,159 m respecto a su pivote común. Holgura radial calculada en reposo de 87,25 mm detrás y al menos 79,54 mm delante en el barrido 0–43° a pasos de 1°. No incluye movimiento de muelle. Cero mallas con normales incoherentes, áreas degeneradas o caras repetidas. La física sigue en su versión aprobada.

## F5 · Puesto de conducción

De 34.103 a 41.135 triángulos. Volante en (−0,68, 8,272, 2,018), instrumentos de geometría fija, pedales, asiento, selector, interruptores, mampara, martillo, caja de billetes y pantalla izquierda. Los glifos de ALMEX son ilustrativos, sin cobro. Se verificaron 1.014 objetos de geometría en Blender, sin errores de topología o pivotes. Las dos esferas quedaban ocultas en la primera comparación con 09. Se adelantaron hacia el conductor y se reajustó el monitor. La cámara de revisión se sitúa a 2,50 m, 20 cm más atrás que en la caja de pruebas para abarcar la instrumentación. La pantalla izquierda espera la señal en Godot. Los espejos son superficies de material reflectante, sin vídeo en la escena de Blender.

## F6 · Salón y accesos

De 41.135 a 65.271 triángulos visibles, 52.671 de geometría única. 51 plazas con una sola malla enlazada, además de la del conductor. Se reparten 28 a la izquierda, 22 a la derecha y una central al fondo. Es una interpretación de la capacidad, no un plano real de asientos. Los puntos de masa de F1 se conservan. Se comprobaron los huecos sin asientos y los dos juegos de peldaños, los pasamanos, luminarias, salidas de aire y acceso central contra 10. Cero incidencias en geometría, caras coincidentes y pivotes. El conjunto PMR está representado plegado, con dos posiciones de asiento previstas como abatibles. No se animan elevador ni asientos. La luz del estudio deja oscuras las filas centrales. Se ajustará en F7.

### Ajuste de acceso de F6

Se desplazó el costado de la mampara y se acortó el montante frontal para despejar la pantalla. La distancia al borde superior de la escalera pasa de 0,115 a 0,545 m entre planos, sin descontar el espesor de las barras. Se añadió medición y vista cenital del rellano. Se repitió la comparativa desde el puesto, sin cambios de topología o escala. La cifra no certifica el cumplimiento de una norma de accesibilidad.

## F7 · Color, vidrio y luz

De 65.271 a 64.983 triángulos, 52.383 únicos, tras sustituir uniones abiertas visualmente en los codos del pasamanos por tubo continuo. 1.432 objetos evaluados. Las normales son planas y se conservaron los pivotes. Ninguna incidencia geométrica detectada. Se compararon tres cuartos, pasillo, puesto y consola con 01, 09 y 10. Verde de carrocería y rótulo de mayor contraste, blanco satinado, metal y goma separados. Alfa 0,068 en parabrisas y mampara, 0,26 en puertas y 0,41 en lunas laterales de pasaje. El interior se ve más que en la ilustración 01 para permitir la visión en ambas direcciones. En Blender se emplean luces de estudio fuera del vehículo. Se exportan los materiales emisivos y se ajusta la iluminación en el motor.
