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
   R vuelve al punto de inicio; Esc vuelve al menú. Mantén Q/E/C para mirar izquierda/derecha/atrás; mantén el botón derecho y mueve el ratón (o el stick derecho) para orbitar. Al soltar, la cámara vuelve suavemente. Ajusta velocidad, giro y agarre en `game/vehicles/white_truck.tres` desde el inspector.

En el PC de Sergio se instaló la edición portátil exacta en
%USERPROFILE%/dev-tools/Godot-4.7.2-stable. Ejecuta las comprobaciones locales
con PowerShell desde la raíz: `./tools/validate.ps1`.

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
