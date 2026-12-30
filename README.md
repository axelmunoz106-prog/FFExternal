# FF External

Panel external para Free Fire en iOS, hecho en SwiftUI. Sigue la idea del panel
del video de Proxy Ios: app con login, lista FUNÇÕES EXTERNAL, ventana
INJETANDO, ventana flotante encima de la partida y tira de botones.

Es un external de verdad: funciona con el Free Fire normal ya instalado, sin
dylib ni IPA modificado. La app encuentra el proceso del juego, pide su task
port y lee/escribe su memoria desde fuera.

## Partes

| Carpeta | Qué es |
| --- | --- |
| `FF External/` | app del panel (SwiftUI) |
| `FF External/Services/ProcessMemory.swift` | busca el proceso, pide el task port, lee y escribe memoria |
| `FF External/Services/PatchEngine.swift` | carga los parches y los aplica sobre la base del ejecutable |
| `FF External/Resources/FFExternalOffsets.json` | offsets y bytes de cada función |
| `docs/como-funciona.md` | explicación del método |

## Cómo se conecta al juego

`ProcessMemory.findGame()` busca el proceso llamado Free Fire (o Free Fire
MAX), `task_for_pid` abre su task port y `mach_vm_region` localiza la base del
ejecutable. Desde ahí cada interruptor escribe `imageBase + offset` con
`mach_vm_write`. En el simulador no hay juego, así que el pie del panel tiene
"probar en demo", que imita la misma secuencia sin memoria real.

En un iPhone sin jailbreak el sistema no deja pedir el task port de otra app:
hace falta jailbreak o TrollStore. El entitlement `get-task-allow` ya está en
el proyecto.

## Compilar

- App: abrir `FF External.xcodeproj` o bajar el artefacto `FFExternal-panel-ipa`
  de GitHub Actions.

## Instalar

Firmar el IPA del panel con ESign/Scarlet/Sideloadly e instalarlo. Abrir el
panel, abrir Free Fire normal y esperar CONECTADO.

## Offsets

Las 16 funciones ya se prenden, se apagan y confirman, pero para que cambien la
partida necesitan los offsets de la versión de Free Fire. Se ponen en
`FF External/Resources/FFExternalOffsets.json`:

```json
{
  "version": "1.0",
  "patches": {
    "hs-peito": { "offset": 123456, "on": "01000000", "off": "00000000" }
  }
}
```

`offset` es relativo a la base del ejecutable del juego y `on`/`off` son los
bytes que se escriben al prender y apagar.
