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

### Memoria / banking (128K)
Sigue el modelo de `sys/mem.s` de model01: código y lógica en RAM normal, contenido masivo en bancos extra.

| Contenido | Ubicación prevista |
|---|---|
| Código (sys/game), estado de combate en curso | RAM normal (`&4000+`) |
| Datos de las 48 cartas (bytecode + texto) | Banco extra (cargado a RAM normal al entrar en combate/mercado) |
| Datos de los 25 enemigos (stats + patrón bytecode) | Banco extra |
| Sprites (cartas, enemigos, iconos, mapa) | Banco extra, copiados según pantalla activa |
| Texto de los 10 eventos de enigma | Banco extra |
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
