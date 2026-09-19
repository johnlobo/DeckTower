# DeckTower — Sistema de pociones (design spec)

Estado: aprobado en brainstorming (2026-09-19), pendiente de plan de implementación.

## Contexto

`design/potions.md` ya tiene un catálogo borrador de 8 pociones, marcado
"pendiente de revisión". `DESIGN.md`/`TECH.md` mencionan pociones como
sistema pendiente en varios sitios (mercado, recompensas, inventario de
run, banking de banco 3). Este documento cierra las decisiones de diseño
que faltaban y define la arquitectura concreta.

## Catálogo (8 pociones, ya en design/potions.md)

| id | Nombre | Efecto | Uso |
|---|---|---|---|
| 0 | Tónico Rojo | Cura 8 vida | Combate |
| 1 | Frasco de Fuerza | +2 Fuerza este combate | Combate |
| 2 | Frasco de Firmeza | +2 Destreza este combate | Combate |
| 3 | Elixir de Furia | +2 energía este turno | Combate |
| 4 | Extracto Venenoso | 6 Veneno al objetivo | Combate |
| 5 | Aliento de Niebla | Roba 3 cartas | Combate |
| 6 | Bálsamo de Piedra | +12 bloqueo | Combate |
| 7 | Cantimplora | Cura 15 vida | Fuera de combate (solo mapa/resto de nodos, no combate) |

Precio de mercado: **25 oro fijo**, todas.

## Decisiones cerradas en brainstorming

- **Motor**: reutilizar `sys/bytecode.s` tal cual (mismo intérprete que las
  cartas). Añadir un opcode nuevo, `OP_HEAL` (`.db OP_HEAL, value` — self
  += value, tope en `pc_max_life`), necesario para Tónico Rojo/Cantimplora
  — es el único efecto del catálogo que el intérprete no cubre hoy. Todo
  lo demás (daño, bloqueo, veneno, robar cartas, energía, fuerza,
  destreza) ya son opcodes existentes.
- **Inventario**: 3 slots. `run_potions[3]` (ids, 0xFF = vacío) +
  `run_potion_count` en `game/run.s`, mismo patrón que `run_deck`.
  `game_run_init_new` los vacía junto al mazo.
- **Arte**: `assets/sprites/potions.png`, 8 frames de **12x16px** (6 bytes
  ancho, mode 0) cada uno, mismo layout horizontal que otras hojas de
  sprites del proyecto. Salida `c` (array C residente, ~768B, no necesita
  banking — comparado con `topbar_icons.png`). Placeholder de 8 colores
  sólidos ya probado en combate (tamaño/posición confirmados en spike
  visual) — sustituir por el arte real cuando esté disponible en
  `assets/sprites/potions.png` (mismo nombre y dimensiones), sin más
  cambios de código.
- **UI combate**: 3 iconos fijos bajo el topbar (`POTION_SLOT_Y=20`,
  slots en `POTION_SLOT_X0/X1/X2` — bytes 2/10/18, spike ya implementado
  en `game/ui.s`'s `game_draw_potion_slots_placeholder`). Tecla dedicada
  (`P`) cicla el foco mano↔fila de pociones; con foco en pociones,
  Izq/Der mueve el cursor entre los 3 slots, Espacio usa la poción
  seleccionada (si el bytecode necesita objetivo — solo Extracto
  Venenoso — reutiliza el sistema de apuntado ya existente,
  `combat_targeting`/`game_combat_draw_target_arrow`, misma lógica de
  single-target que usan las cartas vía
  `gc_selected_card_is_single_target`).
- **UI fuera de combate**: tecla `I` en mapa, descanso, mercado, evento y
  cofre (NO en combate, que tiene su propia fila de iconos) abre un
  overlay modal — mismo patrón que `sys/messages.s` (guarda el fondo
  antes de dibujar la caja, lo restaura al cerrar), no un cambio de
  `_app_state`/nodo. Muestra los 3 slots con nombre; Izq/Der mueve,
  Espacio usa SOLO si la poción está marcada "fuera de combate"
  (Cantimplora) — para las demás, Espacio no hace nada o muestra "SOLO EN
  COMBATE" (a decidir en implementación, no bloqueante). Esc cierra sin
  gastar nada.
- **Mercado**: 5ª oferta en la fila de cartas de `MARKET_STATE_BROWSE`
  (una poción aleatoria del catálogo, mismo flujo de compra por Space que
  las cartas). Precio fijo 25. Si el inventario está lleno al intentar
  comprar, falla con un mensaje "INVENTORY FULL" (mismo patrón que "NOT
  ENOUGH GOLD" ya existente en `market.s`). **Nota de implementación**:
  la fila de 4 cartas ya ocupa casi todo el ancho de pantalla
  (`MARKET_CARD_SPACING=18`, `X0=9`) — encajar una 5ª columna requiere
  reajuste de espaciado/pixel-fitting iterativo con capturas, igual que
  cualquier otro ajuste de layout de este proyecto. No resuelto en este
  spec a propósito.
- **Recompensa**: después de ganar un combate, tira un dado de drop —
  **25% combate normal, 50% élite, 100% jefe**. Si acierta Y hay hueco en
  el inventario, añade una 3ª opción de recompensa (poción concreta,
  aleatoria del catálogo) junto a las 2 cartas y el SKIP existentes. Si
  el inventario está lleno, el drop se pierde silenciosamente — no
  bloquea avanzar, no se ofrece nada en su lugar.

## Ficheros a tocar (para el plan de implementación)

- `game/potions_data.s`/`.h.s` — **nuevo**. Catálogo estático (8 entradas:
  bytecode, coste=25, flag "usable fuera de combate"), mismo patrón que
  `cards_data.s`.
- `sys/bytecode.s`/`.h.s` — nuevo opcode `OP_HEAL`.
- `game/run.s`/`.h.s` — `run_potions[3]`, `run_potion_count`, helpers
  add/remove (mismo patrón que `run_deck`), reset en
  `game_run_init_new`.
- `game/ui.s` — la fila de 3 iconos ya existe como spike
  (`game_draw_potion_slots_placeholder`, `POTION_SLOT_*`); promocionar a
  la versión real (lee `run_potions`, hueco vacío si no hay poción) y
  cablear el ciclo de foco + uso.
- `game/combat.s` — foco mano↔pociones, uso con apuntado reutilizado.
- `game/inventory.s`/`.h.s` — **nuevo**. Overlay modal, tecla `I`
  cableada desde `map.s`/`rest.s`/`market.s`/`event.s`/`chest.s`.
- `game/market.s`/`.h.s` — 5ª oferta, mensaje de inventario lleno.
- `game/reward.s`/`.h.s` — 3ª opción condicional, roll de drop.
- `assets/sprites/potions.png` — placeholder ya creado (8x12x16px,
  colores sólidos); sustituir por arte real cuando esté disponible en la
  misma ruta y dimensiones.
- `cfg/image_conversion.mk` — línea `CONVERT` ya añadida para
  `potions.png`.

## Autorreview

- Sin placeholders "TBD" pendientes salvo el aviso explícito de
  pixel-fitting del mercado (marcado como trabajo de implementación, no
  ambigüedad de diseño).
- Consistente con las decisiones ya tomadas en `design/potions.md` (no
  contradice nada, solo resuelve lo que estaba marcado "pendiente").
- Alcance: un solo subsistema coherente, no necesita descomponerse en
  sub-specs.
