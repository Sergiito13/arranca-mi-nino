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