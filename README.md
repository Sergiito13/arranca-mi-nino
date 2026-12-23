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
3. Pulsa **F5** para ejecutar la escena principal.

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
