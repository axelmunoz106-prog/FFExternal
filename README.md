# FF External

Panel external para Free Fire en iOS, hecho en SwiftUI, con su dylib para
inyectar en el juego. Sigue la idea del panel del video de Proxy Ios: app con
login, lista FUNÇÕES EXTERNAL, ventana INJETANDO, ventana flotante encima de la
partida y tira de botones.

## Partes

| Carpeta | Qué es |
| --- | --- |
| `FF External/` | app del panel (SwiftUI) |
| `patch/` | dylib `FFExternalPatch.dylib` que va dentro de Free Fire (Objective-C++) |
| `tools/inject_ipa.py` | mete la dylib en un IPA de Free Fire y devuelve el IPA nuevo |
| `docs/protocol.md` | cómo se hablan el panel y el juego (TCP en 127.0.0.1:4711) |

## Cómo se conecta al juego

La dylib abre un servidor TCP local en `127.0.0.1:4711` al arrancar Free Fire.
El panel se conecta solo, manda las funciones que estén activadas y recibe el
estado real; con eso cambian las filas de APLICANDO a APLICADO. En el simulador
no hay juego, así que el pie del panel tiene "probar en demo", que imita la
misma conversación sin dylib.

## Compilar

- App: abrir `FF External.xcodeproj` o en GitHub Actions sube el artefacto
  `FFExternal-panel-ipa` ya empaquetado.
- Dylib: `sh patch/build.sh build/FFExternalPatch.dylib` (necesita Xcode en Mac;
  en Actions sale como artefacto `FFExternalPatch-dylib`).

## Instalar en el teléfono

1. Bajar un IPA de Free Fire que tengas instalado.
2. `pip install lief` y luego
   `python3 tools/inject_ipa.py freefire.ipa build/FFExternalPatch.dylib external.ipa`
3. Firmar `external.ipa` con ESign/Scarlet/Sideloadly e instalarlo.
4. Instalar también el panel. Abrir el panel, abrir Free Fire y esperar
   CONECTADO.

## Offsets (lo que falta para que los hacks actúen)

Las 16 funciones ya se prenden, se apagan y se pintan en el overlay del juego,
pero cada una necesita saber dónde escribir en memoria según la versión de Free
Fire. Eso va en `FFExternalOffsets.json` dentro del .app del juego:

```json
{
  "version": "1.0",
  "patches": {
    "hs-peito": { "offset": 123456, "on": "01000000", "off": "00000000" }
  }
}
```

`offset` es relativo a la base de la imagen principal del ejecutable del juego
y `on`/`off` son los bytes que se escriben al prender y apagar. Sin ese archivo
las funciones se marcan APLICADO y el overlay las muestra como LIGADO, pero
todavía no cambian nada en la partida.
