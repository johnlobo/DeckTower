# DeckTower — Esquema de pantalla de combate (160x200px, modo 0)

Adaptación del esquema de referencia (Slay the Spire) al espacio real del Amstrad CPC en modo 0: **160x200px = 80 bytes x 200 px**. Fuente normal = 4px/carácter (40 caracteres por línea como máximo, en la práctica mucho menos porque compite con sprites). Fuente pequeña (números) = 4x5px.

Estado: **borrador, para validar antes de implementar**. Lo marcado ✅ ya existe en `game/combat.s` (V.056); lo marcado ⬜ es nuevo.

```
+----------------------------------------------------------------------+  y=0
| 1. CABECERA (solo mapa, no combate — ver nota)                       |
+----------------------------------------------------------------------+  y=10
|                                                                        |
|  [Intención]                                        [Intención E2]   |  y=35  ✅(E1) ⬜(E2)
|                                                                        |
|   +--------+                              +--------+   +--------+     |
|   | HEROE  |                              | ENEMY1 |   | ENEMY2 |     |  y=45-85 ✅(1) ⬜(2)
|   | sprite |                              | sprite |   | sprite |     |
|   +--------+                              +--------+   +--------+     |
|                                                                        |
|  HP:50                                    HP:14        HP:20         |  y=86  ✅(E1) ⬜(E2)
|  BLK:0 NRG:3/3                            BLK:0         BLK:0         |  y=95  ✅(E1) ⬜(E2)
|  [buffs/debuffs]                          [buffs]       [buffs]       |  y=?   ⬜⬜⬜
+----------------------------------------------------------------------+
|                                                                        |
|                     4. MANO (abanico de cartas)                       |  y=105-151 ✅
|              [coste][NOMBRE][tipo]  x5 cartas                         |
|                                                                        |
+----------------------------------------------------------------------+
|  HIT: 6DMG                    (descripción carta seleccionada)       |  y=165 ✅
|  DECK:3      DSC:0      EXH:0            [FIN TURNO / ENTER]         |  y=176 ✅✅⬜   ⬜
+----------------------------------------------------------------------+  y=200
```

## Zona por zona

**1. Cabecera (piso/paso, vida, oro, reliquias)**
No existe en combate — la versión solo se muestra en el mapa (ya así por petición tuya). Piso/paso, oro y reliquias no tienen sistema todavía (no hay economía ni reliquias construidas). **Se deja fuera del combate por ahora**, no hay hueco ni datos que mostrar.

**2 y 3. Héroe / Enemigos**
- Héroe: ✅ completo (sprite, intención no aplica al héroe, HP/BLK/NRG).
- Enemigo 1: ✅ completo.
- Enemigo 2/3: ⬜ no implementado — `COMBAT_MAX_ENEMIES=3` ya existe en el struct pero solo se usa el slot 0. Un segundo enemigo cabría a la derecha (sprite 16px), pero con 3 enemigos el espacio horizontal (160px) se queda muy justo junto al héroe.
- **Buffs/Debuffs**: ⬜ no implementado en ningún personaje. Necesita representación compacta — con 5 estados posibles (Veneno/Débil/Vulnerable/Fuerza/Destreza) y ~4px por carácter, un icono+número por estado es más viable que texto ("V3 D2" tipo abreviado, o iconos si generas arte).

**4. Mano**
✅ completo: coste (número pequeño amarillo), nombre, abanico solapado.

**5. Mazos / Fin de turno**
- Deck/Discard: ✅ completo.
- **Exhausted**: ⬜ se cuenta (`combat_exhaust_count`) pero no se muestra en pantalla.
- **Botón "Fin de turno"**: ⬜ hoy es "pulsa Enter" sin ningún indicador visual — no hay ningún texto en pantalla que lo sugiera.

## Propuesta de orden de implementación

1. **EXH:n** junto a DECK/DSC — trivial, mismo patrón que ya existe.
2. **Prompt de fin de turno** — texto fijo tipo "ENTER: END TURN" en la esquina libre de la fila de mazos.
3. **Buffs/debuffs** — el más importante que falta y el más grande (necesita diseño propio: ¿texto abreviado tipo "STR:2" apilado, o esperar a tener iconos?).
4. **Segundo enemigo** — solo tiene sentido cuando el catálogo de enemigos incluya combates con escolta (élites/jefes), no urge ahora mismo con un único enemigo de prueba.

¿Seguimos con el 1 y 2 primero (rápidos) y dejamos buffs/debuffs para cuando decidamos cómo representarlos (texto vs icono)?
