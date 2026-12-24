# Subida al Time: regeneración del diorama

El manifiesto geográfico `manifiesto-mapa.json` es la fuente; no se
modifica ni se descarga cartografía durante la generación. El origen,
escala 0,5 y las atribuciones se conservan en `manifest.tres`. Godot
4.7.2.stable.official.ed1daf0bf ejecuta los siguientes pasos:

```powershell
$godot = "$env:USERPROFILE\dev-tools\Godot-4.7.2-stable\Godot_v4.7.2-stable_win64_console.exe"
& $godot --headless --path . --script res://tools/generate_time_map.gd
& ./tools/validate.ps1
```

El regenerador escribe `subida_al_time.tscn` y los ArrayMesh y colisiones
ConcavePolygonShape3D comprimidos de `generated/`. Se versionan los
recursos para que el proyecto pueda abrirse sin regenerarlos. Los OBJ de
la entrega anterior quedan en el historial Git. No editar a mano las
mallas generadas.

- 555 puntos fuente, redondeo horizontal local de hasta 1,1 m, 2.525
  muestras del recorrido de 5.045 m jugables; suavizado vertical y
  pendiente máxima objetivo del 18 % para corregir saltos de elevación
  de las muestras originales. Carretera de 8,2 m más arcenes de 1,65 m
  a cada lado: anchura artística superior a la escala geográfica.
- DEM original de 41 × 41 muestras, interpolado a una rejilla de 3 m
  (417 × 593; 492.544 triángulos). Esto añade densidad visual, no precisión
  topográfica. Fuera de la cobertura norte se mezcla terreno artístico,
  no datos geográficos medidos. Colores por altura, pendiente y ruido
  determinista, con una franja de suelo seco junto a la vía. Las alturas y
  la superficie física de los dos carriles se conservan.
- 771 de 795 huellas de edificio originales: se omiten 24 que interfieren
  con la calzada ampliada. Las demás conservan la huella y posición XY;
  altura, puertas, contraventanas y cubiertas se infieren artísticamente.
  Las plataneras, pinos y muros también son decoración procedimental, no inventarios
  georreferenciados. No se incorporan assets descargados.
- Capa 1 terreno, 2 calzada y arcenes, 3 edificios, 4 parapetos,
  muros, afloramientos y troncos. Hojas y marcas son decorativas. Las
  colisiones se derivan de las mismas mallas y admiten contacto en ambas
  caras. El punto de salida pertenece al carril derecho del punto
  geográfico 234, dirigido hacia la subida.
- `tests/time_route_coverage.gd`: consulta física de centro y carriles
  en todas las muestras y puntos medios (15.147 rayos), además de
  2.524 consultas volumétricas del chasis real contra obstáculos.
  No equivale a una conducción humana integral; se complementa con la
  prueba dinámica desde el inicio de `tests/test_runner.gd`.
- `tools/capture_time_diorama.gd`: prueba visual en GPU mediante las
  acciones de entrada reales, desde la salida hasta una horquilla,
  seguida de cámara independiente del valle y plano cenital. Las
  capturas van a `.godot/ui-review/` (no se versionan).

La entrega no implementa misiones. El HUD conserva su distribución; la inclinación refleja la normal de suelo y los avisos muestran los controles de cámara. El recorte
del mapa sigue siendo un tramo de prueba; no representa la isla completa.

## Pulido de conducción y arte

- El casco convexo biselado evita engancharse en las aristas de las facetas.
  Los contactos de suelo no se clasifican como impactos de pared; los
  obstáculos reales conservan sus colisiones y señales. Interpolación física
  y visual de suspensión, sin desplazar el cuerpo físico artificialmente.
- Colores, asfalto, roca, agua y cielo son materiales procedurales sin
  texturas descargadas. La vegetación se divide en celdas de 150 m
  para descartar las que quedan fuera del encuadre. Los muros se ajustan a
  la altura local; las terrazas decorativas permanecen fuera del corredor.
- Los 69 paneles de curva se apoyan en el terreno o sobre el parapeto.
  Las marcas y la fábrica de piedra usan la distancia a lo largo de la LP-1.
  Los arbustos y aves del paraíso se almacenan en 57 celdas que crean sus
  MultiMesh al cargar. El modo sin pantalla de Godot descarta los datos
  de instancia si se escriben directamente en el búfer durante el horneado.
  La prueba de cobertura verifica el apoyo de las 5.117 plantas.
- Conducción fija de extremo a extremo: `./tools/validate.ps1 -FullRoute`.
  La CI añade esta prueba; el modo local normal comprueba cobertura y cámara.
- La cámara usa SpringArm3D con esfera de colisión, órbita temporal y recenter
  suave. Q/E/C: vistas izquierda/derecha/atrás manteniendo la tecla. Botón
  derecho del ratón + arrastre o stick derecho: órbita y vuelta al soltar.
- `tools/capture_truck.gd` fotografía el modelo real en una horquilla de
  inspección, y `tools/capture_drive_camera.gd` captura las vistas durante
  la conducción con medición de fotogramas. No son escenas de previsualización.
- Para las fotos de inspección de la costa y el valle, ejecutar
  `tools/capture_time_diorama.gd` con `-- --landmarks --output=<carpeta>`.
  Ese modo aparca el vehículo en muestras concretas. La prueba de conducción
  normal sigue saliendo de PlayerStart.
