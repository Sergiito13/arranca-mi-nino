# Documento de diseño — ¡Arranca, mi niño!

**Autor de la visión:** Sergio Leal Priere
**Fecha:** 23 de diciembre de 2026
**Estado:** borrador v0.2 — dirección decidida el 23-12-2026: **arcade low poly diorama** (sustituye la v0.1 de simulador realista, descartada por alcance)
**Nombre:** *¡Arranca, mi niño!* (decidido por Sergio el 23-12-2026)

---

## 1. Concepto

Juego arcade de conducción y reparto en mundo abierto inspirado en La Palma,
con identidad propia: **no es competición, es trabajar en la isla**. Estilo
visual low poly tipo diorama, colores planos y cálidos, aspecto de maqueta.

El jugador empieza con una furgoneta pequeña haciendo repartos locales
—recoger piñas de plátano en fincas y llevarlas al almacén, repartir comida,
entregar paquetes de correos— y progresa hasta conducir camiones en rutas
entre municipios. La isla es el mapa; el trabajo es el juego.

**Pilares de diseño:**

1. **Conducción arcade divertida.** Acelerar, girar y derrapar un poco, con
   una ligera sensación de peso al ir cargado. Nada de embrague ni curvas
   de par: que se sienta bien casi sin afinar.
2. **La carretera como protagonista.** Curvas, estrechamientos, muros de
   piedra, plataneras, pinar, miradores y ambiente canario en low poly
   diorama, con la luz y el color haciendo el trabajo visual.
3. **Trabajo con sentido local.** Cada carga y cada ruta salen de la vida real
   de La Palma: plátano, correos, comida, material, combustible.
4. **Progresión tranquila.** Sin prisa arcade: ganar dinero, mejorar el
   vehículo, desbloquear rutas y cargas más exigentes.

**Lo que no es:** no es rally, no es cronoescalada, no es un clon de Euro
Truck con otro mapa. No habrá marcas reales de vehículos ni empresas.

---

## 2. El primer paso jugable (MVP): la subida al Time cargado

La primera porción jugable es la **subida al Time por la LP-1**, desde el
cruce de Las Angustias hasta pasado el Mirador del Time: 6,15 km, 430 m de
desnivel, 6,65 % de pendiente media y una zona muy virada de unos 2,5 km
(datos de la prueba real Subida a El Time).

La misión del MVP: recoger piñas de plátano en una finca de la zona baja
(plataneras del Valle de Aridane / Tazacorte) y subirlas cargado en la
furgoneta hasta un almacén pasado el mirador. Sin cronómetro de competición:
se valora llegar con la carga en buen estado, sin golpes y con una conducción
limpia.

**Criterio de éxito del MVP:** que subir el Time cargado sea divertido
—paellas con derrape suave, cuidar la carga en los baches, coronar y ver el
Valle de Aridane— y que el tramo se reconozca como La Palma. Si eso
emociona, se crece. Si no, se sabe en semanas y no en años.

---

## 3. Vehículos y progresión

| Etapa | Vehículo | Trabajos típicos |
|---|---|---|
| 1 | Furgoneta pequeña | Paquetes, comida, piñas de plátano en rutas cortas |
| 2 | Furgoneta grande / camión ligero | Reparto entre municipios, material |
| 3 | Camión | Cargas pesadas, rutas largas, puerto y almacenes |

- Vehículos **genéricos** con sabor local (sin marcas reales).
- Mejoras: motor, frenos, suspensión, neumáticos, capacidad de carga,
  refrigeración para comida.
- Desgaste y mantenimiento: combustible, neumáticos, averías si se maltrata.
- Economía sencilla: cobrar por entrega, pagar combustible y reparaciones,
  ahorrar para el siguiente vehículo.

---

## 4. Cargas y misiones

Cada tipo de carga se comporta distinto y pide una conducción distinta:

- **Piñas de plátano:** pesadas, se dañan con golpes y baches bruscos. Ruta
  típica: finca → almacén de empaquetado.
- **Comida:** ligera pero con tiempo límite y temperatura; frenadas y curvas
  bruscas penalizan.
- **Paquetes / correos:** ligeros, muchas paradas, calles estrechas de pueblo.
- **Material de obra:** muy pesado, afecta mucho a la física; rutas de montaña.
- **Combustible / líquidos:** el líquido se mueve en el depósito y empuja en
  curvas y frenadas (fase avanzada).

Sistema de encargos: tablón de trabajos por zona, reputación con clientes
locales (fincas, almacenes, correos, restaurantes) y encargos especiales
(fiestas del pueblo, vendimia, mudanzas).

---

## 5. Conducción arcade

Objetivo: divertida y accesible, no simulación. Componentes:

- **Controlador arcade:** acelerar, frenar/marcha atrás, girar con derrape
  suave al entrar pasado en curva. Sin marchas ni embrague.
- **Sensación de carga:** ir cargado de plátanos hace la furgoneta un poco
  más lenta y balanceante; los golpes dañan la carga y reducen el cobro.
- **Superficies:** asfalto normal, tierra de pista de finca más lenta y
  resbaladiza, baches que hacen saltar la carga.
- **Controles:** teclado y mando como referencia; volante opcional sin
  force feedback serio.
- **Cámara:** tercera persona persecución suave; interior opcional más
  adelante.

---

## 6. Mundo: La Palma jugable

- **Base real, escala de maqueta:** trazados inspirados en carreteras reales
  (OpenStreetMap como referencia), comprimidos para que los trayectos duren
  minutos, no decenas de minutos. La isla como diorama reconocible.
- **Crecimiento por zonas:** Time → Los Llanos y Tazacorte → Valle de Aridane
  completo → Santa Cruz de La Palma y el puerto → norte (Barlovento, Garafía)
  → Roque de los Muchachos → sur (Fuencaliente y la zona volcánica).
- **Detalle cercano a la carretera:** baches y remiendos de asfalto,
  estrechamientos con cesión de paso, muros de piedra, quitamiedos, señales,
  plataneras e invernaderos, pinar canario, tabaibal, miradores, casas y
  pueblos reconocibles sin copiar edificios concretos con marca.
- **Ambiente:** ciclo día/noche, luz atlántica, mar de nubes, lluvia ocasional
  en el norte, viento en cumbres. Sonido ambiente: pájaros, mar, motor,
  carga que se mueve.
- **Tráfico:** guaguas, coches y otros repartidores con IA sencilla y
  comportamiento canario: ceder en estrechamientos, saludar con las luces.

---

## 7. Presentación y gráficos

- **Low poly diorama:** formas simples, flat shading, colores planos y
  cálidos. Un pino son dos conos y queda bien; todo combina porque el
  estilo lo perdona todo.
- Cámara en tercera persona como vista principal; HUD mínimo (encargo,
  carga, monedas).
- Iluminación cálida, atardeceres sobre el Valle de Aridane como momento
  firma del juego.
- Interfaz mínima y diegética cuando se pueda: GPS en el salpicadero,
  albarán de entrega en papel al llegar.

---

## 8. Tecnología

- **Motor propuesto: Godot 4.** Gratuito, sin royalties, física de vehículos
  integrada, exportación a Windows. Alternativa a evaluar si la física se
  queda corta: Unity (más ecosistema de vehículos, licencias a revisar).
- Controlador arcade sencillo sobre la física del motor; nada de modelo de
  neumático propio.
- Pipeline de mapa: datos OSM + elevación → spline de carretera → malla de
  vía con detalle (baches como deformación/decals) → vegetación y props por
  reglas según zona y altitud.
- Plataforma inicial: Windows (el Razer de Sergio como máquina de referencia).
- Rendimiento objetivo: 60 fps estables en gama media; detalle cercano con
  LOD agresivo en lo lejano.

---

## 9. Alcance honesto y fases

Con arcade + low poly, el proyecto es alcanzable en solitario con ayuda de
IA: prototipo en días o pocas semanas, juego del Valle de Aridane en meses,
isla entera viable. Aun así se crece por porciones jugables:

1. **Fase 0 — Sensación:** furgoneta en un tramo corto de curvas; conducción
   arcade divertida. Sin misión.
2. **Fase 1 — MVP Time:** ruta completa del Time, carga de plátanos con peso
   y daño, entrega en almacén, cobro. Escenografía reconocible.
3. **Fase 2 — Valle de Aridane:** Los Llanos, Tazacorte, El Paso; paquetes y
   comida; tráfico básico; economía y mejoras.
4. **Fase 3 — Isla:** Santa Cruz, puerto, norte y cumbres; camión; clima.
5. **Fase 4 — Pulido/publicación:** si el juego lo merece, Steam con demo
   del tramo del Time.

Cada fase debe ser jugable y divertida por sí misma. Nada de construir la
isla entera antes de que conducir se sienta bien.

---

## 10. Riesgos y decisiones abiertas

- **Sensación arcade:** que conducir sea divertido es el riesgo principal.
  Mitigación: fase 0 dedicada solo a eso, iterando con las manos.
- **Arte:** el low poly perdona, pero la consistencia de paleta y luz es lo
  que separa "bonito" de "barato". Mitigación: paleta cerrada y props
  reutilizables.
- **Tiempo:** compite con BasaltOS y el resto de proyectos de Sergio.
  Mitigación: fases cortas con criterio de parada.
- **Marcas y derechos:** vehículos, empresas y rótulos genéricos; nombres de
  pueblos y carreteras reales son geografía, no marca.
- **Decisiones pendientes:** nombre del juego, Godot vs Unity tras la fase 0,
  escala del mapa al crecer, si habrá multijugador algún día (de momento no).

---

## 11. Ideas aparcadas (de Sergio, por desarrollar)

- Reparto de comida, correos y paquetes como líneas de trabajo separadas.
- Camionero como etapa final de progresión.
- Ambiente muy detallado: árboles, estrechamientos y baches como firma.

*(Espacio para ir añadiendo las muchas ideas que Sergio ya tiene en mente.)*

---

## 12. Decisiones validadas por Sergio (23-12-2026)

1. **Mundo abierto** con encargos, sin niveles cerrados.
2. **Vehículos:** al principio encargos con vehículos prestados por clientes/
   empresa; poco a poco compras los tuyos.
3. **Personajes con nombre y diálogos**, con humor y sabor canario.
4. **Sesiones cortas o largas**, según el encargo: entregas rápidas de pocos
   minutos y rutas largas de exploración.
5. **Tráfico desde el principio.** Algunas misiones son contrarreloj (p. ej.
   llevar plátanos en la camioneta): al chocar vas perdiendo carga, hasta
   poder perder la misión. El tráfico es parte del desafío.
6. **Daño al vehículo y a la carga**, con consecuencias en el cobro y en la
   misión.
7. **Clima cambiante** (lluvia, niebla/mar de nubes, viento), no solo
   atardecer fijo.
8. **Sin combustible.** Al comprar tu taller, gestionas encargos y negocio
   desde ahí (hub de gestión).
9. **Nombre:** *¡Arranca, mi niño!* Repo: Sergiito13/arranca-mi-nino.
10. **Idioma:** español con canarismos.
11. **La Palma literal:** replicar la isla y sus pueblos reales, no una isla
    ficticia.
12. **Tiempo de desarrollo:** según disponibilidad, compaginando con BasaltOS.
13. **Repositorio público en GitHub** desde el principio.
14. **Desarrollo mitad y mitad:** Muse monta y Sergio prueba, ajusta y aprende
    Godot en el proceso.

**Dirección técnica validada:** arcade low poly diorama, Godot 4, presupuesto
cero (assets CC0 tipo Kenney + generación por código/IA), publicación en
itch.io/web y Android sin coste; iOS fuera por coste de Apple.
