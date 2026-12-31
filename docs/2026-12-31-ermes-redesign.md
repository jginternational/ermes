# ERMES para GiD 18: rediseño del problemtype

## Objetivo

Sustituir la interfaz clásica (`ERMES.gid`: .cnd/.mat/.prb/.bas) por un problemtype
customlib (`ermesv2.gid`) más fácil de usar, sin tocar el solver.

Decidido con Javi (31-12-2026):

- Árbol rediseñado por flujo de trabajo, más un asistente para casos típicos.
- Solo proyectos nuevos: no hay conversor de proyectos clásicos.
- GiD 18.0 como mínimo.
- Trabajo en la rama `feature/ermes-redesign`; `ERMES-20.0.4` no se modifica.

## Contrato con el solver

El ejecutable lee `<proyecto>.dat` y `<proyecto>-1.dat` ... `-19.dat`. El contenido debe
ser equivalente al del problemtype clásico para los mismos datos. "Equivalente" significa:
mismas órdenes, mismos nodos y elementos, mismas propiedades. Pueden cambiar el orden de
los elementos y la numeración de `PROPERTIES[n]`, que es interna.

## Enfoques considerados

1. **Completar el árbol existente** (copia 1:1 de los libros clásicos). Rápido, pero
   mantiene nombres crípticos y obliga a crear "materiales" que no lo son.
2. **Árbol nuevo con datos en la propia asignación** (elegido). Puertos, ondas y fuentes
   guardan sus datos en el grupo al que se aplican.
3. **Solo asistente, sin árbol**. Atractivo para principiantes, insuficiente para plasma
   o ajustes avanzados.

## Árbol

| Apartado | Contenido |
|---|---|
| Problem | Tipo de análisis y unidad de la geometría |
| Formulation | Elemento finito, incógnitas, simetría |
| Frequency | Única, barrido o compleja (oculto en electrostática) |
| Materials | Biblioteca de materiales |
| Volumes | Material de cada volumen; región de plasma frío |
| Boundary conditions | PEC, PMC, TEC, tensión, contorno abierto, flujo, periódicas, Robin importado |
| Ports and incident waves | Guía rectangular TE10, coaxial TEM, onda plana, haz gaussiano |
| Current sources | Densidad de corriente (5 tipos en una sola condición) |
| Results | Campos a visualizar, animación, integrales, formato |
| Solver | Tipo, tolerancia, iteraciones, hilos |
| Advanced | Estabilización, singularidades, normales, importación/exportación |

Solo se muestra lo que aplica al modo elegido.

## Mejoras de uso

- **Puertos automáticos**: esquinas (TE10) y centro/diámetros (coaxial) se calculan a
  partir de la superficie asignada. Se pueden introducir a mano.
- **Parámetros S desde el propio puerto**: ya no hay que asignar dos veces la superficie.
- **Unidades** en frecuencia, ángulos y tensiones; el solver sigue recibiendo SI.
- **Vectores** en un solo campo, con selección de puntos en el modelo.
- **Validación previa** con mensajes concretos, antes de lanzar el solver.

## Detalles que conviene conocer

- El lector del solver no admite exponentes (`1e-6`): se escribe siempre en notación fija.
- GiD ejecuta `ermesv2.win.bat` con su propio intérprete, no con `cmd`: no admite `%~1`.
- En una superficie interior, compartida por dos volúmenes, solo se escribe la cara del
  tetraedro de número menor, como hace el clásico.
- Si un nodo recibe varias tensiones manda la superficie, luego la línea y luego el punto,
  como en el clásico.
- El solver solo calcula los parámetros S si hay un único puerto con amplitud distinta de 0.
- Las mallas cuadráticas se admiten: solo se escriben los cuatro vértices.
- Diferencia intencionada con el clásico: la animación escribe siempre 32 pasos. El clásico
  redondea el tiempo y a veces escribe 33.

## Fuera de alcance

Conversor de proyectos clásicos, cambios en el solver, traducción del manual.
