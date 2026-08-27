# Plan de implementación del cargador de disco v2

**Objetivo:** construir un arranque de dos etapas seguro y reproducible, y después separar recursos en payloads bancados para que el contenido total deje de estar limitado por una única imagen continua de RAM.

**Documento asociado:** `2026-08-27-disc-loader-analysis.md`.

## Principios y alcance

- El DSK legado seguirá disponible hasta que el nuevo arranque pase todas las pruebas.
- No se genera CDT.
- Ninguna dirección de carga o ejecución se adivina o duplica manualmente: se extrae del `.bin.log`/`.map` y se valida durante el build.
- Los binarios generados (`CORE.BIN`, `BANK*.BIN`, DSK) no se versionan.
- La fase A entrega un loader funcional con el core monolítico. Su beneficio de memoria es limitado.
- La fase B extrae assets a payloads bancados. Esa fase cumple el objetivo de crecimiento total.
- Cada tarea tiene una prueba automática; las pruebas visuales complementan, no sustituyen, las comprobaciones de bytes y direcciones.

## Contrato de memoria inicial

El contrato se debe confirmar en la Tarea 1, no asumir:

| Elemento | Valor actual/candidato | Regla |
|---|---:|---|
| Inicio de `CORE.BIN` | `&0100` | Derivado de `obj/DeckTower.bin.log` |
| Fin actual de core | `&A2FA` | Derivado del mismo log |
| Entry actual | `&A1D1` | Símbolo `_main` del `.map` |
| Pantalla | `&C000-&FFFF` | Parte puede alojar temporalmente el loader si se valida |
| Buffer mensajes runtime | `&B000-&B3FF` | Inicializado por el juego; no está en la imagen continua |
| Loader/pila/buffer AMSDOS | por decidir | Deben sobrevivir hasta el salto final |

El candidato preferente para el loader es una región controlada de `&C000+`. No se consolida hasta demostrar que el firmware, la pantalla y el proceso de carga no la pisan.

---

## Fase 0 — Baseline y decisiones verificables

### Tarea 0.1: Capturar el baseline reproducible

**Archivos:**

- Crear: `tools/check-memory-layout.sh`
- Crear: `docs/superpowers/plans/disc-loader-baseline.md`

**Pasos:**

- [ ] Ejecutar `make cleanall && make` sin modificar el producto.
- [ ] Registrar commit, tamaño y SHA-256 de `obj/DeckTower.bin`.
- [ ] Extraer del log `Binary file start` y `Highest address`.
- [ ] Extraer del mapa `_main`, `s__CODE`, `s__DATA`, `s__CODE_BOOT`, `s__MSG_BUF` y sus tamaños.
- [ ] Hacer que `tools/check-memory-layout.sh` falle si falta un símbolo, si el inicio no cabe en 16 bits o si dos intervalos reservados se solapan.
- [ ] Guardar una captura del arranque legado y anotar la secuencia exacta usada en el emulador.

**Aceptación:** el script reproduce `load=&0100`, `entry=&A1D1` y `highest=&A2FA` para el build actual, pero obtiene los valores dinámicamente.

### Tarea 0.2: Resolver la discrepancia de `_CODE_BOOT`

**Archivos:**

- Modificar: `cfg/build_config.mk` o sus comentarios.
- Modificar: `TECH.md`.

**Pasos:**

- [ ] Decidir si `_CODE_BOOT` debe estar realmente en `&4000`.
- [ ] Si debe estar en `&4000`, añadir el flag de linker correspondiente y reconstruir; verificar que no solapa `_CODE` y que el juego legado arranca.
- [ ] Si su posición actual al final del binario es deliberada, eliminar `BOOTCODELOC` y corregir los comentarios para reflejarlo.
- [ ] Volver a generar el baseline después de la decisión.

**Aceptación:** configuración, mapa y documentación describen la misma ubicación. No continuar mientras difieran.

### Tarea 0.3: Confirmar la interfaz de firmware

**Archivos:**

- Crear: `loader/docs/firmware-contract.md`.

**Pasos:**

- [ ] Consultar documentación primaria o una referencia técnica fiable del firmware CPC para `CAS IN OPEN`, `CAS IN DIRECT`, `CAS IN CLOSE` y, si hace falta, `CAS IN ABANDON`.
- [ ] Registrar entradas, salidas, carry, registros destruidos, formato y longitud del nombre, tamaño mínimo del buffer y comportamiento con cabecera AMSDOS.
- [ ] Registrar qué zonas de RAM usan firmware y AMSDOS durante estas llamadas.
- [ ] Definir wrappers `loader_open`, `loader_read_direct`, `loader_close` con un contrato propio estable.

**Aceptación:** cada registro usado por los wrappers está documentado; no queda ningún “probar quizá DE/BC” en el código de producción.

---

## Fase 1 — Proyecto loader mínimo y mapa seguro

### Tarea 1.1: Crear un subproyecto autónomo mínimo

**Archivos:**

- Crear: `loader/Makefile`
- Crear: `loader/cfg/build_config.mk`
- Crear: `loader/src/main.s`
- Crear: `loader/src/firmware.s`
- Crear: `loader/src/firmware.h.s`
- Crear: `loader/src/status.s`
- Crear: `loader/.gitignore`

**Pasos:**

- [ ] Escribir la configuración desde cero; no copiar includes de imágenes, música, compresión, CDT o export Android.
- [ ] Fijar explícitamente `Z80CODELOC` a la dirección candidata del loader.
- [ ] Generar solo DSK y, si resulta útil, SNA; nunca CDT.
- [ ] Mantener el loader independiente de `src/game` y `src/sys`.
- [ ] Implementar `status_set` que escriba un patrón/color distinto para: inicio, open, read, checksum, close y fallo.
- [ ] Inicializar `A` antes de cualquier llamada que lo consuma.
- [ ] Si se llena pantalla, iniciar el puntero en `&C000`; no conservar punteros muertos.

**Aceptación:** el proyecto compila desde limpio, el `.map` demuestra su ubicación y el DSK muestra el estado “loader iniciado”.

### Tarea 1.2: Probar que el loader sobrevive en su región

**Archivos:**

- Crear: `loader/tools/check-loader-layout.sh`.
- Modificar: `loader/src/main.s`.

**Pasos:**

- [ ] Reservar por símbolos separados código, pila y buffer AMSDOS.
- [ ] Llenar con centinelas los bordes de pila y buffer.
- [ ] Ejecutar varias llamadas inocuas de firmware y validar los centinelas.
- [ ] Hacer que el script compare el intervalo completo del loader contra el intervalo máximo permitido de core.
- [ ] Probar en el mismo modelo de CPC/RAM usado por el juego.

**Aceptación:** no hay solapamiento estático y los centinelas sobreviven en emulador. Si `&C000+` no es seguro, elegir otra región y repetir, sin avanzar por excepción.

---

## Fase 2 — Spike de lectura reproducible

### Tarea 2.1: Generar un payload de prueba binario

**Archivos:**

- Crear: `loader/testdata/TEST.BIN`
- Crear: `loader/tools/make-test-payload.sh`
- Crear: `loader/tools/verify-dsk.sh`

**Pasos:**

- [ ] Generar un payload no clasificable como ASCII, con cabecera mágica, longitud, patrón incremental y checksum conocido.
- [ ] Insertarlo usando una regla explícita de iDSK; no depender de autodetección mediante `file`.
- [ ] Listar el catálogo y extraer el fichero de nuevo.
- [ ] Comparar byte a byte el payload original y el extraído, teniendo en cuenta de manera explícita la cabecera AMSDOS.

**Aceptación:** `verify-dsk.sh` falla ante cualquier diferencia y confirma nombre, tipo y tamaño en catálogo.

### Tarea 2.2: Implementar y validar los wrappers CAS

**Archivos:**

- Modificar: `loader/src/firmware.s`
- Modificar: `loader/src/main.s`

**Pasos:**

- [ ] Implementar `loader_open` según `firmware-contract.md`.
- [ ] Preservar longitud y dirección de carga devueltas en variables explícitas.
- [ ] Leer `TEST.BIN` a un buffer que no solape loader, pantalla activa ni workspace de firmware.
- [ ] Comprobar carry/error tras open, direct y close.
- [ ] Validar magic, longitud y checksum del payload completo.
- [ ] En error, intentar `CAS IN ABANDON` cuando el contrato lo requiera y mostrar un código específico.

**Aceptación:** estado final verde solo si todos los bytes coinciden. Alterar un byte del payload debe producir estado de checksum fallido.

---

## Fase 3 — Core monolítico de dos etapas

### Tarea 3.1: Construir `CORE.BIN` con metadatos generados

**Archivos:**

- Crear: `tools/generate-loader-contract.sh`
- Generar: `loader/obj/generated/game_contract.h.s`
- Generar: `loader/obj/dsk/CORE.BIN`
- Modificar: `.gitignore`

**Pasos:**

- [ ] Construir `obj/DeckTower.bin`.
- [ ] Copiarlo a staging como `CORE.BIN`, nunca a una ruta versionada.
- [ ] Extraer load, high y `_main` desde artefactos del mismo build.
- [ ] Generar constantes `GAME_LOAD`, `GAME_END`, `GAME_ENTRY`, `GAME_SIZE` y checksum.
- [ ] Fallar si `GAME_LOAD != &0100` mientras el formato actual incluya `_ABS0`.
- [ ] Fallar si `[GAME_LOAD,GAME_END]` intersecta loader, pila o buffer firmware.
- [ ] Insertar el payload con una regla binaria explícita y verificarlo por extracción.

**Aceptación:** no hay números de dirección copiados a mano en `main.s`; cambiar el layout regenera el contrato o aborta con un mensaje claro.

### Tarea 3.2: Cargar el core y transferir control

**Archivos:**

- Modificar: `loader/src/main.s`
- Modificar: `loader/src/status.s`

**Pasos:**

- [ ] Abrir `CORE.BIN` y validar la longitud contra `GAME_SIZE`.
- [ ] Cargarlo en `GAME_LOAD` sin solapar código vivo del loader.
- [ ] Verificar al menos checksum o marcadores de inicio/fin antes de saltar.
- [ ] Cerrar el canal de entrada y restaurar el estado requerido por el contrato.
- [ ] Saltar a `GAME_ENTRY`, no a `GAME_LOAD`.
- [ ] Dejar una ruta visible de error y otra para retorno inesperado del juego.

**Aceptación:** DeckTower llega a la misma pantalla inicial que el DSK legado y permite una interacción básica (mover selector/confirmar) sin corrupción.

### Tarea 3.3: Integrar el build sin artefactos obsoletos

**Archivos:**

- Modificar: `Makefile`
- Modificar: reglas de limpieza/`.gitignore`.

**Dependencias objetivo:**

```text
loader-dsk
  -> loader/DeckTowerLoader.dsk
       -> loader/obj/dsk/CORE.BIN
            -> obj/DeckTower.bin + obj/DeckTower.bin.log + obj/DeckTower.map
```

**Pasos:**

- [ ] Expresar cada flecha como dependencia real de Make.
- [ ] Invalidar/recrear el DSK y sus `.dskinc` cuando cambie un payload.
- [ ] Añadir targets `loader-dsk`, `verify-loader-dsk` y `clean-loader`.
- [ ] Comprobar builds consecutivos: sin cambios no reconstruye; cambiando un byte del core sí reconstruye el DSK.

**Aceptación:** un único `make loader-dsk` desde limpio produce y verifica el disco completo.

### Hito A

Al terminar esta fase existe un arranque de dos etapas robusto, pero todavía no se declarará eliminado el límite total. Se documentará el margen exacto obtenido: `&C000 - GAME_LOAD - GAME_SIZE`, descontando cualquier zona que deba permanecer reservada.

---

## Fase 4 — Separación real de payloads bancados

### Tarea 4.1: Inventariar y elegir el primer asset a extraer

**Archivos:**

- Crear: `docs/superpowers/plans/disc-loader-payload-layout.md`.

**Pasos:**

- [ ] Obtener tamaños reales de cada asset desde mapa/objetos generados.
- [ ] Elegir un asset grande, inmutable y con pocos consumidores; `cards` o `enemies` son candidatos, pero decidir con referencias reales.
- [ ] Enumerar todos sus símbolos consumidores mediante `rg`.
- [ ] Definir banco, offset, longitud, formato y momento de carga.
- [ ] Confirmar que ningún código ejecutado durante el cambio de banco vive en la ventana `&4000-&7FFF` sin usar el stub seguro.

**Aceptación:** existe una tabla de payloads sin solapamientos y una lista cerrada de consumidores que migrar.

### Tarea 4.2: Generar `BANK0.BIN` y retirarlo del core

**Archivos:**

- Modificar: `cfg/image_conversion.mk`.
- Modificar: fuentes consumidoras del asset elegido.
- Generar: `loader/obj/dsk/BANK0.BIN`.
- Generar: include con offsets/longitudes.

**Pasos:**

- [ ] Cambiar la conversión para producir binario externo en lugar de enlazar el array al core.
- [ ] Generar offsets y longitudes desde el empaquetado, no mantenerlos a mano.
- [ ] Sustituir referencias directas por acceso vía banco/copia controlada.
- [ ] Verificar que `CORE.BIN` disminuye aproximadamente el tamaño retirado.
- [ ] Comparar checksum de `BANK0.BIN` antes y después de insertarlo en DSK.

**Aceptación:** el juego sigue funcionando y el asset ya no aparece como datos residentes dentro de `CORE.BIN`.

### Tarea 4.3: Cargar un banco desde disco

**Archivos:**

- Modificar: loader y contrato generado.
- Modificar: `src/sys/mem.s` solo si la interfaz actual no permite la operación necesaria.

**Pasos:**

- [ ] Elegir entre lectura directa con banco mapeado o lectura a buffer seguro seguida de `sys_mem_copy_to_bank`.
- [ ] Preferir buffer + stub existente si AMSDOS no tolera cambios de banking durante `CAS IN DIRECT`.
- [ ] Validar que origen y destino respetan la restricción de la ventana `&4000-&7FFF`.
- [ ] Cargar el banco antes de deshabilitar firmware.
- [ ] Comprobar checksum del contenido ya depositado en el banco mediante lectura de vuelta a RAM segura.

**Aceptación:** checksum correcto dentro del banco y pantalla que usa el asset visualmente idéntica al baseline.

### Tarea 4.4: Migrar los demás payloads

**Pasos por payload:**

- [ ] Medir tamaño inicial de core y bancos.
- [ ] Extraer un único grupo coherente.
- [ ] Actualizar consumidores y contrato generado.
- [ ] Verificar DSK, checksum de banco y pantalla afectada.
- [ ] Registrar tamaño final y margen por banco.

**Aceptación:** cada commit migra un grupo independiente y reversible. Ningún banco supera 16.384 bytes.

### Hito B

El objetivo de crecimiento queda cumplido cuando el tamaño total `CORE + BANK*` supera de forma demostrable lo que cabría en una única imagen `&0100-&BFFF`, mientras el core residente sigue dentro de su intervalo seguro y el juego arranca.

---

## Fase 5 — Robustez, distribución y retirada gradual del fallback

### Tarea 5.1: Matriz de errores

- [ ] Probar fichero ausente.
- [ ] Probar nombre incorrecto.
- [ ] Probar payload truncado.
- [ ] Probar checksum incorrecto.
- [ ] Probar DSK protegido/solo lectura si el emulador lo permite.
- [ ] Confirmar que cada caso muestra un código distinto y no salta al core.

### Tarea 5.2: Regresión funcional

- [ ] Arrancar DSK legado y nuevo desde reset frío.
- [ ] Comparar mapa, mercado, descanso, recompensa y combate.
- [ ] Probar navegación/confirmación y una transición entre pantallas.
- [ ] Repetir en la configuración mínima de RAM soportada; si pasa a requerirse 128K, documentarlo explícitamente.

### Tarea 5.3: Cambiar la ruta publicada

**Archivos:**

- Modificar: `code-server-compile.sh`
- Modificar: `CLAUDE.md`
- Modificar: `TECH.md`

**Pasos:**

- [ ] Hacer que publicación dependa de `verify-loader-dsk`, no solo de compilar.
- [ ] Copiar el nuevo DSK manteniendo el nombre público `DeckTower.dsk`.
- [ ] Mantener `make`/DSK legado como fallback durante al menos un ciclo de validación.
- [ ] Documentar layout, formato de payload, generación de constantes y procedimiento para añadir un banco.
- [ ] Corregir la afirmación de “sin techo”: el límite pasa a ser capacidad de DSK, RAM bancaria disponible y estrategia de carga, no ausencia absoluta de límites.

**Aceptación:** el script publica únicamente después de todas las validaciones y el procedimiento de rollback está documentado.

---

## Checklist final de Definition of Done

- [ ] Build limpio y reproducible con una orden.
- [ ] Sin CDT.
- [ ] Loader, pila y workspace sin solapamientos demostrados por script.
- [ ] Load/entry/end generados desde el mismo build del core.
- [ ] Todos los ficheros del DSK verificables byte a byte.
- [ ] Errores de open/read/close/size/checksum diferenciados.
- [ ] DSK legado aún construible.
- [ ] Al menos un asset grande fuera del core y cargado en banco.
- [ ] Total de contenido demostrado por encima del límite monolítico.
- [ ] Pruebas visuales y funcionales superadas.
- [ ] Documentación técnica y de build actualizada.

## Secuencia de commits sugerida

1. `docs: record loader memory and firmware contracts`
2. `build: scaffold minimal standalone disc loader`
3. `test: verify binary payload round trip through dsk`
4. `feat: read and validate payload through firmware`
5. `build: generate core load and entry contract`
6. `feat: boot DeckTower through two-stage loader`
7. `build: make loader dsk reproducible and self-verifying`
8. `feat: move first asset payload into banked storage`
9. `feat: migrate remaining bank payloads`
10. `docs: publish loader workflow and enable shipped build`

