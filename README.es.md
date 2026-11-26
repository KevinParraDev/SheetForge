<p align="center">
  <img src="docs/icon.png" width="128" alt="Icono de SheetForge">
</p>

<h1 align="center">SheetForge</h1>

<p align="center">
  <b>Convierte frames de animación en un spritesheet listo para Unity — empaquetado, cortado y con pivotes — soltando y con un clic.</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white" alt="Swift 5.9">
  <img src="https://img.shields.io/badge/UI-SwiftUI-0A84FF" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Unity-2021.2%2B-000?logo=unity" alt="Unity 2021.2+">
  <a href="https://github.com/KevinParraDev/SheetForge/actions/workflows/build.yml"><img src="https://github.com/KevinParraDev/SheetForge/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <img src="https://img.shields.io/badge/licencia-MIT-green" alt="MIT">
</p>

<p align="center"><a href="README.md">Read in English</a></p>

![Espacio de trabajo de SheetForge: atlas animado, reproductor alineado al pivote y panel de exportación a Unity](docs/screenshot-workspace.png)

## Por qué

Los artistas suelen exportar las animaciones como PNG numerados. Llevarlos a Unity normalmente implica empaquetarlos
con otra herramienta, importarlos, abrir el Sprite Editor, cortarlos por cuadrícula, ajustar a mano cada pivote… y
repetirlo todo (rompiendo a menudo las referencias de las animaciones) cada vez que cambia el arte.

SheetForge es una app nativa de macOS que hace todo el proceso. Sueltas un `.zip`, una carpeta o varias imágenes,
ajustas la distribución con vista previa en vivo y guardas. Unity importa el PNG **ya cortado en sprites con sus
pivotes**, y volver a guardar actualiza el sheet **sin romper** las animaciones ni los prefabs que lo usan.

## Funciones

- **Acepta de todo** — un `.zip`, una carpeta o varias imágenes (PNG, JPG, TGA, PSD, HEIC…), sobre la ventana o el icono del Dock.
- **Orden de los frames** — natural (`frame_2` antes de `frame_10`), alfabético, el del zip o manual arrastrando.
- **Distribución** — cuadrícula (automática, columnas fijas o filas fijas) o empaquetado **MaxRects**.
- **Recorte de transparencia** — por frame o con un recuadro común. Los pivotes se recalculan sobre el frame *original*,
  así que las animaciones recortadas no tiemblan.
- **Lienzo** — ajustado al contenido con un tamaño máximo (opcionalmente potencia de 2) o tamaño fijo; margen y padding.
- **Pivotes** — presets (abajo centro para personajes, centro, esquinas…) o un pivote libre que arrastras con el ratón.
- **Vista previa en vivo**
  - Atlas que se reorganiza con animaciones de resorte al cambiar ajustes, con zoom, información al pasar el ratón y clic para inspeccionar.
  - Reproductor que alinea los frames por su pivote (si el personaje tiembla, el pivote está mal), con fps, ida y vuelta y
    papel cebolla, más una tira de frames reordenable.
- **Ajustes de importación de Unity** — PPU, filtro y compresión viajan con el sheet.
- **Integración con Unity en un clic** — detecta el proyecto Unity de la carpeta destino e instala o actualiza el importador.
- **IDs de sprites estables** — al volver a guardar, cada sprite conserva su ID por nombre: los `AnimationClip` y prefabs siguen funcionando.
- **Salida exacta al píxel** — los frames se copian con alfa sin premultiplicar, así los bordes suaves no se degradan.
- **Línea de comandos** para scripts y exportaciones en lote.

<p align="center">
  <img src="docs/screenshot-drop.png" width="720" alt="Zona para soltar">
</p>

## Cómo funciona

```mermaid
flowchart LR
    A[".zip · carpeta · imágenes"] --> B["FrameLoader<br/>decodifica a RGBA con vImage"]
    B --> C["Packer<br/>orden · recorte · cuadrícula / MaxRects · pivotes"]
    C --> D["SheetWriter<br/>PNG + chunk de metadatos sfMd"]
    D -->|"guardado dentro de Assets/"| E["AssetPostprocessor de Unity<br/>SheetForgeImporter"]
    E --> F["Sprite Mode: Multiple<br/>nombre_0 … nombre_N<br/>pivotes + IDs estables"]
```

1. **Decodificar** — cada frame se decodifica con Accelerate/vImage a RGBA de 8 bits con alfa sin premultiplicar y se calculan sus límites opacos.
2. **Empaquetar** — los frames se ordenan, se recortan si hace falta y se colocan en cuadrícula o con un empaquetador MaxRects
   (heurística de punto de contacto, poda incremental de rectángulos libres y búsqueda del lienzo más cuadrado que cabe).
3. **Escribir** — el sheet se codifica con ImageIO y se inserta un chunk PNG privado (`sfMd`, con su CRC32) justo después de `IHDR`.
   Lleva un JSON con cada sprite: rect, pivote normalizado, PPU, filtro y compresión. Los visores de imágenes lo ignoran y no hacen falta archivos extra.
4. **Importar** — un `AssetPostprocessor` de Unity lee solo los primeros chunks del PNG (para en `IDAT`), configura el importador de
   texturas y lo corta con `ISpriteEditorDataProvider`. Los IDs de los sprites se reutilizan por nombre y se escriben en la tabla
   nombre → file ID, que es lo que mantiene vivas las referencias. Si los metadatos no cambiaron, el importador no toca la textura,
   así se respetan los cambios hechos a mano en el Inspector.

El importador lleva su propio assembly definition, que solo compila si el proyecto tiene el paquete **2D Sprite**
(`versionDefines` + `defineConstraints`), así que instalarlo nunca rompe un proyecto.

## Aspectos técnicos

| Área | Qué demuestra |
|---|---|
| **Arquitectura SwiftUI** | Modelo observable en `@MainActor`, empaquetado en segundo plano con concurrencia estructurada (con debounce y cancelable), controles propios, `matchedGeometryEffect`, animaciones de resorte, arrastrar y soltar con `Transferable`. |
| **Algoritmos** | Empaquetado MaxRects, cálculo automático del lienzo, cálculo de pivotes con recorte, orden natural. |
| **Procesamiento de imagen** | Conversiones con Accelerate/vImage, composición con alfa sin premultiplicar, codificación con ImageIO, inserción de chunks PNG y CRC32 escritos a mano. |
| **Herramientas de editor en Unity** | `AssetPostprocessor`, `ISpriteEditorDataProvider`, `ISpriteNameFileIdDataProvider`, IDs de sprites estables, version defines en asmdef. |
| **Empaquetado** | Swift Package Manager + un script que arma y firma el `.app`, con un icono dibujado en Core Graphics. |
| **Herramientas** | Una CLI que comparte el mismo código que la app y un comando `snapshot` que dibuja la interfaz fuera de pantalla (así se hicieron estas capturas). |

SheetForge nació para la producción de un party game 2.5D hecho en Unity 6, y se usa en él.

## Requisitos

- macOS 14 Sonoma o posterior
- Xcode o la toolchain de Swift (Swift 5.9+) para compilar
- Unity 2021.2 o posterior con el paquete **2D Sprite** (probado con Unity 6)

## Compilar e instalar

```bash
git clone https://github.com/KevinParraDev/SheetForge.git
cd SheetForge
./build.sh --install    # compila build/SheetForge.app y la copia a ~/Applications
```

`./build.sh` sin argumentos solo compila la app en `build/`.

## Uso

1. Abre SheetForge y suelta tus frames (o pulsa **⌘O**).
2. Ajusta orden, distribución, recorte, lienzo, pivote y ajustes de Unity a la izquierda. El atlas y la animación se actualizan al momento.
3. En **Exportar**, elige una carpeta dentro de `Assets/` de tu proyecto Unity (se recuerda). Si el proyecto aún no tiene el
   importador, pulsa **Instalar**.
4. Ponle nombre al sheet y pulsa **Guardar spritesheet** (**⌘S**). Al volver a Unity, la textura se importa ya cortada.

Cuando el artista vuelva a exportar, pulsa **Recargar** (**⌘R**) y guarda otra vez: el sheet se actualiza y todas las referencias siguen funcionando.

| Atajo | Acción |
|---|---|
| ⌘O / ⌘R / ⌘S | Abrir · Recargar · Guardar |
| ⌘P | Reproducir / pausar la animación |
| ⌘[ / ⌘] | Frame anterior / siguiente |

## Línea de comandos

El mismo ejecutable funciona como CLI:

```bash
SF="build/SheetForge.app/Contents/MacOS/SheetForge"

"$SF" pack caminar.zip --out MiJuego/Assets/Sprites --trim frame --pivot bottomCenter --ppu 100
"$SF" pack frames/ --out MiJuego/Assets/Sprites --layout packed --pot
"$SF" pack f_1.png f_2.png f_3.png --out MiJuego/Assets/Sprites --name salto

"$SF" install-importer MiJuego              # instala el importador de Unity en un proyecto
"$SF" check MiJuego/Assets/Sprites          # ¿Unity cortará solo los sheets guardados aquí?
"$SF" inspect MiJuego/Assets/Sprites/caminar.png
```

`SheetForge --help` muestra todas las opciones.

## Estructura del proyecto

```
Sources/SheetForge/
├── Core/              # carga de frames, empaquetado, escritura del PNG, detección del proyecto Unity
├── UI/                # app SwiftUI: tema, controles, atlas, reproductor, panel de exportación
├── CLI.swift          # línea de comandos
└── main.swift         # punto de entrada: CLI o app
Unity/                 # el importador que se copia a los proyectos Unity (C# + asmdef)
Scripts/make_icon.swift
build.sh
```

## Próximos pasos

- Generar automáticamente el `AnimationClip` de Unity
- Vigilar una carpeta y reexportar al cambiar
- Extrusión de bordes para evitar sangrado de textura
- Exportar metadatos para otros motores

## Licencia

[MIT](LICENSE) © Kevin Parra

## Autor

**Kevin Parra** · Desarrollador Unity y artista de videojuegos · [@KevinParraDev](https://github.com/KevinParraDev)
