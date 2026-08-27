# Análisis técnico del plan de cargador de disco

**Documento analizado:** `2026-08-27-disc-loader.md`  
**Fecha:** 2026-08-27  
**Estado:** el enfoque de dos etapas es válido, pero el plan original no debe ejecutarse sin corregir los puntos críticos descritos aquí.

## Resumen ejecutivo

Separar el programa de arranque del juego permite controlar la carga y es una buena base. Sin embargo, cargar el binario actual como un único `GAME.BIN` no elimina el límite total de contenido: únicamente permite aprovechar parte de `&A700-&BFFF`. Para superar realmente el techo hay que separar el programa residente de los recursos y cargar estos últimos en bancos de expansión o bajo demanda.

El plan original contiene además tres fallos que impedirían arrancar: usa `&0300` como dirección de carga cuando el fichero comienza en `&0100`, no reserva una región donde el loader pueda sobrevivir mientras carga el juego y llama a `CAS IN OPEN` sin todos sus parámetros.

## Hechos comprobados en el repositorio

La salida actual de `obj/DeckTower.bin.log` es:

```text
Binary file start = 00000100
Records start     = 00000100
Highest address   = 0000A2FA
```

`obj/binaryAddresses.log` confirma:

```text
Load Address = 0100
Run  Address = A1D1
```

Y `obj/DeckTower.map` sitúa las áreas principales así:

| Área | Inicio | Tamaño/fin relevante |
|---|---:|---:|
| `_ABS0` | `&0100` | `&0100` bytes |
| `_CODE` | `&0300` | `&9534` bytes |
| `_DATA` | `&9834` | `&099D` bytes |
| `_CODE_BOOT` | `&A1D1` | `&012A` bytes |
| `_MSG_BUF` | `&B000` | `&0400` bytes, no forma parte continua del BIN |

Por tanto:

- El fichero se tiene que depositar en `&0100`, no en `&0300`.
- El punto de entrada actual es `_main=&A1D1`.
- Aunque `BOOTCODELOC := 0x4000` está declarado, `Z80CCLINKARGS` no contiene actualmente `-Wl-b_CODE_BOOT=...`; el comentario y el enlace real no coinciden.
- La dirección de entrada no debe copiarse manualmente a una fuente. Debe generarse o validarse a partir del `.map` en cada build.

## Problemas del plan original

### 1. Dirección de carga incorrecta

El binario incluye datos absolutos desde `&0100`. Cargar sus bytes a partir de `&0300` desplazaría doscientos hexadecimal todos los contenidos del fichero, mientras el código seguiría usando sus direcciones enlazadas originales. El resultado sería corrupción inmediata.

**Corrección:** usar la dirección que produzca `DeckTower.bin.log` (`&0100` actualmente) y abortar el build si cambia sin actualizar el contrato del loader.

### 2. El loader puede sobrescribirse a sí mismo

El plan no especifica la dirección de enlace del loader. Si vive dentro de `&0100-&A2FA`, `CAS IN DIRECT` lo sobrescribirá mientras todavía necesita ejecutar el retorno, cerrar el fichero y saltar al juego. También deben sobrevivir su pila, nombre de fichero y buffer de cabecera AMSDOS.

**Corrección:** diseñar y verificar primero un mapa de memoria. El candidato inicial es una región de RAM de pantalla `&C000+`, pero debe validarse con firmware y emulador antes de fijarlo. El build debe comprobar que loader, pila y buffer no intersectan el intervalo del juego ni las zonas usadas por firmware/AMSDOS.

### 3. Convención incompleta de Cassette Manager

`CAS IN OPEN` no recibe solamente un puntero ASCIIZ en `HL`. La interfaz de firmware debe documentarse desde una referencia fiable y verificarse en ejecución; entre sus entradas están la longitud del nombre y un buffer de cabecera. `CAS IN DIRECT` y `CAS IN CLOSE` también deben comprobar su resultado.

**Corrección:** encapsular cada llamada en wrappers con contrato explícito, preservar los valores devueltos por `CAS IN OPEN` y ofrecer códigos visuales distintos para error de apertura, lectura, cierre, longitud o checksum.

### 4. El objetivo promete más de lo que implementa

Un `GAME.BIN` continuo cargado debajo de `&C000` sigue limitado por RAM principal. Partiendo de `&0100`, el máximo teórico termina en `&BFFF`; además hay que respetar las zonas de trabajo de firmware durante la carga. Esto recupera unos pocos KiB respecto al límite actual, no capacidad ilimitada.

**Corrección:** distinguir dos entregas:

1. Loader monolítico: prueba el mecanismo y recupera el margen alto disponible.
2. Loader multi-payload: separa recursos del programa y los carga a bancos de 16 KiB o bajo demanda. Esta segunda entrega es la que elimina el techo global del binario residente.

### 5. Scaffold incompleto

El `build_config.mk` actual incluye configuraciones locales de imágenes, tilemaps, música, compresión, CDT y Android. Copiar únicamente ese fichero a `loader/cfg/` deja includes inexistentes. Las fuentes no se seleccionan mediante una lista de módulos `game/`; se descubren recorriendo `SRCDIR`.

**Corrección:** crear una configuración mínima autónoma que solo incluya `global_paths.mk` y `global_functions.mk`, calcule `main.s` y genere DSK. No copiar y “recortar” a ciegas la configuración del juego.

### 6. Corrupción en la prueba visual

El loop de la primera tarea carga `HL=loader_msg` y luego escribe 16.000 bytes mediante `(HL)`. `DE=&C000` nunca se utiliza. Eso sobrescribe el programa. También llama una vez a `cpct_setVideoMode_asm` antes de inicializar `A`.

**Corrección:** inicializar `HL=&C000`, hacer una única llamada al cambio de modo y comprobar el intervalo de escritura.

### 7. Cabeceras AMSDOS no definidas

El binario principal se inserta con `iDSK -e <run> -c <load> -t 1`. En cambio, un fichero de `DSKFILESDIR` se inserta con `iDSK -i <file> -t 1`, sin direcciones explícitas. El comportamiento del payload no debe inferirse de una extracción informal.

**Corrección:** generar los payloads con una regla propia y un contrato verificable: nombre AMSDOS, longitud, load address si corresponde, checksum esperado y contenido exacto extraído del DSK.

### 8. Dependencias de Make y artefactos generados

La copia manual de `obj/DeckTower.bin` no expresa la dependencia real y puede dejar flags `.dskinc` obsoletos. `GAME.BIN` es un producto de build y no debe añadirse a Git.

**Corrección:** declarar targets reales, reconstruir el DSK cuando cambie cualquier payload, usar una carpeta de staging bajo `obj/` y añadirla a limpieza/ignore.

### 9. Verificación visual insuficiente

Una pantalla sólida solo demuestra que se alcanzó cierto código, no que se leyó el fichero completo correctamente.

**Corrección:** combinar comprobaciones automáticas de DSK/mapa/tamaños con códigos visuales de estado y checksum del payload completo. El arranque final debe compararse funcionalmente con el DSK legado.

## Arquitectura recomendada

```text
DSK
├── LOADER.BIN       autorun; firmware habilitado
├── CORE.BIN         imagen residente de DeckTower, carga en &0100
├── BANK0.BIN        recursos destinados al banco 0
├── BANK1.BIN        recursos destinados al banco 1
└── ...              futuros bancos o recursos bajo demanda

LOADER.BIN
├── abre y valida CORE.BIN
├── carga CORE.BIN sin pisarse
├── carga/copia payloads bancados
├── cierra firmware limpiamente
└── salta al entry point generado por el build
```

La primera versión puede entregar únicamente `LOADER.BIN + CORE.BIN`, siempre que se describa como infraestructura y recuperación limitada de margen. La migración de assets a `BANK*.BIN` debe ser una fase separada y medible.

## Criterio de aprobación

El proyecto debería comenzar la implementación solo cuando estén resueltos estos puntos:

- Mapa de memoria del loader documentado y comprobado sin solapamientos.
- Convención completa de `CAS IN *` citada y cubierta por un spike.
- Dirección de carga y entrada obtenidas automáticamente del build.
- Payload extraído del DSK idéntico byte a byte al original.
- Alcance acordado: margen monolítico frente a crecimiento real mediante bancos.

