# Corsa CICAR: integración Thrixel
- Fuente de develop 8b14706, 40 mallas con nombres, dos texturas.
- Factor uniforme 1,30; longitud final 2,751 m; eje delantero mirando -Z. Las ruedas se separan de
  la jerarquía artística conservando pivotes y acabados, y se vinculan a los
  cuatro hubs de la suspensión compartida. Radio 0,309565 m, batalla 1,477985 m,
  ancho de vía 1,439648 m. La ficha física previa conserva par, masa, tracción,
  cambios, agarre, frenos y mecánica; se ajusta únicamente la geometría de
  batalla, posición longitudinal del CG y radio de giro proporcional al modelo.
- La fuente incluye 40.924 triángulos de carrocería y 12.256 de ruedas.
  Se mantiene el límite previo de 25.000 en carrocerías procedurales y
  un límite explícito de 42.000 en el GLB importado, con LOD generado.
  No se deciman las piezas originales fuera del encargo.
- El derivado se reproduce con Node, sin dependencias externas. No altera
  los índices, UV, pivotes, pintura ni materiales del GLB original.
  Las matrículas son las originales, de 1024 × 288; el contraste de la
  rotulación Canarias (1536 × 1280) se mejora solo en los colores del motivo.
- Capturas: Godot con el mapa real y su iluminación; ejecutar
  `godot --path . --script res://tools/capture_corsa_thrixel.gd -- --output=<carpeta>`.
  El script utiliza la misma sesión, cámara y HUD; no cambia el arranque.
- La Dyna continúa como vehículo por defecto. Sin misiones ni cambios de mapa.
## Pulido de acabados (26/12/2026)

- Acabado amarillo cálido #E4B333, pintura con rugosidad 0,45,
  cristal ahumado con reflejo más difuso y techo negro menos especular;
  metal separado para llantas, insignias y letras CORSA. Goma y canales
  con rugosidad 0,94/0,90. Luz diurna con emisión moderada, acabados
  separados para proyectores, zonas oscuras, lente roja y guía trasera.
- Se acentúa el pliegue de ambos parachoques dentro de sus mallas originales.
  Los retrovisores conservan carcasa, brazo e inserto; se reducen las
  dimensiones de la envolvente alrededor del anclaje existente, sin crear
  ninguna pieza. No se toca la suspensión, carrocería, ruedas ni pivotes.
- Se conserva la tipografía, ubicación y motivo de ambos lados; el azul
  se refuerza tres píxeles de la textura original. Las matrículas son
  byte a byte las mismas. Se generan dos texturas con mipmaps compartidos
  por instancia para mejorar el filtrado desde la cámara real.
- `node tools/verify_corsa_thrixel.mjs`: 40 mallas originales, 412
  accessors ajenos al esculpido idénticos y 43 de posición/normal permitidos
  modificados. Los índices, ruedas, jerarquía, UV y pivotes permanecen.
- 139/139 pruebas de flota y recorrido de 10,15 m en mapa real a 35,9 km/h
  con 100 % de condición; frenada a 40 km/h: 6,77 m vacío, 9,11 m cargado.
- Límites de la fuente: ópticas existentes sin cristal exterior
  independiente ni interior visible de habitáculo, y ondulaciones en
  paneles que se notan en luz rasante. No se inventan más geometrías para
  corregirlos. Las dimensiones de la matrícula y las letras limitan su
  lectura a gran distancia sin modificar la cámara.
