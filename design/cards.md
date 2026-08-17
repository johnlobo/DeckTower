# DeckTower — Catálogo de cartas (borrador)

Pool total objetivo: ~40-50 cartas. Coste con 3 energía/turno, mano 5 cartas. Estados: Veneno, Debilidad, Vulnerable, Fuerza, Destreza (ver DESIGN.md).

Estado: **borrador, pendiente de revisión**.

Los nombres en pantalla (in-game UI) están en inglés — ver columna "Inglés". Los 10 primeros (mazo inicial + primeros de comunes) ya están implementados en `game/combat.s` (`gc_card_desc`/`gc_card_bytecode`, ids 0-9).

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

## Comunes (coste bajo, efecto directo) — 18 cartas

| Nombre | Inglés | Tipo | Coste | Efecto |
|---|---|---|---|---|
| Corte Veloz | Swift Cut | Ataque | 0 | 3 daño. Exhaust |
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
| Hurto Veloz | Swift Theft | Habilidad | 0 | Robar 2 cartas. Exhaust |
| Impulso | Impulse | Habilidad | 1 | +1 energía este turno |
| Blindaje | Armor Up | Habilidad | 2 | 12 bloqueo |
| Tajo Preciso | Precise Slash | Ataque | 2 | 9 daño. Si el enemigo tiene Vulnerable, +50% daño |
| Ofrenda | Offering | Habilidad | 1 | Pierde 3 vida, roba 3 cartas |
| Ráfaga | Flurry | Ataque | 2 | 4 daño x3 |
| Coraza de Púas | Spiked Armor | Habilidad | 1 | 6 bloqueo. Devuelve 3 daño si te golpean este turno |

---

## Poco comunes — 15 cartas

| Nombre | Inglés | Tipo | Coste | Efecto |
|---|---|---|---|---|
| Mandoble | Greatsword | Ataque | 2 | 16 daño |
| Cólera | Wrath | Poder | 1 | +1 Fuerza al final de cada turno |
| Coraza Pétrea | Stone Armor | Poder | 1 | +1 Destreza al final de cada turno |
| Vaho Ponzoñoso | Venomous Mist | Ataque | 2 | Aplica 6 Veneno a todos los enemigos |
| Réplica | Riposte | Habilidad | 1 | 7 bloqueo. Si bloqueas todo el daño este turno, +3 Fuerza |
| Sentencia | Judgment | Ataque | 3 | 20 daño. Exhaust |
| Pacto Sangriento | Blood Pact | Poder | 2 | Al inicio de tu turno, pierde 2 vida y roba 1 carta extra |
| Muralla | Rampart | Poder | 2 | +5 bloqueo al inicio de cada turno |
| Arrebato | Outburst | Ataque | 1 | 5 daño |
| Quebranto General | Mass Weaken | Habilidad | 2 | Aplica 3 Debilidad a todos los enemigos |
| Mordisco | Bite | Ataque | 2 | 8 daño, cura vida igual al daño infligido |
| Vendaval de Hierro | Iron Gale | Ataque | 3 | 6 daño x3, aleatorio entre enemigos |
| Chispa Extra | Extra Spark | Habilidad | 0 | +2 energía este turno. Exhaust |
| Bloqueo Absoluto | Absolute Block | Habilidad | 2 | 15 bloqueo. Exhaust |
| Pericia | Expertise | Poder | 2 | Las cartas de Ataque cuestan 1 menos (mínimo 0) este combate |

---

## Raras — 7 cartas

| Nombre | Inglés | Tipo | Coste | Efecto |
|---|---|---|---|---|
| Puño Colosal | Colossal Fist | Ataque | 3 | 30 daño |
| Resiliencia | Resilience | Poder | 3 | Al llegar a 0 bloqueo, ganas 5 bloqueo (una vez por turno) |
| Epidemia | Epidemic | Ataque | 2 | Aplica 10 Veneno. Exhaust |
| Furioso | Furious | Poder | 2 | +3 Fuerza, pero recibes 1 daño al inicio de cada turno |
| Templanza | Temperance | Poder | 1 | Inmune a Debilidad y Vulnerable el resto del combate |
| Onda de Poder | Power Wave | Ataque | 3 | 15 daño a todos los enemigos. Exhaust |
| Piel Endurecida | Hardened Skin | Poder | 3 | El bloqueo ya no se resetea al inicio de turno este combate |

---

## Resumen de cantidades

- Mazo inicial: 8
- Comunes: 18
- Poco comunes: 15
- Raras: 7
- **Total pool adquirible: 40** (+ mazo inicial 8, no forma parte del pool de recompensas)

## Pendiente de revisión

- Balanceo de números (daño/bloqueo/coste) — valores orientativos, ajustar en playtesting
- ¿Cartas de maldición van en este catálogo o en `curses.md` aparte? → van en `curses.md` (no adquiribles vía recompensa normal)
- Resuelto: "Arrebato" (antes Frenesí) simplificada a ataque normal (5 daño). Dos cartas de rareza rara con mecánica de estado extra eliminadas por complejidad en Z80 — hueco libre en Raras si se quiere añadir sustituto más adelante
- Resuelto: todos los nombres revisados para no coincidir literalmente con cartas de Slay the Spire
- Resuelto: nombres en inglés añadidos (columna "Inglés") — el juego muestra el inglés en pantalla, el catálogo de diseño conserva el español como referencia
