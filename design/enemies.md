# DeckTower — Catálogo de enemigos (borrador)

Por nivel: ~5 normales + 2 élite + 1 jefe. 3 niveles + 1 jefe final = 25 enemigos distintos.

Patrones de IA pensados para bytecode `sys/beh.s` de model01 (WAIT/CONDITION/GOTO/ACTION) — ciclos simples de intención repetida, sin ramas complejas.

Estado: **aprobado** (balanceo numérico y arte de sprites quedan pendientes para playtesting/producción, no bloquean diseño).

---

## Nivel 1 — Mazmorras bajas

### Normales (~5)

| Nombre | Vida | Patrón (ciclo de intención) |
|---|---|---|
| Rata Chirriante | 8 | Ataca 4 daño cada turno |
| Esbirro Oxidado | 14 | Ataca 6 / Ataca 6 / Bloquea 5 (repite) |
| Murciélago Espinoso | 10 | Ataca 3 daño + 2 Veneno cada turno |
| Saqueador | 12 | Ataca 5 / Roba oro (sin daño) / Ataca 5 (repite) |
| Limo Ácido | 16 | Bloquea 6 / Ataca 8 (repite) |

### Élite (2)

| Nombre | Vida | Patrón |
|---|---|---|
| Verdugo Novato | 35 | Ataca 10 / Ataca 10 / Aplica 3 Debilidad (repite) |
| Gólem de Barro | 42 | Bloquea 10 / Ataca 14 (repite) |

### Jefe

| Nombre | Vida | Patrón |
|---|---|---|
| El Carcelero | 80 | Ataca 12 / Aplica 4 Vulnerable / Ataca 18 (repite ciclo de 3) |

---

## Nivel 2 — Salones intermedios

### Normales (~5)

| Nombre | Vida | Patrón |
|---|---|---|
| Espectro Errante | 18 | Ataca 7 daño + 2 Debilidad cada turno |
| Guardián Mecánico | 24 | Bloquea 8 / Ataca 12 (repite) |
| Cultista Menor | 16 | Ataca 5 / Aplica 3 Fuerza a sí mismo (repite) |
| Arquero Oscuro | 20 | Ataca 9 daño cada turno |
| Enjambre de Esporas | 15 | Aplica 5 Veneno / Ataca 4 (repite) |

### Élite (2)

| Nombre | Vida | Patrón |
|---|---|---|
| Campeón Caído | 55 | Ataca 16 / Ataca 16 / Bloquea 15 (repite) |
| Bruja de las Sombras | 48 | Aplica 4 Debilidad + 4 Vulnerable / Ataca 20 (repite) |

### Jefe

| Nombre | Vida | Patrón |
|---|---|---|
| La Guardiana de Cristal | 110 | Bloquea 15 / Ataca 20 / Aplica 5 Vulnerable / Ataca 25 (repite ciclo de 4) |

---

## Nivel 3 — Torreones altos

### Normales (~5)

| Nombre | Vida | Patrón |
|---|---|---|
| Centinela de Acero | 30 | Ataca 10 / Bloquea 12 (repite) |
| Aparición Helada | 26 | Ataca 8 + 3 Debilidad cada turno |
| Berserker Corrupto | 28 | Ataca 14 daño cada turno (sin bloqueo) |
| Tejedor de Venenos | 24 | Aplica 8 Veneno / Ataca 6 (repite) |
| Sombra Gemela | 22 | Ataca 6 daño x2 cada turno |

### Élite (2)

| Nombre | Vida | Patrón |
|---|---|---|
| Coloso de Hierro | 90 | Bloquea 20 / Ataca 30 (repite) |
| Nigromante | 75 | Aplica 6 Debilidad + 6 Vulnerable / Ataca 28 (repite) |

### Jefe

| Nombre | Vida | Patrón |
|---|---|---|
| El Arquitecto | 150 | Ataca 22 / Aplica 6 Vulnerable / Bloquea 25 / Ataca 35 (repite ciclo de 4) |

---

## Jefe final

| Nombre | Vida | Patrón |
|---|---|---|
| El Corazón de la Torre | 220 | Ataca 25 / Aplica 8 Debilidad + 8 Vulnerable / Bloquea 30 / Ataca 40 daño a todo el mazo en juego* / Ataca 45 (repite ciclo de 5) |

\* "Ataca a todo el mazo en juego" = daño directo al jugador sin componente de área múltiple (el jugador solo tiene un personaje) — redactar mejor en fase de implementación, aquí es solo golpe fuerte puntual.

---

## Resumen de cantidades

- Normales: 15 (5 por nivel × 3 niveles)
- Élite: 6 (2 por nivel × 3 niveles)
- Jefes de nivel: 3
- Jefe final: 1
- **Total enemigos distintos: 25**

## Pendiente de revisión

- Balanceo de vida/daño frente a los valores de cartas del jugador (`cards.md`) — ajustar en playtesting
- Confirmar que todos los patrones son ciclos fijos sin condiciones complejas (todos lo son en este borrador — solo WAIT/ATTACK/BLOCK/DEBUFF en secuencia, apto para bytecode simple)
- Nombres de enemigos — revisar si alguno se parece demasiado a monstruos conocidos de otros juegos
- Sprites: cuántos frames de animación por enemigo (idle/ataque/muerte) — pendiente de diseño de arte
