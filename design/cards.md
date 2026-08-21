# DeckTower — Catálogo de cartas (borrador)

Pool total objetivo: **25 cartas** (mazo inicial de 8 no cuenta, no es adquirible). Coste con 3 energía/turno, mano 5 cartas. Estados: Veneno, Debilidad, Vulnerable, Fuerza, Destreza (ver DESIGN.md).

Estado: **aprobado — recorte de 40→25 cerrado**. Motivo del recorte: el motor de efectos (`sys/bytecode.s`) solo ejecuta una secuencia lineal de operaciones en el momento de jugar la carta — no hay ganchos para efectos persistentes ("al inicio de cada turno", "al recibir daño", etc.) ni objetivo aleatorio entre varios enemigos. Todas las cartas tipo Poder, reactivas o de objetivo aleatorio del borrador original (40 cartas) se descartaron por esto, no por espacio — ampliarían el alcance del engine antes de poder implementarse. Las 25 restantes usan únicamente OPs ya soportadas por `sys/bytecode.s` (`OP_DAMAGE(_ALL)`, `OP_BLOCK`, `OP_APPLY_STATUS(_ALL/_SELF)`, `OP_DRAW`, `OP_GAIN_ENERGY`, `OP_LOSE_LIFE`, `OP_HEAL_SELF_BY_DAMAGE`, `OP_DAMAGE_REPEAT`, `OP_DAMAGE_IF_STATUS`, `OP_EXHAUST`) — `OP_DAMAGE_ALL`/`OP_APPLY_STATUS_ALL` necesitan el mismo caso especial multi-objetivo que ya tiene Guadañazo (`game_combat_play_selected`'s `gcps_target_all`), pendiente de extender para Vaho Ponzoñoso/Quebranto General.

Los nombres en pantalla (in-game UI) están en inglés — ver columna "Inglés". Los 10 primeros (mazo inicial + primeros de comunes) ya están implementados en `game/combat.s` (`gc_card_desc`/`gc_card_bytecode`, ids 0-9) — TEMPORAL, se migra a `game/cards_data.s` cuando ese módulo se construya con el catálogo completo de 25.

---

## Mazo inicial (8 cartas)

| Nombre | Inglés | Tipo | Coste | Efecto |
|---|---|---|---|---|
| Tajo | Slash | Ataque | 1 | 6 daño |
| Tajo | Slash | Ataque | 1 | 6 daño |
| Tajo | Slash | Ataque | 1 | 6 daño |
| Tajo | Slash | Ataque | 1 | 6 daño |
| Resguardo | Guard | Habilidad | 1 | 5 bloqueo |
| Resguardo | Guard | Habilidad | 1 | 5 bloqueo |
| Resguardo | Guard | Habilidad | 1 | 5 bloqueo |
| Arremetida | Charge | Ataque | 2 | 8 daño, aplica 2 Vulnerable |

---

## Comunes — 14 cartas

| Nombre | Inglés | Tipo | Coste | Efecto |
|---|---|---|---|---|
| Tajo Veloz | Swift Cut | Ataque | 0 | 3 daño. Exhaust |
| Golpe Gemelo | Twin Strike | Ataque | 1 | 4 daño x2 |
| Lanzada | Thrust | Ataque | 2 | 10 daño |
| Guadañazo | Scythe | Ataque | 1 | 5 daño a todos los enemigos |
| Bastión | Bastion | Habilidad | 1 | 8 bloqueo |
| Contención | Brace | Habilidad | 0 | 3 bloqueo. Robar 1 carta |
| Alarido | War Cry | Habilidad | 1 | +2 Fuerza este combate |
| Enfoque | Focus | Habilidad | 1 | +2 Destreza este combate |
| Toque Ponzoñoso | Venomous Touch | Ataque | 1 | 2 daño, aplica 3 Veneno |
| Mofa | Taunt | Habilidad | 1 | Aplica 2 Debilidad al enemigo |
| Exponer | Expose | Habilidad | 1 | Aplica 2 Vulnerable al enemigo |
| Blindaje | Armor Up | Habilidad | 2 | 12 bloqueo |
| Tajo Preciso | Precise Slash | Ataque | 2 | 9 daño. Si el enemigo tiene Vulnerable, +50% daño |
| Ráfaga | Flurry | Ataque | 2 | 4 daño x3 |

---

## Poco comunes — 8 cartas

| Nombre | Inglés | Tipo | Coste | Efecto |
|---|---|---|---|---|
| Mandoble | Greatsword | Ataque | 2 | 16 daño |
| Vaho Ponzoñoso | Venomous Mist | Ataque | 2 | Aplica 6 Veneno a todos los enemigos |
| Sentencia | Judgment | Ataque | 3 | 20 daño. Exhaust |
| Quebranto General | Mass Weaken | Habilidad | 2 | Aplica 3 Debilidad a todos los enemigos |
| Mordisco | Bite | Ataque | 2 | 8 daño, cura vida igual al daño infligido |
| Bloqueo Absoluto | Absolute Block | Habilidad | 2 | 15 bloqueo. Exhaust |
| Hurto Veloz | Swift Theft | Habilidad | 0 | Robar 2 cartas. Exhaust |
| Ofrenda | Offering | Habilidad | 1 | Pierde 3 vida, roba 3 cartas |

---

## Raras — 3 cartas

| Nombre | Inglés | Tipo | Coste | Efecto |
|---|---|---|---|---|
| Puño Colosal | Colossal Fist | Ataque | 3 | 30 daño |
| Epidemia | Epidemic | Ataque | 2 | Aplica 10 Veneno. Exhaust |
| Onda de Poder | Power Wave | Ataque | 3 | 15 daño a todos los enemigos. Exhaust |

---

## Resumen de cantidades

- Mazo inicial: 8 (no forma parte del pool de recompensas)
- Comunes: 14
- Poco comunes: 8
- Raras: 3
- **Total pool adquirible: 25**

## Descartadas en el recorte 40→25 (referencia, no implementar sin ampliar el engine)

Todas por requerir efectos persistentes (Poder: "al inicio de turno", "mientras dure el combate"), reactivos ("si te golpean este turno") u objetivo aleatorio entre enemigos — ninguno soportado por `sys/bytecode.s` hoy:

- **Comunes descartadas**: Impulso (+1 energía este turno — nicho/explotable), Coraza de Púas (reactiva: devuelve daño al ser golpeado)
- **Poco comunes descartadas**: Cólera, Coraza Pétrea, Pacto Sangriento, Muralla, Pericia (todas Poder), Réplica (reactiva), Arrebato (redundante con Tajo/Lanzada), Vendaval de Hierro (objetivo aleatorio), Chispa Extra (energía, nicho)
- **Raras descartadas**: Resiliencia, Furioso, Templanza, Piel Endurecida (todas Poder)

Si más adelante se añade un sistema de Poderes/hooks de turno a `sys/bytecode.s`, estas son las primeras candidatas a reincorporar.

## Pendiente de revisión

- Balanceo de números (daño/bloqueo/coste) — valores orientativos, ajustar en playtesting
- ¿Cartas de maldición van en este catálogo o en `curses.md` aparte? → van en `curses.md` (no adquiribles vía recompensa normal)
- Resuelto: todos los nombres revisados para no coincidir literalmente con cartas de Slay the Spire
- Resuelto: nombres en inglés añadidos (columna "Inglés") — el juego muestra el inglés en pantalla, el catálogo de diseño conserva el español como referencia
- Resuelto: recorte 40→25 cerrado, ver sección de descartadas arriba
