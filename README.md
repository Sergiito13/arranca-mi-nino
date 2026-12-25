# ¡Arranca, mi niño!

![Portada de ¡Arranca, mi niño!](docs/portada.jpg)

Arcade low poly diorama de reparto en La Palma. La carretera, la carga y
el trabajo diario son los protagonistas. Vehículos genéricos, sin marcas reales.

- **Motor:** Godot **4.7.2-stable**, edición estándar (GDScript).
- **Presupuesto:** cero. Assets CC0 o generados por el proyecto.
- **Fase 0:** prototipo de conducción en la subida al Time (LP-1). La pista ficticia se conserva para pruebas.

## Ejecutar

1. Descarga [Godot 4.7.2-stable](https://godotengine.org/download/archive/4.7.2-stable/).
   Usa la versión estándar, no .NET.
2. En el gestor de proyectos, selecciona **Importar**, apunta a `project.godot`
   y abre el proyecto.
3. Pulsa **F5** (ejecutar proyecto, no la escena actual). En Windows también puedes usar `./tools/play.ps1`.
   Título → Menú → Nueva partida o Continuar (si existe guardado válido) → Carga real → Conducción con HUD.
4. Usa W/S/A/D o flechas; S/flecha abajo frena y, al parar, da marcha atrás.
   R vuelve a la salida con las seis piñas y Esc vuelve al menú.
   Mantén Q/E/C para mirar a izquierda, derecha o atrás. Para girar la cámara,
   arrastra con el botón derecho del ratón o usa el stick derecho.
   Al soltar, la cámara vuelve suavemente. H toca la bocina (LB en mando).

La carga pesa 34 kg por piña en este ajuste de juego (204 kg a plena carga). Una curva fuerte
sostenida o un golpe frontal pueden soltar una piña. Al perder peso, la
camioneta acelera más y frena en menos metros. Los impactos fuertes deterioran
el vehículo y reducen la potencia del motor; los roces leves no lo dañan.
El HUD muestra el peso, la carga restante y el estado reales. R restablece
la camioneta y la carga; este estado de prueba no se guarda.
Los indicadores del HUD que llevan la marca «Ejemplo»
siguen mostrando datos de muestra. Ajusta masa, agarre, suspensión y
umbrales de pérdida en `game/vehicles/white_truck.tres`.

En el PC de Sergio se instaló la edición portátil exacta en
%USERPROFILE%/dev-tools/Godot-4.7.2-stable. Ejecuta las comprobaciones locales
con `./tools/validate.ps1` desde la raíz. Añade `-FullRoute` para recorrer la LP-1
completa. Las pruebas de cámara y manejo se ejecutan a 30, 60 y 120 FPS
simulados con el reloj de física a 60 Hz.

El mapa se regenera desde el manifiesto geográfico suministrado: [mapa y regenerador](game/world/subida_al_time/README.md). La camioneta sigue siendo una maqueta low poly generada por código.
No hay tráfico, economía, misiones, diálogos ni consumo de combustible todavía.
El objetivo de esta primera entrega es probar y ajustar la sensación al conducir.

## Desarrollo

Trabaja en ramas `feature/*` desde `develop`. Abre PR a `develop` cuando las
pruebas estén en verde; `main` se reserva para versiones estables. Commits de
alcance pequeño y Conventional Commits. Se versionan los recursos de malla reproducibles del mapa; no se incluyen ejecutables,
cachés, credenciales ni assets de procedencia incierta.

```sh
godot --version
godot --headless --editor --import --path .
godot --headless --path . --script res://tests/test_runner.gd
```

- [Documento de diseño](docs/documento-de-diseno.md)
- [Arquitectura](docs/arquitectura.md)
- [Hoja de ruta](docs/hoja-de-ruta.md)
- [Licencias y procedencia](assets/LICENCIAS.md)
