# Cómo funciona el external

El external no le mete nada a Free Fire: se usa con el juego normal que ya
tienes instalado. La app del panel corre aparte, como cualquier app, y trabaja
sobre el proceso del juego desde afuera.

## 1. Buscar y abrir el proceso

- `ProcessMemory.findGame()` recorre los procesos abiertos (`sysctl` con
  `KERN_PROC_ALL`) y busca el que se llama `Free Fire` o `Free Fire MAX`.
- Con su PID pide el task port: `task_for_pid(...)`.
- Recorre las regiones de memoria del juego (`mach_vm_region`) hasta dar con la
  cabecera Mach-O `MH_EXECUTE`: esa dirección es la base del ejecutable, la
  referencia para todos los offsets.
- Mientras el PID viva y la cabecera se pueda leer, el panel muestra
  CONECTADO; si el juego se cierra, vuelve a buscar.

> En un iPhone sin jailbreak el sistema no deja que una app cualquiera pida el
> task port de otra. Por eso el external necesita jailbreak o TrollStore (ahí
> la app puede tener `get-task-allow`). El entitlement ya está en el proyecto.

## 2. Leer y escribir memoria

- `mach_vm_read_overwrite` para leer (cabeceras, listas de jugadores, cámara).
- `mach_vm_write` para escribir los parches de cada función.
- Dirección a escribir = `imageBase + offset` del parche.

## 3. Los parches

Van en `FF External/Resources/FFExternalOffsets.json`, con el mismo id que usa
el panel:

```json
{
  "version": "1.0",
  "patches": {
    "hs-peito": { "offset": 123456, "on": "01000000", "off": "00000000" }
  }
}
```

Sin ese archivo las funciones se prenden y se ven en la lista, pero todavía no
cambian nada en la partida: los offsets se sacan del binario de la versión de
Free Fire que tengas (de ahí la importancia de poder abrir el .ipa de
referencia o el propio juego para buscar los valores).
