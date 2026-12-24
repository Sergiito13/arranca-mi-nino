# Time · checkpoint de revisión visual

Base develop 0fe0c4c. Rama feature/time-photo-fidelity, sin fusionar.
Los tres primeros bloques son 2f22d1f (132 referencias y licencias),
afede13 (geometría, marcas y defensas) y de36ed9 (paisaje e iluminación).
El cuarto guarda los ajustes tras las comparativas y las pruebas.

En Windows se puede verificar o extraer el lote con ./tools/prepare_time_references.ps1.
Para reproducir los pares, usar ./tools/compare_time_gps.ps1 -Round nueva.
La escena y los recursos están generados con Godot 4.7.2. El generador
sigue en tools/generate_time_map.gd. El manifiesto y la cámara de conducción
se conservan. Véanse time-observaciones.md y time-fuentes.md.

Evidencia local ignorada en .time-review/. Las rondas base2, r1, r2 y final
contienen 20 pares y samples.csv. Base2 ya tiene cambios de luz. Las tomas
002, 007, 013, 017, 030, 034, 037, 047, 055, 060, 066, 072, 079, 086,
093, 100, 104, 111, 117 y 126 mantienen GPS horizontal y rumbo. La altura
sobre la calzada interpolada se estima en 1,50 m jugables, campo vertical
62 grados y cabeceo según pendiente a diez muestras. Desplazamiento respecto
al eje entre -2,374 y +1,797 m. No hay calibración óptica ni corrección lateral.

Se revisaron las 132 fotos y los pares de r2. Se corrigieron los picos entre
horquillas, los postes y la vegetación y se dividió la pintura sobre la diagonal
de los triángulos. Queda terminar la revisión visual individual de los 20 pares
de final, sobre todo las pendientes en 030 y 079, la pantalla de 055, la
palmera de 072 y la plaza del Mirador 100–104. Relieve lejano, tuberías,
tendidos y alturas de fincas siguen siendo aproximaciones. El triángulo de
094 se ve de bajada, el pictograma de desprendimientos es inferido de la
ilustración porque el original está sobreexpuesto. No se verificaron estanques.

Pasaron 15.147 consultas de calzada, 2.524 de chasis, 696 de márgenes y
40.152 de plantas. Conducción desde la muestra 884 a la 920 en drive-final.
Arranque real con --path y datos aislados en startup1, cuatro capturas y salida
0. La tanda validate.ps1 -FullRoute se inició antes de la pausa. Consultar
.time-review/validation.txt para confirmar el resultado. No avanzar a misiones
ni fusionar sin aprobación.
