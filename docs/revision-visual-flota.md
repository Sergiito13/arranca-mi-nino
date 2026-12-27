# Revisión visual de flota — bloque 2

27-12-2026. Godot 4.7.2, render local utilizando la NVIDIA GeForce RTX 3070 Ti Laptop GPU. Esta revisión no añade ni sustituye modelos. **Dyna permanece como vehículo principal; Corsa es el Thrixel integrado y pulido de los commits anteriores.** Las cuatro fichas son comparativas, no aprobaciones implícitas de los modelos.

## Método y entrega

- Se instancia cada escena desde FleetCatalog, sobre la pista de prueba incluida en el juego, con los nodos WorldEnvironment y Sun copiados de driving_session.tscn, sin cambiar sus recursos, colores o energía. Todos los vehículos se asientan físicamente sobre la pista. Solo se congela la prueba para fotografiar; no se alteran suspensión ni modelos.
- Cámara ortográfica encuadrada según los límites de las mallas reales. Cinco vistas por vehículo: tres cuartos delantera y trasera, frente, lateral, trasera. Frente, lateral y trasera conservan el rumbo exacto y una leve inclinación vertical de revisión (~5,7°) que permite ver la huella de los neumáticos.
- Capturas individuales PNG sin retoque. Las cuatro composiciones de 3000 × 1700 px presentan la hoja original facilitada por Sergio, sin recortar, junto a las cinco fotos reales de Godot. Las imágenes se escalan para encajar, sin alterar los modelos ni la iluminación.
- Evidencia: **20/20 capturas** generadas sin error, revisadas visualmente. El manifiesto de captura guarda motor, adaptador gráfico, encuadre, dimensiones y contacto con el suelo. No se incluyen imágenes pesadas en Git. Las hojas de referencia no son nuevos assets de distribución.

Reproducir desde la raíz en Windows:

> godot --path . --windowed --disable-vsync --fixed-fps 60 --script res://tools/capture_fleet_review.gd -- --output=build/fleet-review-block2

La carpeta de referencias debe contener los cuatro JPEG originales facilitados por Sergio, bajo los mismos nombres que en la carpeta local ya utilizada:

- dyna/image(1).jpeg
- bus/image.jpeg
- lancia/image(3).jpeg
- corsa/image(2).jpeg

> powershell -File tools/compose_fleet_review.ps1 -Captures build/fleet-review-block2 -References build/fleet-reference

Archivos resultantes: dyna-comparison.png, bus_tilp-comparison.png, lancia_037-comparison.png, corsa_cicar-comparison.png.

## Comparación visual (sin remodelar)

| Vehículo | Rasgos reconocibles | Diferencias o decisiones pendientes |
|---|---|---|
| Dyna con 6 piñas | Cabina alta, parabrisas amplio, limpiaparabrisas y espejos, tablones/herrajes de madera, carga, ruedas grandes y chasis. | Frente y pasos de rueda son más angulares que la hoja; suciedad inferior y forma tridimensional de las piñas están simplificadas; cantidad y disposición visual de plátanos menos densas. Mantener el principal sin cambios. |
| Guagua TILP | Librea verde/blanca, destino 500 Aeropuerto por Los Cancajos, puertas, símbolo de accesibilidad, techo, rotulación y ruedas anchas. | El frente y la parte alta son más planos, luminarias circulares y paragolpes simplificados, reflejos/interior de ventanales menos detallados que la referencia. |
| Lancia 037 | Blanco/rojo, dorsal 3, librea, cuatro faros, ruedas rojas anchas y gran alerón trasero. | Carrocería lateral y frontal más prismáticas; el ala trasera domina más y oculta parte de la luna posterior en la vista trasera; las ópticas son discos simples comparadas con las lentes de referencia. |
| Corsa CICAR Thrixel | Silueta chibi corta/alta, techo negro, amarillo, cristales, llantas originales, emblema alterado, placa CICAR, logo turístico y texto CORSA. | Más alto y redondeado en cabina que la hoja; superficies onduladas de puertas/aletines y ópticas simplificadas. Texto CORSA situado hacia la derecha del portón, no centrado con letras espaciadas como en la referencia. |

## Corsa: evaluación del pulido ya realizado

Se conserva el GLB original y su derivado de pulido existente (ver docs/corsa-thrixel.md). No se repite el modelado ni se altera la forma general del coche durante este bloque.

| Petición | Resultado observado |
|---|---|
| Amarillo menos neón y más cálido | Material de carrocería #E4B333, rugosidad 0,45, techo negro más sobrio; el sol rasante del juego todavía produce una saturación amarilla muy alta en el lateral iluminado. La parte de sombra se aproxima más a la hoja. No se modifica la luz global. |
| Parachoques con relieve y pliegues | El delantero sobresale y muestra parrilla baja negra y huecos negros verticales; en el trasero hay pliegue y difusor oscuro. Persisten ondulaciones en transiciones de la malla de origen. Pulir completamente su curvatura exigiría remodelar. |
| Rotulación y matrículas | Islas Canarias y la flor se leen en lateral; placa CICAR delantera y trasera y emblema metálico se reconocen de cerca. En la vista trasera se distingue CORSA; su posición difiere de la hoja. El tamaño en píxeles limita la legibilidad a distancia de juego; no se amplían diseños ni se sustituyen las texturas originales. |
| Retrovisores menos redondos | Carcasa deformada dentro de la malla original, más aplanada, soporte y cristal visibles de cerca; aún más redondeados que la hoja. |
| Gomas sobresalientes | Ancho exterior de ruedas 2 × (0,719824 + 0,167703) = 1,775054 m, ancho declarado carrocería 1,657306 m: diferencia nominal 0,117748 m, unos 5,9 cm por lado. Las vistas frontal/trasera lo hacen visible sin levantar suspensión. |
| Faros/pilotos y materiales | Reflectores, bandas diurnas y pilotos diferenciados, brillo metálico en ruedas y distintivos; las lentes, reflectores internos detallados y habitáculo transparente de la hoja no existen como piezas independientes en el GLB. No se añaden geometrías ficticias. |

## Decisión pendiente de Sergio

Aprobación individual de las cuatro láminas y prioridades de corrección, si las hay. En especial, decidir si las diferencias de volumen/ópticas/puertas necesitan remodelado posterior; no se ha encargado aquí. No se ha aprobado ni iniciado ninguna misión. Los ensayos de conducción medibles se documentan aparte en docs/ensayo-conduccion.md.

La procedencia/licencia de la fuente Thrixel y las marcas de terceros requieren revisión antes de distribución pública de un producto final, como ya consta en assets/LICENCIAS.md. Las hojas son material visual de referencia, no se incorporan al juego distribuido.
