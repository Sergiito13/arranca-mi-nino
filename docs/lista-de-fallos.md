# Lista de fallos y observaciones de juego

Registro de incidencias de «¡Arranca, mi niño!». Se distingue un fallo reproducido de una diferencia artística, una limitación de medición y un comportamiento previsto. No cambiar las físicas, los vehículos ni la geometría automáticamente a partir de una observación.

## Cómo apuntar algo mientras juegas

Envía a Jarvis una frase: **«FALLO: [vehículo] · [zona o tramo] · [qué hice y qué pasó] · ¿se repite?»**. Si puedes, añade kilómetros/hora, captura, dirección de marcha o número de punto P01–P10, y el commit/versión que estabas probando. Si no tienes esos datos, basta con tu frase.

Ejemplo: «FALLO: Dyna cargada · curva del Time antes del mirador · freno y la cámara entra en el risco · 2 veces».

Jarvis registra el aviso con un ID estable, fecha y versión, sin inventar datos; busca duplicados, intenta reproducirlo en local con el mismo escenario y clasifica el estado. Si se confirma, propone una tarea concreta con criterio de aceptación y test de regresión; la corrección se hace en un bloque/commit posterior autorizado. Si no se reproduce, conserva el aviso como **pendiente de evidencia**, no lo borra. Las capturas o archivos de juego sensibles siguen fuera de Git; enlazar solo los informes publicables. No se inicia ninguna misión a partir de esta lista.

## Registro inicial — bloques 1, 2 y 3

| ID | Fecha (Canarias) | Dónde / vehículo | Qué pasó y evidencia | ¿Se repite? | Estado / siguiente tarea |
|---|---|---|---|---|---|
| F-001 | 27/12/2026 | Banco sintético, Dyna 6 piñas, bordillo de 12 cm a 40 km/h | Golpe con 32,22% de daño y pinchazo; se conservan las 6 piñas. [Ensayo](ensayo-conduccion.md). | Observado con protocolo fijo; una sesión completa y una rápida. | **Decisión de diseño**: Sergio decide si ese impacto debería desprender carga. Si sí, test de umbral por daño/impacto sin cambiar la ruta normal. |
| F-002 | 27/12/2026 | LP-1, Dyna vacía y cargada | Pico de pendiente interna del solucionador de contacto 91,66–91,67%, sin pérdida de suelo ni choque. Corsa 20,82%. No es la pendiente del eje cartográfico. | En ambos estados Dyna; PK exacto no registrado en primera medición. | **Pendiente de evidencia**: repetir solo el punto con la estación registrada por la herramienta, contrastar con rasante y HUD; no alterar físicas sin reproducción. |
| O-003 | 27/12/2026 | Prueba de maniobra, Corsa, bordillo 12 cm a 8 km/h | Se detiene y queda 97,78% de condición; la ficha fija límite de 9 cm. | Observado en ensayo controlado. | **Previsto**: no se considera fallo; revisar tacto solo si Sergio lo pide. |
| V-004 | 27/12/2026 | Dyna, cinco vistas | Cabina/arcos angulares, suciedad y densidad/volumen de piñas menores que en hoja. [Revisión visual](revision-visual-flota.md). | Visible en comparativas. | **Aprobación artística pendiente**; mantener Dyna principal intacta. |
| V-005 | 27/12/2026 | Guagua TILP | Frontal y techo planos, ópticas/ventanas/interior simplificados frente a la hoja. | Visible en cinco vistas. | **Decisión de Sergio** antes de remodelar. |
| V-006 | 27/12/2026 | Lancia 037 | Silueta prismática, alerón dominante, ópticas simplificadas. | Visible en cinco vistas. | **Decisión de Sergio** antes de remodelar. |
| V-007 | 27/12/2026 | Corsa CICAR Thrixel | Amarillo más saturado bajo sol del juego, ondulaciones en transiciones, ópticas/interior simplificados; CORSA aparece a la derecha, no centrado. | Visible en comparativas (sombra y sol). | **Decisión artística**; no deformar ni sustituir la malla original sin autorización. |
| M-008 | 27/12/2026 | LP-120, P01–P06 | Ermita, muros, pretiles, fachadas/roca, cultivos y faroles todavía simplificados. [Comparativas](revision-puerto-tazacorte.md). | Visible en los puntos documentados. | **Pendiente visual**: priorizar por referencia exacta; no inventar tamaños ni texturas geográficas. |
| M-009 | 27/12/2026 | Puerto, P07–P09 | Fachadas/cubiertas, paredón, palmeras, mobiliario y horizonte no coinciden en detalle. | Visible en las tres vistas. | **Pendiente visual**: más volumen/fidelidad por punto, sin romper carriles ni colisiones. |
| M-010 | 27/12/2026 | Entrada al puerto, P10 | Muro/elementos portuarios simplificados; cámara reajustada 5,75 m, superior a precisión GPS declarada de 4 m. | Una referencia con incertidumbre. | **Limitación de evidencia**: otra foto/posición o confirmación de Sergio; no tratar encuadre como error de geometría métrico. |
| O-011 | 27/12/2026 | Acceso portuario, últimos ~64 m | Vial de un carril de 3,6–4,5 m según ortofoto; prueba antigua pedía dos trayectorias y daba coincidencias con acera. Nueva prueba conserva soporte y chasis en trayectorias válidas, 8.904/8.904. | Reproducido en prueba antigua; validado tras corrección de trayectoria. | **Resuelto en validación**: no se eliminaron colisiones. Maniobras manuales pendientes, no rebajar la cobertura. |

## Criterios de estado

- **Nuevo / pendiente de evidencia:** conservar descripción original y datos que faltan.
- **Confirmado:** pasos de reproducción, frecuencia, impacto, resultado esperado y medido.
- **Decisión de diseño / aprobación artística:** no es una regresión por sí misma; Sergio decide el objetivo.
- **Previsto / resuelto:** motivo, evidencia y prueba correspondiente.
- **Verificado tras corrección:** commit y test de regresión, sin cerrar solo por intuición.

Las decisiones de sensaciones, modelos y mapa aún corresponden a Sergio. Los bloques 4 y 5 y las misiones permanecen fuera del desarrollo hasta autorización posterior.
