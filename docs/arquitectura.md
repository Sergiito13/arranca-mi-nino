# Arquitectura de ¡Arranca, mi niño!

## Motor fijado

**Godot 4.7.2-stable, estándar/GDScript**, versión exacta
`4.7.2.stable.official.ed1daf0bf`. Elegimos su revisión de mantenimiento
frente a estrenar una versión mayor aún reciente. No se cambia sin acuerdo y
pruebas de importación. [Descarga oficial](https://godotengine.org/download/archive/4.7.2-stable/).

Windows x64 ZIP SHA256:
`731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953`.
Linux x64 ZIP SHA256 (CI):
`cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4`.
Se verifica `godot --version`; la CI descarga exactamente ese binario.
Renderizador Compatibility por rendimiento y futura portabilidad web/Android.

## Carpetas y dependencias

| Carpeta | Responsabilidad |
|---|---|
| `game/main.tscn` | Entrada de aplicación, menú |
| `game/autoload/` | Estado de sesión, guardado, audio y navegación entre escenas |
| `game/core/` | Datos y reglas independientes de la escena; contratos compartidos |
| `game/vehicles/` | Configuración Resource, controlador de vehículo y escenas |
| `game/characters/` | Personajes, reservada para una fase posterior |
| `game/world/` | Contrato del mapa y pista inventada; Muse aporta las zonas reales |
| `game/missions/` | Recursos de encargos, reservada hasta la fase de misiones |
| `game/ui/` | Menús, HUD y diálogos; recibe señales del modelo |
| `game/audio/` | Audio original o CC0 con procedencia |
| `assets/` | Modelos, texturas, fuentes y registro de licencias |
| `tools/` | Utilidades locales, nunca dependencias de ejecución del juego |
| `tests/` | Pruebas headless de lógica pura y contratos; sin guardados reales |
| `.github/workflows/` | Importación, pruebas y arranque headless |

Convenciones: GDScript tipado, nombres de código en inglés y textos visibles
centralizados en español; tabulación, recursos .tres para configuración,
señales de sistema a UI, InputMap desacoplado de dispositivos. Código de juego
no depende de las escenas de La Palma. No implementar economía, diálogos ni
mundo abierto en fase 0.

## Contrato del mapa para Muse

Contrato exacto v1: [MAP_CONTRACT.md](../game/world/MAP_CONTRACT.md). Verificamos manifiesto, estructura, colisiones y raíz sin escalado antes de integrar la escena.
La integración espera una escena Node3D independiente, con origen real declarado (WGS84/EPSG:4326, latitud, longitud, cota y datum vertical),
factor de compresión uniforme explícito (0 < factor <= 1; metros reales × factor = metros jugables), ejes X este / Y arriba / Z negativo norte y marcadores estables. Una unidad de Godot equivale a un metro jugable. La pista ficticia declara que carece de origen geográfico. No se incluyen datos geográficos aquí.
Las capas físicas quedan reservadas desde el inicio:

| Capa | Bit | Uso |
|---|---:|---|
| 1 Terrain | 1 | Suelo, terreno |
| 2 Road | 2 | Superficies de carretera |
| 3 Buildings | 4 | Edificios y muros fijos |
| 4 Props | 8 | Obstáculos sólidos decorativos |
| 5 Vehicles | 16 | Vehículos |
| 6 Triggers | 32 | Zonas de interacción sin obstáculo sólido |

La geometría de terreno y carretera no debe crear superficies colisionables
superpuestas y coplanares. La máscara del vehículo incluirá 1–5, excluye
los disparadores. La máscara de cámara incluye sólo obstáculos estáticos.

## Arranque y guardado v1

GameState sólo marca la sesión de conducción. SceneLoader resuelve escenas y
transiciones sin que el menú gestione estado del juego. AudioManager mantiene
el volumen maestro; no hay audio descargado. SaveSystem delega en SaveStore y
SaveCodec, con formato JSON v1, contadores no negativos y límite de 4 KiB.
El prototipo no guarda automáticamente; se verifica escritura/reemplazo con
ficheros aislados en user://. Registros inválidos o versiones desconocidas
no se usan ni se sobrescriben automáticamente. Todavía no hay economía.

## Vehículo intercambiable

DrivingSession compone escenario + un PackedScene de vehículo exportado.
VehicleDrive es el puerto estable: set_controls, reset_to, vehicle_transform,
speed_kmh y señales speed_changed/contact_observed. HUD y ChaseCamera dependen
del puerto, no de CharacterBody3D. Una implementación futura RigidBody3D
sustituirá la escena y adaptador, conservando el contrato; las misiones no
dependen de la física concreta. Los parámetros tunables se guardan en
game/vehicles/white_truck.tres. La fase 0 usa CharacterBody3D, gravedad y
colisión real, giro progresivo, aceleración, frenada/marcha atrás y pérdida
de velocidad por contacto. No calcula daños, combustible ni economía.

Camioneta blanca genérica de primitivas generadas por código, con caja de
madera y piñas estilizadas. Los futuros vehículos utilizarán su misma
interfaz con configuraciones .tres propias. No se declaran jugables aún.

## Preferencias de vídeo (UI-1.3)

VideoConfig valida y guarda JSON v1 atómico en `user://video_settings_v1.json`,
independiente de partidas. VideoPreferences aplica ventana/pantalla completa,
resolución de ventana (nativa del monitor en pantalla completa), VSync, límite
FPS, MSAA 3D (baja: desactivado; media: 2×; alta: 4×) y brillo dentro del juego.
La UI mantiene un borrador: Aplicar guarda y activa; Restablecer solo modifica
el borrador y Esc descarta cambios pendientes. Juego, Audio, Controles y
Accesibilidad son secciones reservadas, sin controles ficticios. El ensayo
`tests/video_display_smoke.gd` necesita una pantalla real y no escribe ajustes.

## Pantallas de carga (UI-1.4)

LoadingCatalog selecciona cuatro LoadingCard (.tres) de forma rotativa; las
ilustraciones son decorativas y el destino real permanece indicado por separado.
SceneLoader no precarga el mapa al iniciar la app. La pantalla mide dos etapas:
sesión pequeña (hilo principal) y mapa (ResourceLoader en segundo plano); la
barra no mide bytes ni ETA. Solo llega a 100% al tener ambos recursos listos.
Se evitó una retención de RefCounted reproducida en Godot 4.7.2 al cargar los
scripts de la sesión en un worker; la carga del mapa aislada no la reproduce.
Las capturas de las cuatro variantes usan valores de ejemplo únicamente en el
modo explícito de vista previa, no en la ejecución del juego.

## HUD de conducción (UI-1.5)

DrivingHUD es una escena independiente. Lee velocidad y pose de VehicleDrive,
la brújula usa X este / -Z norte y dibuja un esquema recortado de los Path3D
entregados por MapRoot (no constituye navegación GPS). El origen del mapa y la
física son los mismos. HudExample (.tres) contiene exclusivamente datos de
presentación de misión, temporizador, pago, daños y carga; se marcan como
EJEMPLO, no se escriben en partidas ni se contabilizan. RPM, marcha y temperatura
no existen todavía en el adaptador y se muestran como no disponibles en vivo.
La escena de revisión hud_preview.tscn usa una ilustración distinta del mapa
real y permite evaluar ruedas, inclinación, aviso de pérdida y límite ficticios
sin implementar mecánicas. En el HUD real no se disparan avisos de pérdida falsos.

## Audio de camioneta

`game/audio/vehicle_audio.gd` se crea exclusivamente al cargar una sesión de
conducción y se destruye con la camioneta. Consume el estado observado:
velocidad con signo, acelerador, freno, aceleración lateral y señal
`contact_observed`, sin intervenir sobre físicas ni HUD. Motor espacial,
capas de carga, arranque una vez por sesión, bocina (H/LB), derrape en curva
fuerte y tres niveles de contacto con cinco variaciones.

`dyna_engine_model.gd` estima el régimen para sonido con las relaciones
Toyota Dyna 150 de la [ficha técnica Toyota, p. 7](https://toyotamendrisio.ch/schede/Dyna_Lisitno.pdf#page=7):
4,313 / 2,330 / 1,436 / 1,000 / 0,838, marcha atrás 4,220 y diferencial 3,727;
neumático de referencia 195/70 R15C. En una caja real las marchas las selecciona
el conductor; aquí la estimación usa cambios automáticos con histéresis y
acoplamiento simulado, exclusivamente para mezclar el sonido. No modifica
las relaciones de aceleración ni el límite de velocidad jugable.

Las pistas son grabaciones CC0 del lote autorizado, no grabaciones de una
Dyna concreta. Registro en `assets/LICENCIAS.md`. El arranque usa solo un
fragmento del archivo de encendido/apagado y la bocina se reproduce por
demandas discretas. Las pruebas sin pantalla verifican la lógica y la carga
de recursos y dejan la reproducción audible para la sesión normal.

## Camioneta chibi (hoja de modelo)

Una única silueta procedural en metros de juego, exagerada respecto a la hoja
original para dejar las ruedas claramente fuera de la carrocería:

- Carrocería de 2,688 m de largo y 1,7765 m de ancho, sin espejos ni herrajes.
- Cabina alta (2,42 m hasta el techo) y caja de madera baja (borde a 1,55 m),
  con tablones biselados y herrajes. Seis lotes de plátanos independientes,
  escalonados, atados y por encima del techo.
- Parabrisas de aproximadamente 1,40 × 0,99 m en proyección frontal. Batalla
  de 1,38 m, solo 0,36 m de separación entre neumáticos.
- Cuatro ruedas de 1,02 m de diámetro y 0,64 m de ancho. Cada flanco sobresale
  0,292 m por lado; vía entre centros de 1,72 m. Dirección visible y real
  en los hombros delanteros; sombra de contacto por rueda. Bastidor visible
  a 0,35 m.
- El casco principal de apoyo físico conserva la envolvente probada de 3,20
  × 1,90 m y 2,20 m de altura, con 0,256 m de tolerancia longitudinal por
  extremo respecto al nuevo cuerpo visual. Los cuatro hombros laterales
  coinciden con las ruedas nuevas, con la parte inferior recortada a 0,209 m
  del plano de rodadura para que no se conviertan en apoyos de asfalto
  adicionales. El casco principal sigue resolviendo el contacto con el suelo;
  no se alteran fuerzas, masa, frenado, HUD ni audio.

Las 91 comprobaciones de tests/truck_dimensions_smoke.gd miden mallas,
anclajes, hombros orientables y el casco real con tolerancia de 5 mm. La
prueba de gálibo de ambos carriles comprueba la envolvente principal y los
cuatro hombros. Las vistas de revisión usan el recurso real del juego
mediante tools/capture_truck.gd y tools/capture_truck_studio.gd.
