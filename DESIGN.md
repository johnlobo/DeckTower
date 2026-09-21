# DeckTower — Documento de Diseño

Juego tipo Slay the Spire para Amstrad CPC. Roguelike deck-building.

Estado: **en definición**. Este documento se va completando en vivo durante la fase de diseño, antes de escribir código.

---

## Decisiones tomadas

### Base técnica
- Motor: CPCtelera, siguiendo arquitectura y convenciones de `model01` (boundary `sys/`↔`game/`, ECS con array genérico, sistema de banking `sys/mem.s`).
- No se reusa código de `DeckHero` (tenía problemas de acoplamiento, ver análisis previo).
- Se añaden solo los sistemas de model01 que hagan falta, incrementalmente — no copiar todo de golpe.

### Memoria
- Objetivo: **128K con banking**, reusando `sys/mem.s` de model01.
- Motivo: cartas + texto + sprites enemigos + 3 niveles de mapas probablemente no caben en 64K.
- Si al final el contenido cabe en 64K, banking simplemente no se usa.

### Estructura del juego
- Mapa de 3 niveles, cada uno termina en jefe. Tras el jefe del nivel 3, jefe final.
- Mapa de cada nivel: **grafo de nodos fijo** (conexiones prediseñadas, como los `.tmx` de DeckHero), pero **tipo de nodo asignado de forma procedural** con reglas (aún por definir).
- Tipos de habitación: combate normal, combate élite, enigma, mercado, cofre, **descanso** (añadida en fase de implementación del mapa — cura vida o mejora una carta, estilo StS; mecánica exacta pendiente de definir), (+ jefe al final de cada nivel).
- Combate: deck-building. Mazo inicial básico, tras cada habitación se puede conseguir cartas nuevas, maldiciones, pociones u oro.

### Combate
- Energía por turno (modelo StS clásico): cada carta cuesta energía, se roba mano y descarta cada turno.
- Tipos de carta: **Ataque / Habilidad / Poder** (Poder = efecto permanente durante el combate).
- Intención de enemigo visible antes de que actúe (icono de acción prevista, tipo `s_status` ya usado en DeckHero).

### Progresión y persistencia
- Reliquias/artefactos: sí, efecto pasivo durante toda la run, se consiguen en cofres/jefes/eventos.
- Mapa por nivel: grafo tamaño medio, ~20-25 nodos, tipo StS real (varias columnas, ramificación).
- Guardado: sí, en disco, al terminar cada nivel/jefe (checkpoint entre niveles, no mid-combate).

### Técnico adicional
- IA enemigos: bytecode `sys/beh.s` de model01 (WAIT/CONDITION/GOTO/ACTION), no rutinas fijas por enemigo.
- Modo gráfico: **Modo 0** (160×200, 16 colores) — mismo criterio que DeckHero (`PALETTE0`).

### Habitaciones especiales
- Mercado: cartas + pociones + eliminar carta del mazo (deck-thinning), estilo StS clásico.
- Cofres: recompensa variable — oro, carta o reliquia.
- Enigma: elección de texto con 2-3 opciones, cada una con consecuencia distinta (oro/vida/carta/maldición, etc.).

### Contenido
- Enemigos por nivel: ~4-5 normales + 2 élite + 1 jefe (pocos, muy reusados en combinación).
- Pool total de cartas adquiribles: ~40-50 (todo el juego).
- Rareza de cartas: 3 niveles — Común / Poco común / Rara (StS clásico, pesos de aparición).

### Generación de mapa — reglas
- Sin élite/enigma en primera columna.
- Jefe solo en último nodo del nivel.
- Mercado y cofre no consecutivos.
- Élite no en últimas columnas antes del jefe (deja margen para curar/preparar).

### Valores de combate
- Energía por turno: 3. Mano robada por turno: 5 cartas (StS clásico).

### Pociones, maldiciones, reliquias
- Pociones: inventario limitado a 3 slots, uso libre dentro o fuera de combate según tipo de poción. Implementado — ver [design/potions.md](design/potions.md).
- Maldiciones: se pueden quitar del mazo pagando en mercado, igual que deck-thinning normal (sin caso especial).
- Reliquias: mayormente modificadores numéricos simples (flags/valores en estado de partida), sin sistema de hooks/eventos complejo.

### Save en disco
- Estado completo de la run: mazo, vida, oro, reliquias, pociones, nivel/nodo actual, y tipos de nodo generados en el nivel en curso (para retomar exacto).
- 3 slots de guardado independientes.

### UI de mapa
- Vista completa del grafo del nivel en pantalla (~5-6 columnas visibles a la vez). Cursor salta entre nodos conectados alcanzables desde la posición actual (izquierda/derecha entre columnas, arriba/abajo dentro de la ramificación).

### Economía
- Precios de mercado (escala reducida, run corta de 3 niveles): carta común ~25, poco común ~40, rara ~75, poción 25 (fijo), eliminar carta ~40 (creciente cada uso).
- Oro por combate: normal 5-10, élite 15-20, jefe 40-50.
- Reliquias: catálogo total ~10.
- Loot table de cofres: 50% oro (15-35), 35% carta (rareza por pesos normales), 15% reliquia.

### UI de combate
- Layout similar a DeckHero: jugador izquierda, enemigo centro-arriba, mano abajo, mazo/descarte lateral. Reusa distribución de `common.h.s` de DeckHero (DECK_X/Y, HAND_X/Y, etc.) como punto de partida, sin arrastrar el código.

### Estructura del grafo de mapa
- ~5-6 columnas por nivel, conexiones simples 1 a 1 o 1 a 2 entre columnas (sin cruces).
- 3-4 nodos iniciales distintos (varias entradas al grafo) — el jugador ya elige ruta desde el primer paso.

### Mazo inicial y curva de cartas
- Mazo inicial: ~7-8 cartas (reducido).
- Curva de coste del pool: mayoría 1-2 energía, pocas de coste 0, muy pocas de 3+.

### Mecánicas de combate
- Estados: Veneno (daño/turno), Debilidad (-daño infligido), Vulnerable (+daño recibido), Fuerza (+daño permanente combate), Destreza (+bloqueo permanente combate).
- Exhaust: sí, algunas cartas se destruyen al jugarse (zona "exhausted" además de mazo/mano/descarte).
- Bloqueo: se resetea al inicio del turno del jugador (StS clásico).
- Zonas de carta por combate: mazo, mano, descarte, exhausted (4 zonas).

---

## Documentos de contenido

- [design/cards.md](design/cards.md) — catálogo borrador de cartas (mazo inicial + 40 adquiribles)
- [design/enemies.md](design/enemies.md) — catálogo de enemigos, aprobado (25 distintos: 15 normales, 6 élite, 3 jefes de nivel, 1 jefe final)
- [design/relics.md](design/relics.md) — catálogo borrador de reliquias (10)
- [design/potions.md](design/potions.md) — catálogo de pociones (8), implementado
- [design/curses.md](design/curses.md) — catálogo borrador de maldiciones (6)
- [design/events.md](design/events.md) — catálogo borrador de enigmas/eventos (10)

## Pendiente de definir

- Formato exacto de datos de save (estructura de bytes en disco) — pendiente de fase técnica de implementación


