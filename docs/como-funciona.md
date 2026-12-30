# Cómo funciona el external

El external no le mete nada a Free Fire: se usa con el juego normal instalado.
Lo que hace es cambiar archivos dentro de la carpeta de datos del juego (como
el external de referencia x7lean, que reemplaza `Documents/contentcache/...`).
Para poder escribir en la carpeta de otra app sin jailbreak usa el escape de
sandbox **worse_query** (Taj C, GPL-3.0), que funciona en iOS 26.0 – 27.2.

## 1. El App Group es el puente

Una app normal está encerrada en su propio contenedor. El truco usa el
contenedor de un App Group que la app sí controla:

1. Toma `<App Group>/Library/Caches` y lo cambia por un symlink que apunta a la
   carpeta que se quiere abrir (`/var/mobile/Containers/Data/Application/<uuid>`).
2. Le pregunta a `containermanagerd` (funciones privadas `container_query_*` de
   `/usr/lib/system/libsystem_containermanager.dylib`) por el contenedor de ese
   App Group, parte `Library/Caches`.
3. El sistema responde con un "sandbox token" y `sandbox_extension_consume` le
   entrega al kernel; el permiso queda atado al destino del symlink.
4. Se borra el symlink y se vuelve a crear la carpeta `Caches`.

El resultado es un `handle` (un sandbox extension) que se suelta con
`sandbox_extension_release` cuando se termina.

## 2. Encontrar la carpeta del juego

- `WorseQuery.leakPaths` recorre los inodos con `fsgetpath` y devuelve las
  carpetas que cuelgan de `/var/mobile/Containers/Data/Application`.
- Por cada una se pide el escape y se lee el xattr
  `com.apple.containermanager.identifier`, que trae el bundle id dueño de la
  carpeta. Cuando dice `com.dts.freefireth` (o `...freefiremax`) esa es la
  carpeta del juego y se guarda para no volver a buscarla.
- Después, con el permiso puesto, se comprueba que exista
  `Documents/contentcache`: si no está, el juego no se ha abierto nunca.

## 3. Qué se reemplaza

Los parches de AIM del external de referencia son paquetes `.3105/.3106`
cifrados que contienen archivos de `contentcache` (por ejemplo
`Optional/ios/gameassetbundles/shaders...`,
`Optional/ios/optionalavatarres/gameassetbundles/optionalab_avatar_66...`, o
`Compulsory/ios/gameassetbundles/avatar/ assetindexer...`). Nuestro panel aplica
y restaura los mismos tipos de archivo, con copia de seguridad del original
antes de tocar nada.

## 4. Lo que pide la firma

- Un App ID explícito (no wildcard) con el App Group
  `group.com.ffexternal.app`.
- iOS 26.0 – 27.2 en el teléfono.

Si la firma no trae el App Group, `WorseQuery.consume` devuelve `-1` y la
pantalla CARPETA DEL JUEGO lo dice con esas palabras.
