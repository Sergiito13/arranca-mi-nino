# Guagua TILP realista 1:1 — Fase 1

Estado: blockout de validación; ningún diseño exterior o interior definitivo. Las fases 2–8 esperan aprobación. Se conserva la Dyna como principal y el mapa, HUD y sonido originales. La escena `game/vehicles/tilp_phase1.tscn` es un acceso independiente de prueba; `bus_tilp_1a1.tscn` es el vehículo reutilizable. Las diez referencias originales están fuera del repositorio.

## Dimensiones

- Unidades: 1 unidad Godot = 1 m real. Eje X transversal, Y vertical, -Z hacia delante; origen en suelo bajo eje posterior. Escala raíz 1.
- Longitud × ancho × altura total: 12,18 × 2,55 × 3,37 m. Caja de colisión 12,18 × 2,55 × 3,09 m, desde Y=0,28 hasta 3,37; altura libre neutra 0,28 m.
- Batalla 6,08 m. Voladizo delantero 2,76 m y posterior 3,34 m. La ficha de referencia da 3,30 m detrás, pero suma 12,14 m: se asignan provisionalmente 0,04 m al voladizo posterior para respetar la longitud maestra.
- Ejes Z=-6,08/0; vías estimadas 2,08/1,86 m. Cuatro neumáticos provisionales de 1,0435 × 0,295 m (295/80 R22.5), pivotes en los centros. Las gemelas posteriores corresponden a fase 4.
- Cámara a ojos del conductor (X=-0,68; Y=2,50; Z=-8,04), altura estimada; V alterna con exterior y no altera HUD. Prueba de sesión real.
- Masa 12.367 kg, 16.192 con 51 personas de 75 kg sin equipaje, MMA 18.000 kg. Carga por eje medida 5.565/6.802 kg vacía y 6.975/9.217 kg llena (límites 7.100/11.500).
- OM936 220 kW/1.200 Nm, régimen 2.200 rpm, seis marchas y tracción posterior. Curva, relaciones concretas, pérdidas, neumáticos, geometría de vías, rigidez y comportamiento de confort calibrados cuando no consta dato documental.
- Radio de giro del centro del eje trasero 7,62 m; diámetro exterior del neumático 21,46 m; envolvente de esquinas 25,10 m. Cinemática Ackermann, caja rígida y barrido angular; suspensión neumática con compensación acotada a 0,12 m de los 0,18 m de recorrido, sin desplazar ejes ni eliminar colisiones. No es una medición de suspensión real del Intouro.

## Validación reproducible

Godot 4.7.2, 60 Hz. Desde la raíz del proyecto (ejecutar con el binario Godot instalado):

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/tilp_dynamics.gd
godot --headless --path . --fixed-fps 60 --script res://tests/tilp_limits.gd
godot --headless --path . --fixed-fps 60 --script res://tests/tilp_puerto.gd
godot --headless --path . --fixed-fps 60 --script res://tests/tilp_lp1.gd
```

Los tres primeros scripts se incorporan a CI. El recorrido completo, más costoso, se verifica por separado, con criterios estrictos y sin escrituras de posición durante la conducción. Los scripts admiten `-- --report=archivo.json` para exportar métricas.

### Resultados locales (29/12/2026)

- Dinámica 116/116 y límites 35/35. Prueba de cámara y HUD real, error velocidad 0,55 km/h; sin contactos. 0–80 km/h en 30,63/42,63 s vacía/llena; velocidad a 5 s 30,63/26,73 km/h. Frenada desde 40 km/h en bajada 10%: 13,26/18,53 m, 39,7% más con carga. En descenso 24% durante 60 s frenos llegan a 471,21°C, eficacia mínima 48%; estimación del simulador, no temperatura certificada.
- Puerto: maniobra de muelle 153,46 m, 16.844 rayos sin rueda fuera, ningún contacto ni bloqueo. Cruce con otra guagua a 17,93 y 19,11 km/h en tramo de 6,77 m, separación lateral mínima 0,83 m, margen de carril 0,42 m, sin contactos ni invasiones. Ensayo deliberado frontal detiene vehículos sin penetración superior a 1 mm.
- Limitación: vuelta completa en rotonda pequeña del puerto no cabe mediante giro continuo sin salir: radio máximo exterior disponible 9,48 m, neumático exterior requiere 10,73 m; se detiene con una rueda fuera. No se modifica la carretera ni se reduce el vehículo.
- Primer recorrido LP1: 6.110,56 m de eje; 99,99966% de cobertura, extremo delantero alcanzado y asentado. Cero muros, penetraciones, bloqueos de barrido, ruedas o carrocería fuera del ancho nominal, pérdida de apoyo medida por rayos y daños (100%). Hay una notificación de contacto con asfalto (normal descendente a 2,21 m/s, sin daño) y cinco ticks sin bandera `is_on_floor`, con cuatro rayos válidos y separación neumático–asfalto de 0,86–7,24 mm. El criterio estricto registra fallo; no se ocultan ni se reclasifican contactos. Recorte máximo 1,50 m, barrido de morro 1,50 m, cola 0,49 m; invade carril contrario hasta 2,78 m, por lo que las curvas cerradas no son aptas para cruce simultáneo. Segunda prueba con controlador de conducción prudente (sin cambiar vehículo ni criterios): 6.110,56 m, cobertura 99,99966%, 1.190,53 s (19 min 50,53 s), media 18,36 km/h. Cero impactos, muros, bloqueos, solapes, ruedas fuera, carrocería fuera de la carretera y pérdida de apoyo medida por rayos; condición 100%. Recorte 1,497 m, barrido de morro 1,493 m y de cola 0,489 m. Invasión máxima del carril contrario 2,784 m. Cuatro ticks sin bandera `is_on_floor` (0,067 s acumulados), 4/4 rayos válidos y separación de 2,83–7,82 mm; por ello el test estricto continúa dando `passed=false`. Se informa esta limitación sin cambiar los umbrales. El usuario decide si acepta el blockout para continuar, no se declara CI remota en verde.

## Alcance pendiente

Los 111 parámetros originales aportan perfiles arcade, físicos y de carretera; comodidad, carga, puertas e interbloqueo, térmica, retención y adherencia están representados; acabados, animaciones de puertas reales, señalética, audio, horario, interior, calibración visual/operativa, LOD y colisiones definitivas corresponden a fases posteriores. No se afirma que cada parámetro descriptivo esté implementado como mecánica visible. El distintivo ficticio definitivo será estrella de tres puntas sin anillo con barra debajo. No se modifican archivos del mapa, HUD, sonido ni vehículos existentes.
