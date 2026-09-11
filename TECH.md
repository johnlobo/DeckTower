# DeckTower — Documento Técnico

Arquitectura de implementación. Complementa `DESIGN.md` (qué hace el juego) con cómo se construye. Base: CPCtelera + convenciones de `model01` (ver `/config/workspace/model01/CLAUDE.md`), 128K con banking.

Estado: **en definición**.

---

## Decisiones tomadas

### Frontera de capas (heredada de model01)
- `src/sys/` — sistemas reusables: array genérico, entidades, render, input, mensajes, texto, memoria/banking, **intérprete de bytecode de cartas**, **intérprete de bytecode de IA enemiga** (`sys/beh.s`, tal cual model01).
- `src/game/` — contenido y reglas de DeckTower: catálogos de cartas/enemigos/reliquias/pociones/maldiciones/eventos, generación de mapa, pantallas de mercado/cofre/enigma, flujo de run.
- `sys` no importa `game`, igual que en model01. Se añaden solo los sistemas de model01 que hagan falta, incrementalmente.

### Motor de efectos de carta — implementado (`src/sys/bytecode.s`/`.h.s`)
- Intérprete bytecode genérico, mismo espíritu que `sys/beh.s` pero con opcodes propios de combate en vez de movimiento. `sys_bytecode_run` recibe `HL`=bytecode, `IX`=self, `IY`=target y ejecuta hasta `OP_END` o un presupuesto de seguridad (`SYS_BYTECODE_MAX_OPS`, igual que el límite por-tick de `sys/beh.s`).
- **Un solo intérprete sirve para cartas y turnos de enemigo**: el jugador y cada enemigo en combate comparten el mismo prefijo de struct (`cbt`: life/max_life/block/status_poison/status_weak/status_vuln/status_str/status_dex), así que el intérprete lee/escribe por `IX`/`IY` sin saber si apunta al jugador o a un enemigo. Los campos propios de cada lado (energía del jugador, id/turno del enemigo) van justo después del prefijo común y solo los tocan opcodes que por construcción solo aparecen en un lado (`OP_DRAW`/`OP_GAIN_ENERGY` solo en cartas).
- **Sin bloques/anidamiento genérico.** El diseño original contemplaba `OP_REPEAT`/`OP_IF_TARGET_HAS_STATUS` envolviendo un opcode arbitrario siguiente, pero eso exige poder "saltarse" un opcode sin ejecutarlo — y para eso hace falta conocer su longitud en tiempo de ejecución (variable según opcode). Como en la práctica **todo el catálogo de `design/cards.md` solo repite o condiciona un `OP_DAMAGE`** (Golpe Gemelo, Ráfaga, Tajo Preciso...), se sustituyó por dos opcodes dedicados sin ese problema: `OP_DAMAGE_REPEAT` y `OP_DAMAGE_IF_STATUS`. Simplifica el intérprete y cubre el catálogo real; si en el futuro hiciera falta condicionar/repetir algo que no sea daño, se añade el opcode dedicado equivalente en vez de generalizar de más.

| Opcode | Operandos | Efecto |
|---|---|---|
| `OP_DAMAGE` | valor | Daño al objetivo (aplica Fuerza propia, Debilidad/Vulnerable del objetivo, mitiga con su bloqueo) |
| `OP_DAMAGE_ALL` | valor | **TODO**: de momento actúa como `OP_DAMAGE` (single-target) — pendiente de que exista el array de hasta 3 enemigos en `game/combat.s` |
| `OP_BLOCK` | valor | Gana bloqueo (self, aplica Destreza) |
| `OP_APPLY_STATUS` | tipo, valor | Aplica estado a objetivo, saturando en 255 |
| `OP_APPLY_STATUS_ALL` | tipo, valor | **TODO**: mismo stub single-target que `OP_DAMAGE_ALL` |
| `OP_APPLY_STATUS_SELF` | tipo, valor | Aplica estado al jugador |
| `OP_DRAW` | n | Acumula en `sys_bytecode_pending_draw` — **TODO**: `game/combat.s` aún no existe para consumirlo contra el array de mazo/mano |
| `OP_GAIN_ENERGY` | n | +n energía (campo `PC_ENERGY_OFFSET` del struct del jugador) |
| `OP_LOSE_LIFE` | n | Pierde n vida (self, ignora bloqueo) |
| `OP_HEAL_SELF_BY_DAMAGE` | — | Cura vida (self) igual al último daño infligido, tope `max_life` |
| `OP_DAMAGE_REPEAT` | valor, n | `n` impactos de daño independientes (Golpe Gemelo, Ráfaga...) |
| `OP_DAMAGE_IF_STATUS` | valor, tipo | Daño extra solo si el objetivo ya tiene ese estado (Tajo Preciso) |
| `OP_EXHAUST` | — | Marca `sys_bytecode_exhaust=1` |
| `OP_END` | — | Fin de la secuencia |

- Las cartas Poder (`Cólera`, `Muralla`, `Pacto Sangriento`...) registran su efecto como **hook persistente** de combate, no se ejecutan con el intérprete de golpe — necesitan tabla de "poderes activos este combate" aparte (ver Estado de combate, pendiente).
- 3 puntos de enganche fijos en el bucle de combate: **inicio de turno jugador**, **fin de turno jugador**, **al recibir daño el jugador** (necesario para `Réplica` y `Coraza de Púas`). Sin más puntos que estos tres — cualquier carta nueva debe encajar en uno de ellos. Pendiente de implementar en `game/combat.s`.

### Datos de mapa — implementado (`src/game/map.s`/`.h.s`)
- **Corrección sobre el borrador inicial**: la referencia original a `DefineRoomConnections`/`room_connections` de model01 era un error — esa tabla es para transiciones norte/sur/este/oeste entre mapas físicos completos de un plataformas (una habitación = un mapa entero), no un grafo de nodos ramificado. La referencia real (encontrada durante implementación) es **`src/man/map.s` de DeckHero**, que ya implementa justo esto: grid de celdas + tabla de conexiones por bitmask + resaltado de candidatos. Se adaptó ese patrón.
- Grid `game_map_grid[MAP_STEPS*MAP_BRANCHES]`: `MAP_STEPS=6` columnas de progresión, `MAP_BRANCHES=4` caminos paralelos por columna. El último paso es un único nodo jefe (branch 0). Tipo de nodo generado en runtime (`game_map_generate_type`), no cargado de disco.
- Conexiones `game_map_conn[(MAP_STEPS-1)*MAP_BRANCHES]`: bitmask de qué branches del siguiente paso conecta cada nodo — mismo esquema de bits que DeckHero.
- **Simplificaciones documentadas** (ver cabecera de `map.h.s`): siempre 4 nodos iniciales activos (no 3-4 variable, evita nodos huérfanos sin tocar lógica de validación); conexiones siempre 1-a-1 rectas por ahora (sin la rama extra diagonal opcional, queda como TODO tras verificar en emulador); "mercado/cofre no consecutivos" aproximado por índice de branch, no por historial real de camino recorrido.
- Arte: sprites `nodes.png`/`pipes.png` de DeckHero, reusados (`cfg/image_conversion.mk`) — `pipes.png` estaba generado en el pipeline de DeckHero pero sin usar en ningún sitio.
- Conectores visuales: placeholder MVP (un único sprite de pipe cerca de cada nodo con conexión saliente, sin distinguir ángulo recto/curva todavía — `game_map_render_connectors` en `map.s` documenta el TODO).
- Pendiente: el generador de tipos aún no se guarda en el save (bloqueado por que `game/combat.s` y el sistema de save no existen todavía).

### Memoria / banking (128K) — análisis detallado (brainstorming 2026-08-20)

Sigue el modelo de `sys/mem.s` de model01: código y lógica en RAM normal, contenido masivo en bancos extra. `sys/mem.s`/`.h.s` ya están implementados (`sys_mem_bank_in/out`, `sys_mem_copy_from_bank/to_bank`, detección de 128K) — **no se usan en ningún sitio del código todavía**. Esta sección documenta el análisis hecho para empezar a usarlos, con datos reales medidos del `.map` del linker (build limpio, 2026-08-20).

**Estado medido post-fase-2 (build actual, V.216, `obj/DeckTower.map`)**: `_CODE` 17000 B (0x0300–0x4567, salida 0x4568) + `_DATA` 2462 B + `_CODE_BOOT` (pendiente, trasteado en `&4568`+), highest address 0x5156. Espacio libre residual `&5157–&A6FF` (~11.5 KB antes del bloque AMSDOS). **Mejora fase 1+2 acumulada**: `_CODE` 29977 → 17000 B (−12977 B, ~12.7 KB de código liberado del binario residente); cards/enemies/nodes/player/icons art enviados a bancos 0–1 (solo esos dos tienen contenido hoy; 2–3 siguen libres) vía loader de arranque, copiados a buffers temporales (per-frame para cartas, per-combate para enemigos) según sea necesario. Resident assets deliberados (font_chars_0, small_numbers, topbar_icons, arrow, g_palette0, ~1187 B) se mantienen en RAM normal — usados por todas las pantallas, no vale bankearlos.

**Overhead de bankeo**: `_CODE` 29977 B → 17000 B (−12977 B liberado). El salto no llega a encajar **completamente bajo 0x4000** — el código termina en 0x4568 (0x4000 + 0x568 = 0x4000 + 1384 decimal), ~1.35 KB en la región de ventana de banking. Esto es seguro — el mecanismo de `sys_mem_copy_from_bank` es compatible con código en `&4000–&7FFF` (stub de 19 bytes en `&0200` fuera de la ventana lo maneja sin reubicar el código). Un futuro "Fase 4" de superposición de código (overlay para pantallas de combate/mercado/cofre) sí requeriría mover esos ~1.35 KB adicionales, ya sea recortando más o aceptando que el slot de overlay comienza en 0x4568 en vez de 0x4000.

**Contenido bankéado** (V.212+, Tasks 5–10, estado final verificado contra `sl_payload_table` y los `*_BANK_OFF` en `ui.h.s`/`map.h.s`/`combat.h.s`): `cards` (9744 B, offset `0x0000`) + `player` (640 B, offset `0x2800` — no 1280 B como estimaba el plan original: solo 1 de los 2 frames de player se usa) + `icons`/`small_icons` (560 B, offset `0x2C00`) en **banco 0** (10944 B total, libre desde `0x2E30`); `enemies` (8000 B, offset `0x0000`) + `nodes` (576 B, offset `0x2000`) en **banco 1** (8576 B total, libre desde `0x2260`); bancos 2–3 completamente libres, reservados para mercado/cofre/evento/descanso y música (no implementados aún). `arrow` (y `font_chars_0`/`small_numbers`/`topbar_icons`/`g_palette0`) **no** están bankeados — siguen residentes en `_CODE`/`_DATA`. `pipes` se eliminó por completo (Task 8) — no está bankeado ni residente, los conectores del mapa se dibujan como cajas. Sembrado por `src/sys/loader.s` desde DSK al arranque (antes de desactivar firmware). `gc_draw_card` en `src/game/ui.s` copia frame requerido a `_card_buf` (0xB4E0) vía `sys_mem_copy_from_bank` antes de cada blit; `game_combat_init`/combat.s preparan `_player_buf` (0xB630), `_nodes_buf` (0xB770) y `_icons_buf` (0xB7B8) de la misma forma — cadena completa: `_scratch` 0xAC00 → `_enemy_buf` 0xB120 → `_card_buf` 0xB4E0 → `_player_buf` 0xB630 → `_nodes_buf` 0xB770 → `_icons_buf` 0xB7B8, termina en 0xB7E0.

> **Nota histórica**: cifra vieja de `&80FA` / cards 9184 / enemies 8000 de agosto 2026 ya no aplica. El plan de `docs/superpowers/plans/decktower-nos-estamos-quedando-cozy-island.md` sacó los assets a bancos vía loader de arranque + `sys_mem_copy_from_bank` a buffers residentes (NO ejecutar código desde el banco) — implementado Tasks 5–10 (`src/sys/loader.s` + per-screen setup), Task 6 documenta resultados iniciales. `_CODE_BOOT` no está fijado en `&4000` — sdld lo pone tras `_DATA`; el `BOOTCODELOC := 0x4000` que había en `cfg/build_config.mk` estaba muerto y se ha eliminado.

#### Mapa de memoria (dirección física, no banking)

| Rango | Tamaño | Contenido |
|---|---|---|
| `&0000-&003F` | 64 B | Vectores RST (`&0038` = entrada IM1) |
| `&0040-&00FF` | 192 B | RAM baja libre |
| `&0100-&01FF` | 256 B | `transparency_table` |
| `&0200-&0214` | 21 B | Stub de banking (19 B) + bytes de detección |
| `&0215-&02FF` | 235 B | RAM baja libre |
| `&0300-…` | — | `_CODE`/`_DATA`/`_CODE_BOOT` (lógica + sprites, sin repartir hoy) |
| `&4000-&7FFF` | 16384 B | **Ventana de banking** — muestra RAM normal (config `&C0`) o uno de los 4 bancos extra (config `&C4`-`&C7`) según el puerto `&7F00`. Nuestro código HOY vive parcialmente aquí — es SEGURO, no hace falta moverlo (ver mecanismo abajo). |
| `&8000-&A6FF` | ~10.5 KB | Libre siempre — no hay double buffer (confirmado, `render.s` no usa `SYS_MEM_BACK_BUFFER`, el comentario de `mem.h.s` que la marca "reserved back buffer" está obsoleto). |
| `&A700-&BFFF` | ~5.5 KB | Libre en ejecución, **pero bloqueada en tiempo de carga** por los buffers del firmware/AMSDOS mientras el loader estándar deposita el `.bin` — solo se recupera con loader propio (no prioritario, ver más abajo). |
| `&C000-&FFFF` | 16384 B | Front buffer / pantalla — única copia visible, no hay back buffer. |

#### Mecanismo de banking (cómo funciona `sys_mem_copy_from_bank`/`to_bank`)

El Z80 solo direcciona 64K a la vez. Los 64K extra (4 bancos de 16K) se acceden remapeando la ventana `&4000-&7FFF` mediante el puerto `&7F00`: `out (&7F00), &C4..&C7` hace que esa ventana muestre el banco 0-3 en vez de RAM normal; `&C0` la restaura. La RAM normal que había ahí no se destruye, solo queda invisible mientras el banco está mapeado.

El código que ejecuta el `OUT` no puede vivir dentro de la ventana (desaparecería a mitad de ejecución) — por eso hay un stub de 19 bytes fijo en `&0200` (fuera de la ventana, no se mueve nunca). `sys_mem_copy_from_bank`/`to_bank` son **seguras de llamar desde cualquier lado, incluso desde código en `&4000-&7FFF`**, porque delegan todo al stub — nuestro código de juego NO necesita reubicarse para usar banking.

Secuencia de una copia (`sys_mem_copy_from_bank`): caller pone `A`=banco, `HL`=dirección origen (dentro de `&4000-&7FFF` — es el offset DENTRO del banco elegido al sembrarlo), `DE`=destino en RAM normal (debe estar FUERA de `&4000-&7FFF`), `BC`=bytes → llama al stub → stub hace `DI` → `OUT` (banco entra) → `LDIR` (copia) → `OUT` (banco sale, RAM normal vuelve) → `EI` → `RET`. Solo un banco visible a la vez — las copias ya hechas a RAM normal quedan intactas sin importar qué banco esté mapeado después.

**Restricción simétrica en `sys_mem_copy_to_bank`** (sembrar el banco): `HL` (origen, en RAM normal) tampoco puede estar dentro de `&4000-&7FFF` — mismo motivo. Esto importa para el paso de carga inicial (ver más abajo).

#### Reparto de contenido por banco (estado final implementado, Tasks 5–10, verificado contra el código)

Working-set de combate (peor caso, un nivel activo) = cards (9744, fijo todo el run, cualquier carta del mazo puede salir) + player (640, solo 1 de 2 frames) + **enemigos del nivel activo únicamente** (2560 = 8 × 320 B/frame, offset `nivel × 2560` dentro del mismo blob de 8000 B que ya contiene los 25) + icons (560) + HUD compartido (font 864 + small_numbers 100) = **14468 B**, cabe en un banco de 16384 B con margen. (`arrow`, 119 B, no está bankeado — es residente, ver abajo.)

| Banco | Contenido | Uso | Libre |
|---|---|---|---|
| 0 | cards.bin (9744, offset `0x0000`) + player.bin (640, offset `0x2800`) + small_icons.bin (560, offset `0x2C00`) | 10944 B | 5440 B (desde `0x2E30`) |
| 1 | enemies.bin completo, 25 frames por offset fijo `nivel×2560` (8000, offset `0x0000`) + nodes.bin (576, offset `0x2000`) | 8576 B | 7808 B (desde `0x2260`) |
| 2 | libre — mercado/cofre/evento/descanso (arte aún sin dibujar) | 0 B | 16384 B |
| 3 | libre — fondos de pantalla (tiles, no bitmap completo — ver abajo), relics/potions/curses/events (texto) | 0 B | 16384 B |

`pipes.png` se eliminó por completo (Task 8, no bankeado ni residente — los conectores del mapa se dibujan como cajas, no con sprite). `font_chars_0`/`small_numbers`/`topbar_icons`/`arrow`/`g_palette0` (~1187 B) quedan siempre residentes en RAM normal (`_CODE`/`_DATA`), se usan en todas las pantallas — no vale la pena bankearlos. `small_icons` en cambio **sí está bankeado** (banco 0, Task 10) — no es residente.

#### Fondos y HUD extra

- Sin double buffer: un fondo no necesita copia residente en RAM normal — se descomprime/copia **una sola vez, directo a `&C000`** al entrar a la pantalla (destino fuera de la ventana, sin restricción). El framebuffer visible ES la única copia que hace falta.
- Consecuencia: cualquier redibujo parcial de HUD sobre un fondo (vida/bloqueo/energía cambiando cada turno) tiene que repintar el fondo debajo del parche antes del valor nuevo, no un rectángulo de color plano — pendiente para cuando se implementen fondos reales.
- **Tiles en vez de bitmap completo**: motor de tiles de CPCtelera (`cpct_etm_*`, ya usado en `model01/src/sys/map.s`) mide **221 B de código** (medido en el `.map` de `model01`) — despreciable. El ahorro real está en el dato: un tileset compartido (~30-40 piezas de 8×8, ~32 B c/u ≈ 1300 B) + un array de índices por pantalla (~240 B c/u) reemplaza un bitmap de 16000 B por pantalla. 6 pantallas de fondo con tileset compartido ≈ 2961 B totales, contra 96000 B en bitmap. Trade-off: arte limitado a piezas repetibles alineadas a grid (bien para HUD/paneles/mazmorra genérica, mal para ilustración única), dibujo más lento que un blit (sin importancia, se pinta una vez por pantalla).
- HUD chico nuevo (iconos/paneles, no fondo completo): directo a `&8000-&A6FF`, residente fijo, sin banking.

#### Techo de la carga inicial y compresión

Sembrar los bancos exige que el dato crudo, en el momento de la carga, esté en direcciones fuera de `&4000-&7FFF` (misma restricción de `HL` que arriba) — el `.bin` se carga de una sola pasada por el mecanismo estándar (AMSDOS/DSK), así que **todo el contenido a sembrar tiene que caber a la vez** en el espacio de staging disponible (~`&0100`-`&A6FF` menos el código base, ≈32-40 KB). Esto es un techo real: sin loader propio, no se puede meter en una sola carga más contenido total del que entra en ese presupuesto — pasa a ser el límite de cuánto juego se puede construir, no el tamaño de cada banco individual.

Hoy no es un problema (contenido a bankear ≈20 KB de sprites + catálogos, hay ~9.5 KB de margen antes de `&A6FF`). Progresión recomendada si crece (Nivel 2/3 completo, mercado/cofre/evento, fondos):
1. **Repartir sin comprimir** (plan de arriba) — gratis, ya alcanza hoy.
2. **Comprimir el `.bin` cargado, descomprimir al sembrar** (ZX7B vía `cfg/compression.mk`, ya integrado en el engine, sin usar todavía) — reduce lo que ocupa DENTRO del `.bin`, no lo que hace falta en RAM al usarlo. Descomprimir **directo al offset del banco** (sin buffer de staging intermedio) es viable específicamente para la siembra inicial en el arranque, porque no hay juego corriendo todavía que se pueda romper por tener interrupciones apagadas un rato — solo hace falta relocar el código del descompresor fuera de `&4000-&7FFF` (mismo patrón que el stub, pero más grande). Fondos comprimidos van directo a `&C000` sin ningún truco (esa dirección nunca está en la ventana).
3. **Loader custom** (lee de disco directo a cada banco, sin pasar por una única carga de 64K) — sin techo real, pero mucho más trabajo (rutinas propias de FDC, bypass de AMSDOS). Reservar para si 1+2 no alcanzan. Mismo mecanismo recuperaría además los ~5.5 KB de `&A700-&BFFF` bloqueados hoy por el loader estándar.

| Contenido | Ubicación prevista |
|---|---|
| Código (sys/game), estado de combate en curso | RAM normal (`&0300`+, banking-safe — no hace falta reubicar nada fuera de `&4000-&7FFF`) |
| cards.png (28 cartas, bytecode+texto) | Banco 0, residente fijo durante combate (cualquier carta del mazo puede salir en mano) |
| enemies.png (25 enemigos) | Banco 1, offset `nivel×2560` — solo los 8 del nivel activo a RAM normal por vez |
| Sprites de mapa/mercado/cofre/evento/descanso | Bancos 2/3, por pantalla, nunca coexisten con combate |
| Fondos de pantalla | Banco 2/3 (tiles, no bitmap completo) o comprimidos — blit directo a `&C000`, sin copia residente |
| Texto de los 10 eventos de enigma, relics/potions/curses | Banco 2/3 |
| Grafo de mapa + tipos de nodo del nivel actual | RAM normal (se necesita constantemente en pantalla de mapa) |

### Sistemas de model01 a reusar
- `sys/mem.s` (banking) — tal cual.
- `sys/array.s` (array genérico con `a_max_count`, `sys_array_execute_each_ix_matching`) — en vez del array propio y acoplado de DeckHero.
- `sys/beh.s` (bytecode) — como base del intérprete de cartas y de IA enemiga (dos usos del mismo patrón, posiblemente dos tablas de opcodes distintas sobre el mismo motor).
- ECS (`entity.s`, bitmask de componentes) — evaluar si aplica; DeckTower no tiene entidades físicas moviéndose por un mapa como model01, es más gestión de estado de combate por turnos. Probablemente se reusa el **array genérico** pero no todo el ECS de físicas/colisión/animación de plataformas (no aplica a un juego de cartas).

---

### Enemigos por combate
- Combate normal: 1 enemigo. Élite/jefe: hasta 2-3 (jefe puede traer esbirros; el catálogo actual de `design/enemies.md` no define esbirros propios — combates de élite/jefe con acompañantes usan enemigos normales del mismo nivel como esbirro, o se añaden esbirros específicos más adelante).
- Estructura de combate soporta array de hasta 3 enemigos activos (mismo patrón `sys/array.s`), no solo un slot fijo.

### IA enemiga — reusa el intérprete de cartas
- Todos los patrones de `design/enemies.md` son ciclos fijos de turnos (sin ramas). Cada turno de un enemigo es una secuencia corta con **el mismo juego de opcodes que las cartas** (`OP_DAMAGE`, `OP_APPLY_STATUS`, `OP_BLOCK`...), aplicados desde la perspectiva del enemigo (objetivo = jugador, self = enemigo). No hace falta una tabla de opcodes separada.
- Un enemigo se define como: `turn_count`, puntero a array de `turn_count` secuencias de bytecode. Puntero de turno actual se incrementa cada turno del enemigo y vuelve a 0 al pasar del último — ciclo automático, sin necesidad de `GOTO`/`CONDITION` de `sys/beh.s` para estos patrones.
- Si en el futuro se necesita un enemigo con comportamiento condicional (p. ej. cambia de patrón por debajo del 50% de vida), se reusa `sys/beh.s` completo para ese caso puntual — el sistema simple de ciclo fijo no se descarta, conviven ambos.
- La intención mostrada al jugador (icono antes de que actúe) es directamente la primera opcode "visible" del siguiente turno en la secuencia (daño → icono espada+valor, bloqueo → icono escudo, estado → icono del estado).

### Flujo de pantallas
```
Menú principal (Continuar / Nueva partida / seleccionar slot 1-3)
  → Mapa de nivel (grafo, cursor en nodo alcanzable)
      → Combate normal/élite  → resultado (recompensa: carta/oro) → Mapa
      → Combate de jefe       → resultado (recompensa: carta/oro/reliquia) → siguiente Nivel (nuevo grafo) o Jefe Final si era Nivel 3
      → Mercado                → Mapa
      → Cofre                  → Mapa
      → Enigma                 → Mapa
  → (tras Jefe Final) Victoria
  → (vida a 0 en cualquier combate) Game Over
```
- Guardado automático al completar un nodo (vuelta al Mapa) y al derrotar un jefe de nivel.
- Pantalla de Mapa, Combate, Mercado, Cofre y Enigma son módulos de `src/game/` independientes, todos vuelven al mismo estado "Mapa" al terminar (patrón similar al `app_state` de model01: dispatcher central que llama al `_update` del estado activo).

### Estructuras de datos

Convención `BeginStruct`/`Field`/`EndStruct` (común.h.s de DeckHero, igual patrón en model01).

**Jugador en combate** (`pc`):
```
;; Prefijo cbt (life/max_life/block/status_poison/status_weak/status_vuln/status_str/status_dex,
;; 8 bytes) definido en sys/bytecode.h.s — sys_bytecode_run lee/escribe estos campos por offset
;; fijo sin distinguir jugador de enemigo. energy debe ir en PC_ENERGY_OFFSET = sizeof_cbt (justo
;; después del prefijo) porque OP_GAIN_ENERGY asume esa posición.
BeginStruct pc
Field pc, life          , 1   ;; = cbt_life (offset 0)
Field pc, max_life       , 1   ;; = cbt_max_life
Field pc, block          , 1   ;; = cbt_block
Field pc, status_poison  , 1
Field pc, status_weak    , 1
Field pc, status_vuln    , 1
Field pc, status_str     , 1   ;; Fuerza, persiste todo el combate
Field pc, status_dex     , 1   ;; Destreza, persiste todo el combate    (fin del prefijo cbt, 8 bytes)
Field pc, energy         , 1   ;; = PC_ENERGY_OFFSET
Field pc, energy_max     , 1   ;; = PC_ENERGY_MAX_OFFSET
Field pc, powers_active  , 1   ;; bitmask de qué cartas Poder están activas este combate (máx 8 simultáneas)
EndStruct pc
```
Mazo/mano/descarte/exhausted: 4 arrays vía `sys_array` (componente = índice de carta de 1 byte, capacidad ~30 cada uno).

**Enemigo en combate** (`ec`), array de hasta 3:
```
BeginStruct ec
Field ec, life          , 1
Field ec, max_life       , 1
Field ec, block          , 1
Field ec, status_poison  , 1
Field ec, status_weak     , 1
Field ec, status_vuln     , 1
Field ec, status_str      , 1
Field ec, status_dex      , 1   ;; sin uso por ningún enemigo del catálogo actual, pero debe existir: cierra el prefijo cbt de 8 bytes en el mismo offset que en `pc`
Field ec, enemy_id        , 1   ;; índice al catálogo de enemigos (datos fijos en banco)
Field ec, turn_index      , 1   ;; turno actual dentro del patrón cíclico
EndStruct ec
```

**Definición de carta** (dato fijo en banco, catálogo de 48):
```
BeginStruct cdef
Field cdef, type          , 1   ;; ataque/habilidad/poder
Field cdef, rarity        , 1
Field cdef, cost           , 1
Field cdef, exhaust_flag   , 1
Field cdef, bytecode_ptr   , 2
Field cdef, sprite_ptr     , 2
Field cdef, name_ptr       , 2   ;; puntero a texto (nombre corto, ~10-12 chars para UI CPC)
EndStruct cdef
```

**Definición de enemigo** (dato fijo en banco, catálogo de 25):
```
BeginStruct edef
Field edef, max_life       , 1
Field edef, sprite_ptr     , 2
Field edef, turn_count     , 1
Field edef, turns_ptr      , 2   ;; puntero a array de turn_count punteros a bytecode
Field edef, name_ptr       , 2
EndStruct edef
```

### Save en disco (borrador de estructura)
Por slot (3 slots): mazo actual (lista de ids de carta, hasta ~30), vida/vida máxima, oro, reliquias activas (bitmask o lista de hasta 10), pociones en inventario (2-3 ids), nivel actual (1-3), array `node_type[]` del nivel en curso, nodo actual en el grafo. Tamaño estimado por slot: pequeño (unas pocas decenas de bytes + mazo), cabe holgado en una pista de disco — sin necesidad de banking para el save en sí.

### Plan de módulos (borrador)

`src/sys/` (reusado/adaptado de model01):
- `mem.s` — banking, tal cual
- `array.s` — array genérico, tal cual
- `bytecode.s` — intérprete único de opcodes (cartas y turnos de enemigo)
- `render.s`, `input.s`, `text.s`, `messages.s`, `system.s` — adaptados de model01/DeckHero según haga falta

`src/game/`:
- `app.s` — dispatcher de estado de pantalla (Menú/Mapa/Combate/Mercado/Cofre/Enigma/Victoria/GameOver)
- `map.s` — grafo fijo por nivel + generación procedural de `node_type[]` + navegación de cursor
- `combat.s` — bucle de turnos, aplica bytecode de cartas jugadas y de turnos de enemigo, hooks de Poder
- `cards_data.s` — catálogo de 48 cartas (bytecode + structs `cdef`)
- `enemies_data.s` — catálogo de 25 enemigos (bytecode de turnos + structs `edef`)
- `relics_data.s`, `potions_data.s`, `curses_data.s`, `events_data.s` — catálogos de contenido restante
- `market.s`, `chest.s`, `event.s` — pantallas de las salas especiales
- `save.s` — lectura/escritura de los 3 slots

## Pendiente de definir

- Valores exactos de capacidad de arrays (mazo máx, mano máx) — depende del tamaño real del mazo en partidas largas, revisar en playtesting
- Detalle byte a byte final del save (offsets exactos) — se cierra al implementar `save.s`
