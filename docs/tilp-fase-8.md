# Guagua TILP 1:1 · Integración de la fase 8

## Cómo conducirla

Desde la raíz del worktree, con Godot 4.7.2, abrir la escena de prueba que ya usaba la fase 1.

```sh
godot --headless --editor --import --path .
godot --path . res://game/vehicles/tilp_phase1.tscn
```

La ruta conserva el nombre histórico para que los ensayos y accesos existentes carguen la guagua completa. Sigue siendo una sesión independiente. El arranque del juego, el mapa, el HUD de ejemplo y el audio compartido se conservan. Por eso todavía se ven el encargo de plátanos, el icono de camión y la temperatura N/D del HUD.

- WASD o flechas para conducir, R para restablecer y V para alternar cámara de seguimiento y puesto izquierdo. Ojos a (−0,68, 2,50, −7,84) m respecto al centro del eje trasero a ras de suelo.
- B solicita la apertura conjunta de las dos puertas derechas hasta 0,3 km/h. B de nuevo solicita el cierre. El bloqueo impide salir antes del cierre de las tres hojas. Cada ciclo de ida o vuelta dura 1,30 s sin obstrucciones. Un obstáculo detiene el movimiento hasta dejar libre el barrido. El arrodillamiento nominal es de 7 cm.
- Monitor izquierdo con vista de la puerta central desde arriba. Solo se crea al entrar en primera persona con renderizador gráfico. Resolución 320 × 180, actualización limitada a 12 Hz. El volante sigue la dirección y las agujas siguen las señales de km/h y RPM.

## Modelo y presupuesto gráfico

La fuente aprobada es `art/TILP_F7.blend`. El exportador duplica la jerarquía editable en `art/TILP_F8.blend` antes de agrupar temporalmente las piezas en memoria. La copia contiene propiedades para el ángulo de apertura de las hojas. La articulación, las colisiones y los instrumentos se ejecutan en Godot. El GLB no contiene la iluminación de estudio, un recorrido pregrabado ni clips de conducción.

```powershell
$base = "$env:USERPROFILE\Downloads\TILP-Realista-1a1"
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b "$base\art\TILP_F7.blend" -t 3 --python-exit-code 1 --python "$PWD\tools\tilp\package.py" -- --out $base --export "$PWD\game\vehicles\tilp_1a1.glb"
```

La exportación conserva 64.983 triángulos, 52.383 únicos y 51 plazas enlazadas. De 1.432 objetos evaluados en Blender se pasa a 73 nodos de malla en el GLB, con 23 mallas únicas. Las letras son geometría. Cada eje delantero y cada pareja de gemelas sigue el pivote de su lado. En ejecución, las 51 plazas usan un solo MultiMesh. La carrocería copia la actitud de la suspensión. Las ruedas siguen su articulación propia. Los volúmenes gráficos de la fase 1 permanecen ocultos para cotejar medidas.

El importador genera LOD y mallas de sombra. Se retiran por distancia los instrumentos y la cabina a 38 m, mampara a 48 m, accesos a 55 m, bajos a 58 m, equipamiento del salón a 72 m, asientos a 86 m y rotulación lateral a 110 m, con margen de 3 m. Las mallas visibles de la guagua que circule como tráfico usan los mismos rangos. Este trabajo no añade tráfico al mapa.

| Prueba aislada a 2560 × 1440, OpenGL Compatibility | Llamadas visibles | Primitivas visibles |
| --- | ---: | ---: |
| Escena vacía | 0 | 0 |
| GLB directo a 16 m | 284 | 64.983 |
| Vehículo montado a 16 m | 134 | 54.583 |
| Vehículo montado a 64 m | 88 | 33.509 |
| Vehículo montado a 145 m | 63 | 16.019 |

Medido en una RTX 3070 Ti Laptop con una sola luz sin sombras. Los contadores son del pase visible del viewport. El contador de primitivas de este motor con MultiMesh no permite deducir cuántos asientos hay. Se cotejaron las 51 transformaciones de la GPU contra las 51 del GLB. En la escena completa sí intervienen mundo, sombras, HUD y monitor. No se infiere una ganancia de FPS de las llamadas aisladas.

## Límites de la simulación y ficha

Se conserva `bus_tilp_1a1.tres`. Las 111 entradas de la ficha original incluyen controles, calibraciones y datos descriptivos. Se mantiene la numeración por grupos de `fleet-vehicle-specs.md`, que describe también otra guagua antigua. Aquí se usa exclusivamente el perfil `bus_tilp_1a1`.

| Grupo | Aplicación en esta escena |
| --- | --- |
| 1–17 y 19–26 | Límites 80/12 km/h, aceleración 2,2 m/s² como techo, reversa con espera de 0,35 s, freno, retención, gravedad, dirección, adherencia, daños y actitud suspendida. |
| 18 y carga | 12.367 kg en vacío. 51 personas de 75 kg suman 16.192 kg sin equipaje. Se calculan reparto, inercia, confort y deriva. No se expulsan pasajeros. Los puntos de masa conservan la estimación de la fase 1, no se recalculan a partir del tapizado. |
| 27–37 | Curva de 1.200 Nm, límite de 220 kW, 550–2.200 rpm, tracción trasera, seis marchas de juego, diferencial estimado de 3,36, eficiencia de 0,88, cambio progresivo de 0,48 s y retardador. |
| 38–45 | Presión, desgaste y adherencia longitudinal y lateral por firme. Radio efectivo 0,52 m. Neumáticos visuales de 1,0435 × 0,295 m. |
| 46–53 | Centro de masa, inercia de guiñada, viento, resistencia y envolvente. La caja de colisión de 2,55 × 3,09 × 12,18 m empieza a 0,28 m en reposo y termina a 3,37 m. Los espejos llevan el ancho visual a 3,132 m y quedan fuera de la caja. |
| 54–59 | Suspensión aproximada con recorrido nominal de 0,18 m, freno 45/55 con ABS arcade y pérdida térmica de eficacia. |
| 60–69 | Voladizos 2,76/3,34 m y batalla 6,08 m. Corrección documentada de +4 cm detrás para cerrar las cotas. Vías estimadas 2,08/1,86 m. La caja y los cuatro cilindros de apoyo son independientes de la malla. Hay seis gomas visibles y cuatro contactos de 0,295 m. Un bordillo estrecho en un extremo de las gemelas puede no alcanzar el contacto central. |
| 70–95 | Firme, agua, viento, umbrales de bordillo y cresta, rebote, riesgo de vuelco, calor, desgaste de embrague, pinchazo, daños, límites de pendiente, retroceso y deriva. La niebla depende de la sesión. Los datos de ruido no generan audio. Remolque no admitido. |
| 96–103 | Dos accesos, tres hojas, tres cajas móviles activas al desplegarse, bloqueo y descenso. Umbral de confort de 5 m/s². Cartel TILP sin línea. No hay pasajeros animados, circulación peatonal por el interior ni cobro. |
| 104–111 | Se comprueban MMA de 18.000 kg y límites de eje de 7.100/11.500 kg. OM936, 7,7 l, GO190, 295/80R22.5, 5,2 m³, 340 l y 28 l/100 km son referencias. No hay consumo, equipaje adicional, horario ni misiones nuevas. |

La perspectiva de cabina permite ver por el parabrisas y la mampara. El HUD compartido tapa parte del borde del cuadro. El punto de inicio del mapa mira en diagonal a la ladera. El monitor muestra los escalones de la puerta central y los espejos conservan el material reflectante, sin vídeo. La plataforma PMR se mantiene plegada.

## Verificación reproducible

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/tilp_model.gd
godot --headless --path . --fixed-fps 60 --script res://tests/tilp_dynamics.gd
godot --headless --path . --fixed-fps 60 --script res://tests/tilp_limits.gd
godot --headless --path . --fixed-fps 60 --script res://tests/tilp_puerto.gd
godot --headless --path . --fixed-fps 60 --script res://tests/tilp_lp1.gd
```

Para guardar un informe, añadir `-- --report=RUTA_ABSOLUTA.json`. Para comprobar la GPU, ejecutar `tilp_model.gd` sin `--headless`. La prueba sin pantalla inspecciona las posiciones de origen y el número de instancias porque el renderizador vacío devuelve matrices identidad. Las comprobaciones gráficas siguientes requieren dos carpetas existentes y absolutas.

```sh
godot --path . --fixed-fps 60 --script res://tools/tilp/tilp_review.gd -- --renders="$RENDERS" --report="$REPORTS/F8_review.json"
godot --path . --fixed-fps 60 --script res://tools/tilp/tilp_render_metrics.gd -- --renders="$RENDERS" --report="$REPORTS/F8_render_metrics.json"
```

La CI habitual añade el ensayo del modelo a dinámica, límites y puerto. La ejecución manual de Godot validation añade al final la LP-1 estricta y amplía el tiempo disponible. El ensayo usa entradas de conducción, sin imponer posiciones durante el avance. Se conserva el fallo ante un solo paso sin bandera de suelo. Cuando la guagua acaba de perder el suelo, había apoyo en las cuatro ruedas, el sondeo vertical de Godot no lo recupera y no hay contacto de pared, se repite el barrido hasta 25 mm según la normal de la calzada. Si vuelve a fallar, se prueba con 2 mm adicionales de margen de recuperación. Se restauran inmediatamente la dirección, la distancia y el margen de 1 mm. Solo cuenta el contacto que confirma Godot. Las métricas `snap_retries` y `snap_recovered` cuentan los pasos en los que se intentó y se logró recuperar el contacto. Las vistas de GPU son comprobaciones locales.

## Resultado local del 29 de diciembre de 2026

- Importación correcta, 33/33 comandos de la suite local, incluidos Node y 32 ejecuciones de Godot. Tras el último ajuste de recuperación se repitieron los cuatro ensayos específicos, la subida completa y la verificación gráfica. Pasaron 199/199 controles del modelo sin pantalla, 200/200 con GPU y 151/151 de dinámica y límites. No se lanzó la CI remota.
- En la sesión real se verificaron V, B, vista exterior, monitor, 86° de las tres hojas, vuelta al reposo y las 51 transformaciones de asiento. La prueba con bolardo detuvo la apertura a 33,16° sin penetración. Con el obstáculo retirado se completó el recorrido. Dos segundos sin entradas tras cerrar mantuvieron la guagua a 0 km/h.
- La referencia de fase 1 llegó al final con cuatro pasos sin bandera de suelo. En un primer ensayo completo de fase 8 hubo tres pasos sin suelo y uno de pared sobre LP1, sin impacto. Ambas pruebas fallaron por el criterio estricto. Un intento parcial interrumpido al caer la memoria libre a 674 MiB queda excluido.
- Resultado final estricto `passed=true`. 6.110,56 m de eje, 99,99966 % de cobertura desde el asentamiento hasta que el eje delantero alcanzó el extremo. 6.070,84 m de desplazamiento acumulado del eje trasero en planta, 71.434 pasos a 60 Hz, 1.190,57 s simulados, 18,36 km/h de media y 26,74 km/h de máxima. La guagua iba vacía.
- Cinco recuperaciones confirmadas en cinco pasos con segundo sondeo. 285.736 rayos a la carretera, máscara 15 en todos los pasos. Cero pasos sin suelo, muros, impactos, solapes, bloqueos de barrido o salidas del ancho nominal. Se registraron 14 contactos secundarios del reverso del pavimento, tratados según el criterio de fase 1, y una diferencia vertical máxima de 30,92 mm entre la cota del centro menos radio y la calzada. Condición final 100 %.
- 21 grupos de curvas y seis horquillas. Recorte máximo 1,497 m, barrido de morro 1,493 m y de cola 0,489 m. Margen mínimo de la caja 0,068 m. En 38.443 pasos se ocupó parte del carril contrario, hasta 2,784 m. La subida exige reservar espacio en las curvas cerradas, sin cruce simultáneo.
- En el puerto se completó la alternativa del muelle de 153,46 m con 16.844 rayos sin fallos. El cruce en 6,77 m de ancho dejó 0,834 m entre guaguas y 0,416 m de margen de carril. El frontal deliberado se mantuvo dentro de la tolerancia de 1 mm. La rotonda de 4,90 m de ancho sigue siendo insuficiente para el giro continuo. Hay 9,48 m de radio exterior disponible frente a 10,73 m necesarios, con salida de la rueda delantera derecha.
