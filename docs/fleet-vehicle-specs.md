# Vehicle fleet / flota de vehículos

Los cuatro recursos `.tres` usan `VehicleConfig`, `VehiclePhysicalProfile`,
`VehicleRoadProfile` y el mismo `VehicleDrive`. Las escenas independientes
se resuelven por `FleetCatalog.scene_for(id)`; `DrivingSession.vehicle_scene`
permite escogerlas en una sesión de prueba del editor. La sesión de arranque
normal sigue usando `white_truck.tscn`. No se añade selector, contenido de
misión, guardado de vehículo, combustible ni grabaciones nuevas.

## Medidas y procedencia

| Modelo | Datos de referencia de la ficha entregada | Configuración efectiva del juego |
| --- | --- | --- |
| Dyna 150 | 1KD-FTV 3.0, 109 CV, 286 Nm (variante indicada en la nueva hoja), batalla 2,545 m, MMA 3500 kg | Se conserva íntegra la calibración ya aprobada en PR #6/#7, incluida curva de 300 Nm y cinco marchas, 1270 kg + 6 × 34 kg, 61 km/h; aspecto chibi renovado. |
| Intouro TILP | 12,18 × 2,55 × 3,37 m, batalla 6,08 m, 220 kW, 1200 Nm, 51 plazas | 4,5 × 2,4 × 3,4 m de carrocería, batalla 2,0 m; 12367 kg + 51 × 75 kg, 80 km/h, RWD, seis marchas automáticas arcade. |
| Lancia 037 | 3,915 × 1,85 × 1,245 m, batalla 2,445 m, 280 CV y 294 Nm según hoja | 3,2 × 1,7 × 1,55 m, batalla 1,98 m; 960 kg + 2 × 75 kg, 180 km/h, RWD con diferencial autoblocante, cinco marchas secuenciales (X/Z). |
| Corsa CICAR | 4,06 × 1,765 × 1,433 m, batalla 2,538 m; 74 kW y 205 Nm, 5 plazas | 3,1 × 1,73 × 1,55 m, batalla 1,86 m; 1090 kg + 5 × 75 kg, 150 km/h, FWD, seis marchas arcade, ABS y asistencia de estabilidad. |

Las envolventes visuales chibi son de juego, no medidas de homologación;
las masas y los límites de velocidad no se escalan geométricamente.
La batalla, radio de giro y centros de gravedad usan coordenadas de la escena.
Cada perfil contiene las curvas y relaciones calibradas cuando no existe dato
exacto para la unidad fotografiada. No se afirma que reproduzcan las cajas OEM
marcha a marcha. La Dyna antigua conserva el manejo aprobado, en lugar de
mezclar variantes distintas (la medición anterior no es una especificación OEM).

Fuentes para contrastar variantes: [Mercedes-Benz Intouro](https://www.mercedes-benz-bus.com/es/es/models/intouro/facts-intouro.html),
[manual Opel Corsa](https://public-servicebox.opel.com/OVddb/OV/en_VX/Corsa_F/2023_2028/2025_05/manual_user/VCORSFO2505en-1_online.pdf),
[Stellantis Heritage, Lancia 037](https://www.media.stellantis.com/em-en/heritage-hub-italy/press/stellantis-heritage-features-at-the-paris-retromobile-show-with-alfa-romeo-fiat-abarth-and-lancia).
Los datos de la unidad histórica y matrícula/librea proceden de las hojas
entregadas; no se ha verificado el grado exacto de preparación del coche de 1987.

## Trazabilidad de las 111 entradas de cada hoja

Las 111 numeraciones de las fichas mezclan controles, calibraciones,
especificaciones del vehículo real, decoración y sistemas todavía fuera de
alcance. No son 111 variables físicas independientes. El motor calcula
potencia a partir de par/RPM, geometría a partir de la escena y medidas de carga
por unidades; los datos equivalentes no se duplican.

| Grupo de las hojas | Representación en juego |
| --- | --- |
| 1–17 y 19–26 arcade | `VehicleConfig`: velocidades, aceleración, retención, frenada, giro/respuesta, masa, capacidad, reversa, gravedad, daño, suspensión; `VehiclePhysicalProfile`: RPM y marcha. |
| 18 y carga | La Dyna conserva seis piñas y pérdida física. Personas/maletas nunca se eyectan; unidades suman masa y momento, y el desplazamiento afecta la dinámica. La guagua calcula confort y limita carga estática a MMA/ejes 18000/7100/11500 kg según la ficha. |
| Motor/transmisión (aprox. 27–37) | Curvas de par, RPM, freno motor, relaciones, diferencial, reparto tracción, radio de rodadura, eficiencia y cambio. Para neumáticos delanteros/traseros distintos se usa radio efectivo del eje motor. |
| Ruedas (38–45) | Coeficientes longitudinal/lateral seco, mojado, tierra, presión y desgaste; perfil específico, no cambio del mapa. |
| Carrocería (46–53) | Centro de gravedad, inercia, altura libre, áreas frontal/lateral y arrastre; viento calculado con coeficiente; dimensiones se materializan en colliders. |
| Suspensión/frenos (54–59) | Constantes, recorrido por eje, retorno/balanceo, ABS, reparto de frenada. Lancia sin ABS; Corsa ayuda de estabilidad. |
| Carga/dirección/dimensiones (60–69; Lancia 61–70) | Centro y desplazamiento de carga, plazas y masa por ocupante, batalla, radio mínimo y ángulo; malla independiente por vehículo; anchura adicional de ruedas real en el modelo. |
| 70–95 de carretera (Lancia 71–96) | `VehicleRoadProfile`: bordillo, velocidad segura, recorrido/rebote, ataque/salida/cresta, vadeo, grava/picón/hielo, límite lateral/vuelco, calor, desgaste, daño zonal, pinchazos, remolque, viento, aquaplaning, pendientes y desplazamiento de carga. Para nuevos vehículos se distingue el ángulo de transición brusca de la pendiente continua. Las funciones existentes son compartidas. Calibraciones de ruido son solo datos/telemetría porque no se añaden sonidos. |
| 96–103 (Lancia 97–103) | Guagua: freno interlock de puertas en parada, descenso visual de suspensión, confort medido; modelo con dos puertas, línea 500 y librea. Corsa: cinco puertas representadas, potencia de accesorios y asistencia de arranque; rotulación. Lancia: dorsal, focos, alerón y librea; notas/crono todavía no. Dyna: luces, sombra y piñas. |
| 104–111 | Ficha documental: MMA y ejes de la guagua sí verifican carga, plazas y neumáticos se reflejan en la escena; vía, dimensiones reales, volumen maletero, depósito, consumo, cilindrada, plataforma y año son datos reales de referencia, no sistemas nuevos de combustible ni homologación. |

No se simulan horarios, paradas, cobro de alquiler, audioguía, notas del
copiloto, cronometraje de rally, misiones ni consumo de combustible. No hay
nuevas pistas de motor para guagua, Corsa o rally; la Dyna conserva su audio.
La apertura de puerta se modela como estado/interlock y kneeling, no animación
articulada de las hojas. El HUD compartido recibe peso y RPM/marcha reales;
no se rediseñan paneles ni se introducen nuevos indicadores.

## Validación reproducible

`godot --headless --path . --fixed-fps 60 --script res://tests/fleet_vehicles_smoke.gd`
comprueba escenas, colisión, ruedas, carga real, ejes, distintos motores,
tracción, marcha manual, curva cargada y conexión a sesión/cámara/HUD.
Los ensayos empiezan en una pista plana aislada, no modifican el mapa.

| Vehículo | km/h a los 2 s vacío / cargado | Distancia de frenado desde 40 km/h vacío / cargado |
| --- | ---: | ---: |
| Dyna | 39,21 / 34,34 | 5,73 / 6,62 m |
| TILP | 15,37 / 11,83 | 12,31 / 16,10 m |
| Lancia | 60,49 / 53,22 | 5,31 / 6,16 m |
| Corsa | 35,80 / 26,91 | 6,77 / 9,11 m |

Son mediciones del modelo arcade a 60 Hz en Godot 4.7.2, no de un vehículo real.
La herramienta `tools/capture_fleet.gd` renderiza las cuatro vistas ortográficas
con la GPU en `--output=...` (carpeta previamente creada). Las hojas y montajes
privados se guardan fuera del control de versiones. El colisionador de la Dyna
se conserva; la nueva geometría y los espejos puramente estéticos se comprueban
por separado. Las escenas adicionales usan sus propias cinco formas convexas.
