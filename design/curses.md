# DeckTower — Catálogo de maldiciones (borrador)

Cartas negativas que ocupan hueco en el mazo. No se pueden jugar (o su efecto es perjudicial si se juegan, según el tipo). Se consiguen en eventos de enigma, algunos cofres y ciertos combates especiales. Se eliminan pagando en mercado (deck-thinning normal, ver DESIGN.md).

Estado: **borrador, pendiente de revisión**.

---

| Nombre | Tipo | Efecto |
|---|---|---|
| Peso Muerto | Maldición | No se puede jugar. Mientras esté en la mano, -1 carta robada al inicio de turno |
| Grillete Oxidado | Maldición | No se puede jugar. Al inicio de combate, -1 energía el primer turno |
| Duda | Maldición | No se puede jugar. Ocupa hueco de mano igual que cualquier carta |
| Herida Abierta | Maldición | Se puede jugar (coste 0): pierdes 3 vida. Exhaust |
| Pánico | Maldición | No se puede jugar. Si está en la mano al final del turno, aplica 1 Vulnerable a ti mismo |
| Eco Vacío | Maldición | No se puede jugar. Al ser robada, se añade una copia más al mazo de descarte (se auto-duplica una vez por combate) |

---

## Pendiente de revisión

- "Eco Vacío" (auto-duplicación) puede ser complejo de trackear en Z80 — valorar simplificar o eliminar, similar al caso de las cartas descartadas antes
- Confirmar mecánica exacta de "carta no jugable" en el motor (¿se filtra al intentar jugarla, o directamente no se puede seleccionar?)
- Frecuencia de aparición de maldiciones (¿cada cuántos enigmas/cofres aproximadamente?)
