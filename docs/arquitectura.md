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

La única geometría se calibra a la hoja de modelo de 2048 × 973 px, no a una
estimación de chibi. Se midió en la vista lateral la distancia entre suelo
(y=713) y techo (y=326): 387 px = 2,20 m. La escala uniforme es 2,20/387
metros por píxel. Las demás cotas se proyectan ortográficamente sin estirar
ni normalizar cada imagen por separado.

| Cota | Hoja (px) | Malla (m) | Malla equivalente (px) |
| --- | ---: | ---: | ---: |
| Techo a suelo | 387 | 2,200 | 387,0 |
| Longitud total (x467–1005) | 538 | 3,0602 | 538,3 |
| Longitud cabina (x468–717) | 249 | 1,4195 | 249,7 |
| Anchura carrocería delantera (x90–384) | 294 | 1,6701 | 293,8 |
| Longitud caja (x720–1004) | 284 | 1,6058 | 282,5 |
| Borde de caja al suelo (y454–713) | 259 | 1,472 | 258,9 |
| Diámetro rueda lateral | 139 | 0,790 | 139,0 |
| Anchura neumático frontal | 72 | 0,410 | 72,1 |
| Batalla (centros x627–879) | 252 | 1,430 | 251,6 |
| Anchura exterior ruedas (x75–400) | 325 | 1,850 | 325,4 |

Las lecturas de píxeles son aproximadas debido a bordes y sombras del
boceto; las diferencias de escala están por debajo de dos píxeles en estas
cotas. La caja se mide a 1,472 m en el modelo (frente a la estimación anterior
de 1,55 m), con tablones de 0,602 m de alto. Los ejes están a −0,62 y +0,81 m
respecto al centro de carrocería, con vía de 1,44 m y flanco exterior de
0,09 m respecto a la carrocería. El parabrisas mide 1,3765 × 0,90 m.
Seis lotes de plátanos independientes ocupan la caja, con sujeción visible;
la parte de fruta bajo el borde se mantiene dentro de la madera. El dibujo
guía el volumen y color, sin copiar una textura fotográfica.

El casco de apoyo físico conserva la envolvente probada de 3,20 × 1,90 m y
2,20 m de altura, con tolerancia longitudinal de unos 0,07 m por extremo
respecto al nuevo cuerpo visual. Los cuatro hombros laterales acompañan la
geometría nueva, con su parte inferior a 0,2095 m del plano de rodadura;
no se convierten en apoyos adicionales de asfalto. No se alteran fuerzas,
masa, frenado, HUD ni audio.

Las 107 comprobaciones de tests/truck_dimensions_smoke.gd miden mallas,
anclajes, hombros orientables y el casco real con tolerancia de 5 mm. También verifican piezas ópticas independientes, transparencia de los cristales delantero y trasero, envolvente y presupuesto de 28.000 triángulos de las seis piñas, y materiales separados para frenado y marcha atrás. La
prueba de gálibo de ambos carriles comprueba la envolvente principal y los
cuatro hombros. tools/capture_truck_studio.gd genera vistas ortográficas
del recurso real a la escala de la hoja (opción --details para primeros planos); tools/capture_truck.gd lo muestra
en el escenario. La vista de tres cuartos es ilustrativa porque la
perspectiva exacta del boceto no se conoce.

### Panel de rendimiento (F3)

La sesión de conducción incluye un panel independiente del HUD. Permanece oculto al entrar; F3 lo muestra u oculta sobre el minimapa.
Los FPS y el tiempo medio por fotograma se miden con reloj monotónico real; los tiempos de proceso/física provienen de Godot. El promedio
se calcula en una ventana de 0,5 s. La RAM es el uso físico total del equipo, usando memoria libre cuando el disponible incluye memoria virtual.
Si está instalado el controlador NVIDIA con `nvidia-smi`, se consulta en un hilo cada 3 s
la temperatura, ocupación y VRAM del dispositivo (no exclusivamente del juego).
No se ejecutan consultas de hardware cuando está oculto, en el editor de vistas previas
o en modo headless. Sensores no disponibles, incluida la temperatura CPU, muestran N/D;
no requiere permisos de administrador ni instala herramientas.

### Telemetría de motor en el HUD

La sesión enlaza la señal del observador `VehicleAudio` con `DrivingHUD`.
Ambos comparten la estimación del motor Dyna de cinco marchas basada en velocidad,
relaciones y acelerador; el HUD no simula un segundo motor ni modifica las físicas.
La escala se ajusta al límite de revoluciones del modelo, y R indica marcha atrás.
La temperatura del motor permanece N/D hasta que exista un modelo térmico.

### Rendimiento y exportación

El diseño de celdas, carga progresiva, LOD conservador, benchmark y preset de exportación se documenta en [rendimiento.md](rendimiento.md). Los datos geográficos y las colisiones originales se conservan; el diagnóstico no inicia misiones.
