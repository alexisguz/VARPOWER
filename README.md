# VARPOWER

App para iPhone que analiza la técnica de los tres levantamientos del powerlifting (sentadilla, press de banca y peso muerto) y valida si cada intento cumple las reglas técnicas de la IPF. Trabajo Final de Grado, Ingeniería en Software, Universidad Siglo 21.

El análisis corre completo en el teléfono: no hay servidor, no hace falta conexión y el video del atleta no sale del dispositivo.

## Qué hace

1. El atleta graba un video (con un modo guiado de realidad aumentada) o importa uno de la galería, lo recorta y carga el ejercicio y el peso.
2. La app detecta el cuerpo con Vision (12 articulaciones en sentadilla y peso muerto) o sigue los discos marcados por el atleta (press de banca).
3. Recorta el intento, aplica las reglas del levantamiento y emite un veredicto: **válido**, **nulo** o **incompleto** (cuando algo no se pudo medir).
4. Muestra el resultado con el esqueleto o el recorrido de la barra sobre el video, un gráfico del movimiento y la velocidad de la barra, y permite exportar el video con el análisis.

## Reglas que verifica

| Levantamiento | Reglas |
|---|---|
| Sentadilla | Profundidad (cadera bajo la rodilla) y rebote en el fondo |
| Press de banca | Pausa en el pecho, descenso durante la subida y glúteos apoyados |
| Peso muerto | Bloqueo de rodillas y control de la barra (se detecta si se suelta); avisa si la barra no vuelve a la plataforma |

## Tecnologías

Swift y SwiftUI, Vision, AVFoundation, ARKit y RealityKit, Core Data, Face ID (LocalAuthentication).

## Arquitectura

Cuatro capas, con el dominio en Swift puro:

| Capa | Carpeta | Responsabilidad |
|---|---|---|
| Presentación | `VARPOWER/Presentation` | Pantallas en SwiftUI y sus modelos de vista |
| Dominio | `VARPOWER/Domain` | Segmentación del intento, reglas IPF, veredicto y velocidad. No importa Vision |
| Integración | `VARPOWER/Integration` | Vision, AVFoundation y ARKit: cámara, extracción de poses, seguimiento de discos |
| Datos | `VARPOWER/Data` | Core Data, archivos del atleta y servicios de autenticación |

Como el dominio trabaja con un tipo propio (`Fotograma`) y no con los tipos de Vision, las reglas se prueban con datos armados a mano, sin cámara ni video.

## Requisitos

- Xcode 26 o superior
- iOS 26.2 o superior
- Un iPhone real para la captura con cámara y el modo guiado de realidad aumentada. El resto corre en el simulador.

## Compilar y correr las pruebas

```bash
xcodebuild test -project VARPOWER.xcodeproj -scheme VARPOWER \
  -destination "platform=iOS Simulator,name=iPhone 17 Pro" \
  -only-testing:VARPOWERTests CODE_SIGNING_ALLOWED=NO
```

El proyecto tiene 334 pruebas automáticas. Un workflow de GitHub Actions las corre en cada Pull Request hacia `main`.

## Alcance y límites del prototipo

- La sentadilla evalúa dos reglas (profundidad y rebote); no mide el bloqueo de rodillas ni el movimiento de los pies.
- La profundidad se calcula con los puntos articulares de cadera y rodilla que entrega Vision, no con la superficie del cuerpo.
- Los umbrales se calibraron con una cantidad acotada de videos propios.
- En press de banca el atleta debe marcar los discos y la cadera en un cuadro del video para poder obtener un veredicto válido.
- No hay sincronización en la nube ni historial entre dispositivos.

## Flujo de trabajo

- `main` siempre compila y pasa las pruebas.
- Cada cambio va en una rama (`feature/...`, `fix/...`) y entra a `main` por Pull Request.
