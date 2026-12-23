# ¡Arranca, mi niño!

![Portada de ¡Arranca, mi niño!](docs/portada.jpg)

Arcade low poly diorama de reparto en La Palma. La carretera, la carga y
el trabajo diario son los protagonistas. Vehículos genéricos, sin marcas reales.

- **Motor:** Godot **4.7.2-stable**, edición estándar (GDScript).
- **Presupuesto:** cero. Assets CC0 o generados por el proyecto.
- **Fase 0:** prototipo de conducción en una pista ficticia.
- **Primer tramo real futuro:** subida al Time (LP-1). Muse prepara el mapa;
  este repositorio define su contrato sin descargar ni generar datos geográficos.

## Ejecutar

1. Descarga [Godot 4.7.2-stable](https://godotengine.org/download/archive/4.7.2-stable/).
   Usa la versión estándar, no .NET.
2. En el gestor de proyectos, selecciona **Importar**, apunta a `project.godot`
   y abre el proyecto.
3. Pulsa **F5**, elige **Jugar** y conduce en la pista de prácticas.
4. Usa W/S/A/D o flechas; S/flecha abajo frena y, al parar, da marcha atrás.
   R vuelve al punto de inicio; Esc vuelve al menú. Prueba eslalon entre conos
   y una frenada. Ajusta velocidad, giro y agarre en game/vehicles/white_truck.tres
   desde el inspector y vuelve a ejecutar; no hace falta editar el código.

En el PC de Sergio se instaló la edición portátil exacta en
%USERPROFILE%/dev-tools/Godot-4.7.2-stable. Ejecuta las comprobaciones locales
con PowerShell desde la raíz: `./tools/validate.ps1`.

La pista y la camioneta son primitivas generadas por código, no el mapa real.
No hay tráfico, economía, misiones, diálogos ni consumo de combustible todavía.
El objetivo de esta primera entrega es probar y ajustar la sensación al conducir.

## Desarrollo

Trabaja en ramas `feature/*` desde `develop`. Abre PR a `develop` cuando las
pruebas estén en verde; `main` se reserva para versiones estables. Commits de
alcance pequeño y Conventional Commits. No se incluyen binarios generados,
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
