# Protocolo panel ↔ dylib

La dylib `FFExternalPatch.dylib` (dentro de Free Fire) abre un servidor TCP en
`127.0.0.1:4711`. La app `FF External` se conecta al puerto y los dos hablan con
**una línea JSON por mensaje** (UTF-8, terminada en `\n`).

## Mensajes del panel al juego

| Mensaje | Qué hace |
| --- | --- |
| `{"t":"hello","v":1,"app":"panel"}` | saluda al conectarse |
| `{"t":"set","id":"hs-peito","on":true}` | prende o apaga una función |
| `{"t":"state"}` | pide las funciones activas |
| `{"t":"ping"}` | comprueba que el juego sigue vivo |

## Mensajes del juego al panel

| Mensaje | Cuándo |
| --- | --- |
| `{"t":"hello","v":1,"game":"Free Fire","patch":"1.0"}` | respuesta al saludo |
| `{"t":"ack","id":"hs-peito","on":true}` | respuesta a `set` |
| `{"t":"state","on":["hs-peito"]}` | al conectar y después de cada cambio |
| `{"t":"pong"}` | respuesta a `ping` |

## Flujo

1. El panel queda reintentando la conexión cada 1,2 s mientras no hay juego.
2. Cuando Free Fire arranca con la dylib, el saludo `hello` dispara la ventana
   "INJETANDO" y en ~0,5 s el panel queda `CONECTADO`.
3. El panel manda un `set` por cada función que estaba activada; cada `ack`
   cambia la fila de APLICANDO a APLICADO.
4. Si el juego se cierra o se corta la conexión, el panel vuelve a "CONECTAR
   AL JUEGO" y limpia los estados aplicados.

Los ids (`hs-peito`, `hs-peito-antena`, `bala-magica-antena`, …) son los mismos
en `FF External/Models/PanelFunction.swift` y en `patch/src/Features.mm`.
