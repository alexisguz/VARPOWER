# CONTEXTO DEL PROYECTO VARPOWER

## 📋 RESUMEN EJECUTIVO

**Proyecto:** VARPOWER - Sistema de análisis de técnica en powerlifting usando Vision framework de iOS  
**Autor:** Alexis Guzmán  
**Tipo:** Trabajo Final de Grado (TFG)  
**Plataforma:** iOS (iPhone/iPad)  
**Lenguaje:** Swift  
**Frameworks principales:** Vision, AVFoundation, Core Data, SwiftUI

---

## 🎯 OBJETIVO DEL PROYECTO

Crear una aplicación iOS que permita a atletas de powerlifting grabar sus levantamientos y recibir feedback automático sobre si cumplen con las reglas técnicas de la International Powerlifting Federation (IPF).

---

## 🏗️ ARQUITECTURA DEL SISTEMA

```
┌─────────────────────────────────────────────────────────────┐
│                      CAPA DE PRESENTACIÓN                    │
│                         (SwiftUI)                            │
│  - Registro/Login                                            │
│  - Captura de video                                          │
│  - Visualización de resultados con overlay 2D                │
└─────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────┐
│                    CAPA DE INTEGRACIÓN                       │
│                    (AVFoundation + Vision)                   │
│  - Captura/Importación de video                              │
│  - Procesamiento con Vision (detección de pose)              │
│  - Traducción: VNHumanBodyPoseObservation → Fotograma       │
└─────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────┐
│                      CAPA DE DOMINIO                         │
│                    (Swift puro - sin deps)                   │
│  - Motor de Reglas IPF (ReglasIPF/)                          │
│    · TiposComunes.swift                                      │
│    · Geometria.swift                                         │
│    · ReglasSentadilla.swift                                  │
│    · ReglasBanca.swift                                       │
│    · ReglasPesoMuerto.swift                                  │
│    · MotorDeReglas.swift                                     │
└─────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────┐
│                     CAPA DE PERSISTENCIA                     │
│                        (Core Data)                           │
│  - Atleta, Video, Intento, Violacion, MetricaAnalisis       │
│  - ViolacionMapper (enum con valores asociados → 7 clases)  │
└─────────────────────────────────────────────────────────────┘
```

---

## 📦 ESTRUCTURA DE CARPETAS DEL PROYECTO

```
VARPOWER/                              # Raíz del repo
├── CONTEXT.md
├── VARPOWER.xcodeproj/
│
├── VARPOWER/                          # Target de la app (carpeta sincronizada con Xcode)
│   ├── App/
│   │   ├── VARPOWERApp.swift          # Entry point (@main)
│   │   └── RootView.swift             # Navegación principal
│   │
│   ├── Domain/
│   │   ├── Segmentacion/              # Recorte automático del intento (dominio puro)
│   │   │   ├── SegmentacionDeIntento.swift          # Algoritmo sobre una curva de altura
│   │   │   └── SegmentacionPorLevantamiento.swift   # Qué punto seguir en cada levantamiento + recortar()
│   │   └── ReglasIPF/                 # Motor de reglas (dominio puro)
│   │       ├── TiposComunes.swift     # NombreArticulacion, Fotograma, ViolacionRegla, etc.
│   │       ├── Geometria.swift        # Cálculos geométricos y temporales
│   │       ├── ReglasSentadilla.swift # Profundidad, rebote
│   │       ├── ReglasBanca.swift      # Banca por seguimiento: pausa, descenso, glúteos
│   │       ├── ReglasPesoMuerto.swift # Lockout, control
│   │       └── MotorDeReglas.swift    # Dispatcher principal
│   │
│   ├── Data/
│   │   ├── PersistenceController.swift      # Stack de Core Data (con cifrado)
│   │   ├── VARPOWER.xcdatamodeld/           # Modelo (Codegen: Manual/None)
│   │   ├── CoreData/                        # Clases manuales de las entidades
│   │   │   ├── Atleta / Video / Intento / MetricaAnalisis (+CoreDataClass, +CoreDataProperties)
│   │   │   ├── Violacion (+CoreDataClass, +CoreDataProperties)   # abstracta
│   │   │   └── Violacion<Tipo>+CoreData.swift                    # 7 subclases
│   │   └── Services/
│   │       ├── VideoService.swift        # Importar video: validar, guardar en disco, crear Video
│   │       ├── AuthService.swift         # Registro y login
│   │       ├── PasswordHasher.swift      # SHA256 + salt
│   │       ├── ValidationService.swift   # Validaciones de formularios
│   │       ├── AnalisisService.swift     # Persistencia/consulta de resultados del motor
│   │       └── ViolacionMapper.swift     # ViolacionRegla (enum) <-> entidades CD
│   │       (TODO: CapturaService para la cámara en vivo)
│   │
│   ├── Integration/                       # Capa de integración (AVFoundation + Vision)
│   │   ├── MuestreoDeFotogramas.swift    # Qué cuadros se analizan (tope de fps)
│   │   ├── TraductorDePose.swift         # Vision (JointName) -> Fotograma del motor
│   │   ├── ExtractorDePoses.swift        # Lee el video cuadro a cuadro + detector de pose (Vision)
│   │   ├── AlmacenDePoses.swift          # Guarda/recupera las posiciones de cada video (<id>.poses.json)
│   │   ├── SeguidorDeBanca.swift         # Sigue lo que el atleta marca (VNTrackObjectRequest)
│   │   ├── AlmacenDeBanca.swift          # Guarda marcas y trayectorias (<id>.banca.json)
│   │   ├── AlmacenDeRecorte.swift        # Recuerda el recorte de cada video (<id>.recorte.json)
│   │   └── AnalizarVideoService.swift    # Caso de uso: video -> Vision -> motor -> Core Data
│   │
│   └── Presentation/
│       ├── Screens/                  # Entrada, Inicio, Registro, Login, ImportarVideo (TODO: Captura, Resultado)
│       ├── Analisis/                 # Pantalla de análisis visual (video + esqueleto + curva)
│       │   ├── ModeloDeAnalisisVisual.swift   # Lógica pura: cuadro más cercano, marcas, veredicto
│       │   ├── Esqueleto.swift                # Huesos y conversión Vision -> pantalla
│       │   ├── GeometriaDelGrafico.swift      # Tiempo/altura <-> posición en el gráfico
│       │   ├── ReproductorDeAnalisis.swift    # AVPlayer + instante actual
│       │   ├── VideoConEsqueleto.swift        # Video con el esqueleto dibujado encima
│       │   ├── GraficoDeAnalisis.swift        # Curva, tramo, marcas, cursor (arrastrable)
│       │   └── AnalisisVisualView.swift       # La pantalla completa
│       ├── Banca/                    # Marcado (MarcarBancaView, PasoDeMarcado) y visor (ModeloDeBancaVisual, VideoConMarcas)
│       ├── Recorte/                  # SeleccionDeRecorte (lógica pura), RecortarVideoView, PrepararAnalisisView
│       ├── Components/               # AppTextField, PrimaryButton, DescripcionDeViolacion
│       └── Theme/                    # AppTheme
│
├── VARPOWERTests/
│   ├── ReglasIPFTests/               # Sentadilla, PesoMuerto (banca: BancaSeguimientoTests y BancaIntegracionTests)
│   ├── CoreDataModelTests.swift
│   ├── VideoServiceTests.swift
│   ├── IntegracionVisionTests.swift  # Muestreo, traducción, extractor (detector falso)
│   ├── SegmentacionDeIntentoTests.swift   # Curvas sintéticas: antes/después, temblor, repeticiones...
│   ├── AnalisisVisualTests.swift          # Almacén de poses, esqueleto, modelo y gráfico
│   ├── SentadillasRealesTests.swift       # Reglas contra posiciones REALES (DatosReales)
│   ├── AnalizarVideoServiceTests.swift
│   ├── VideosDePrueba.swift          # Genera videos reales (sin personas) para los tests
│   └── VARPOWERTests.swift
└── VARPOWERUITests/
```

---

## 🚀 ROADMAP DE DESARROLLO

### ✅ **COMPLETADO:**

1. **Sprint 1 - Autenticación y persistencia básica**
   - Registro de atletas (HU-001)
   - Login (HU-002)
   - Core Data stack con cifrado (`FileProtectionType.complete`)
   - Entidad `Atleta` completa

2. **Motor de Reglas IPF (dominio puro)**
   - `TiposComunes.swift`: tipos fundamentales (Fotograma, ViolacionRegla, ResultadoValidacion)
   - `Geometria.swift`: cálculos geométricos (ángulos, distancias) y temporales (velocidad, extremos)
   - `ReglasSentadilla.swift`: profundidad y rebote
   - `ReglasBanca.swift`: pausa, descenso al empujar y glúteos, sobre trayectorias seguidas (punto 12)
   - `ReglasPesoMuerto.swift`: bloqueo de rodilla y control al devolver
   - `MotorDeReglas.swift`: dispatcher
   - Tests de ejemplo para sentadilla

3. **Ampliación del modelo Core Data (Punto 1 del roadmap original)**
   - Entidades: `Video`, `Intento`, `MetricaAnalisis`
   - Jerarquía de `Violacion` (abstracta) con 6 subclases
   - `ViolacionMapper`: conversión bidireccional entre enum del dominio y entidades Core Data
   - `AnalisisService`: servicio de ejemplo para persistir y consultar análisis
   - Relación corregida: `Video (1) ↔ (1) Intento` (un video = un levantamiento)

4. **Métricas de violaciones** — cada violación guarda su valor medido (déficit de profundidad, desplazamiento de cadera, pausa real, velocidad pico), normalizado por la escala corporal. `ViolacionProfundidadInsuficiente.anguloReal` pasó a `deficitProfundidad` (migración liviana con `renamingIdentifier`).

5. **Importar video desde la galería** (Punto 2, parte 1) — `VideoService` + `ImportarVideoView`. `Video.urlLocal` guarda solo el nombre del archivo (la ruta del contenedor de iOS puede cambiar). Archivos con protección completa y fuera del backup de iCloud.

6. **Integración de Vision** (Punto 3) — implementada y **verificada en un iPhone 12 Pro** con un video real de sentadilla (los tests usan un detector falso, porque Vision no corre en el simulador) (ver "Limitaciones conocidas").
   - `ExtractorVision`: AVAssetReader + `VNDetectHumanBodyPoseRequest`, con tope de cuadros por segundo y orientación según la transformación del video.
   - `TraductorDePose`: `VNHumanBodyPoseObservation.JointName` → `NombreArticulacion`, descartando puntos de baja confianza (< 0.3).
   - `AnalizarVideoService`: video → Vision → motor de reglas → Core Data. Rechaza (sin guardar nada) si no se detecta al atleta o si el motor no puede medir las reglas.
   - Con varias personas en cuadro se elige a la de mayor confianza total.
   - Botón **Analizar** en la lista de videos.

7. **Recorte automático del intento** — el video ya NO necesita estar recortado. `segmentar()` busca en una curva de altura (la cadera en sentadilla; la barra —las muñecas— en press de banca y peso muerto) dónde empieza y termina el levantamiento, y las reglas se aplican solo a ese tramo:
   - Suaviza con mediana móvil (0.2 s), ubica el fondo/pico, mide el recorrido y toma como referencia la posición inicial.
   - **El extremo (fondo o pico) se elige por PROMINENCIA**, no por ser el punto más extremo de todo el video: es el que está rodeado de subidas a ambos lados. Un extremo en el borde del video (el atleta que camina hacia la barra, o que festeja saltando al final) tiene prominencia cero y no se confunde con el levantamiento.
   - **Inicio**: último momento dentro del 5% de la posición inicial antes del fondo. **Fin**: primer momento que llega a la banda de reposo FINAL, medida contra la menor de la altura inicial y la más alta que alcanzó del lado derecho (la posición final nunca es idéntica a la inicial). Margen de 0.2 s a cada lado.
   - Rechaza (sin guardar) si el recorrido es < 0.15 escalas corporales (`movimientoNoDetectado`) o si recupera menos del 70% del recorrido (`ascensoIncompleto`). Entre 70% y 85% lo acepta marcando `ascensoCompleto = false`.
   - Con varias repeticiones analiza la de mayor recorrido y avisa cuántas hubo (una repetición cuenta si su prominencia es al menos el 60% de la mejor; dos fondos son repeticiones distintas solo si entre ellos la curva subió de verdad).
   - Acepta un `rango` de segundos (el futuro recorte manual del atleta). El tramo se guarda en `Intento.inicioSegundos/finSegundos` y se muestra en el resultado.
   - **Flujo previsto: recorte manual primero, automático después.** El atleta saca a mano lo bruto (acomodar la barra, ponerse auriculares) y el automático afina el borde dentro de ese tramo. Por eso el `rango` se le pasa al **extractor**: Vision solo analiza ese tramo (más rápido y menos batería), y el filtro "¿apareció el atleta?" se mide dentro del rango, no sobre partes que el atleta ya descartó.
   - Caso real que motivó esto: sin recorte, el movimiento posterior al lockout se marcaba como "rebote en el fondo" (hay un test de regresión).

8. **Ícono de la app** — una "V" blanca con una barra y discos en el rojo de acento, sobre fondo oscuro. Tres variantes en `Assets.xcassets/AppIcon.appiconset` (normal, oscuro y monocromático para íconos tintados de iOS), de 1024×1024 sin transparencia.

9. **Pantalla de análisis visual** (el "overlay 2D" del roadmap) — el video con el esqueleto que detectó Vision dibujado cuadro a cuadro, y debajo la curva de la cadera (o la barra en banca) con el tramo analizado sombreado, el fondo/lockout y las violaciones marcadas, y un cursor que sigue el video (se arrastra para ir a cualquier momento). Controles: reproducir/pausar, velocidad (¼×, ½×, 1×), avance cuadro a cuadro, y un selector de levantamiento que recalcula todo. Se abre desde la pantalla de resultado (punto 14); el botón **Ver** de la lista queda para los análisis que no se completaron.
   - **Las posiciones se guardan** junto al video (`<id>.poses.json`, solo coordenadas, con protección completa y fuera del backup) apenas se extraen, **incluso si el análisis se rechaza**: sirven justamente para ver por qué. La pantalla lee ese archivo y recalcula el tramo y las reglas al abrirse, sin volver a pasar el video por Vision. Eliminar el video borra también ese archivo.
   - Esqueleto en verde dentro del tramo analizado y en gris fuera; puntos naranjas = Vision con poca confianza (< 0.5).
   - Videos analizados antes de esta función no tienen posiciones guardadas: hay que volver a analizarlos.

10. **Robustez con videos reales de peso muerto y banca** (a partir de dos videos reales que fallaban):
   - **Peso muerto sigue la barra** (muñecas) y no la cadera: la barra vuelve al piso al mismo nivel con el que empezó; la cadera termina a otra altura al bajar.
   - **Giro automático de la imagen** (`GiroAdicional`): Vision casi no detecta a un atleta ACOSTADO (confianza ~0.15 en hombros y caderas, porque se entrena con personas de pie). El extractor prueba 8 cuadros del video con la imagen sin girar y girada ±90°, y si girarla mejora claramente (≥ 1.25× y ≥ 0.5 de puntaje del torso) la usa; las posiciones se devuelven al encuadre original. En el video de banca la confianza de los hombros pasó de 0.2 a 0.7. Los cuadros de prueba se piden con tolerancia cero (si no, el generador devuelve cuadros clave repetidos).
   - **Control de la señal** (`huecoMaximoDeLaSenal`): si dentro del tramo hay un hueco de más de 0.5 s sin medir el punto que se sigue (un disco que tapa las muñecas, por ejemplo), el análisis se rechaza con `senalInterrumpida` y un mensaje que explica qué hacer, en vez de dar un veredicto con datos inventados.
   - **Reglas de banca rediseñadas** con lo que mostraron los datos reales: la **pausa** ya no mide la distancia a un "pecho" aproximado por el punto medio de los hombros (daba 0.5 escalas aun con la barra apoyada: la regla no podía cumplirse nunca) sino cuánto tiempo seguido la barra permanece a menos del 5% de su recorrido sobre su propio punto más bajo (el pecho es un tope mecánico). Los **glúteos** solo cuentan si la cadera SUBE (no si se desliza), medida sobre la curva suavizada y contra la mediana de los primeros cuadros (antes: distancia contra un solo cuadro, en cualquier dirección, y daba 0.12 aun con la cadera quieta).
   - Datos reales de prueba: `DatosRealesCompletos.swift` (peso muerto de frente y banca con el brazo tapado, 12 articulaciones a 15 fps, solo coordenadas).

11. **Control de la barra en peso muerto, según el reglamento** — el motivo de nulo de la IPF es "no permitir que la barra vuelva a la plataforma sin mantener el control con ambas manos, es decir: soltando la barra de las palmas de la mano". La regla anterior medía la VELOCIDAD de bajada (umbral 3.0, nunca calibrado) y anulaba levantamientos válidos con bajada rápida: se reemplazó. Como Vision no detecta la barra, se observa lo que hacen las muñecas:
   - **Nulo** (`.barraSoltada`): después de haber agarrado la barra en el piso (muñecas a menos de 1.0 escala sobre los tobillos y 0.5 bajo la cadera durante ≥ 0.5 s), las muñecas pasan más de 0.30 escalas POR ENCIMA de la cadera durante ≥ 0.3 s sin haber vuelto antes al piso. Con la barra agarrada eso es imposible. Calibrado con dos videos reales: máximo -0.08 en el válido y +0.81 en el nulo.
   - **Revisar** (`AdvertenciaRegla.barraNoVolvioALaPlataforma`): al final las muñecas quedan más de 0.35 escalas por encima de su altura inicial. No anula; se muestra "⚠️ Para revisar".
   - **Informativo:** la velocidad máxima de bajada se muestra en la pantalla visual y no afecta el veredicto (en el video real válido es 4.4; en el nulo, 0.5).
   - La suelta se busca ANTES de exigir un levantamiento completo (`evaluarIntento`, que ahora usan tanto el análisis como la pantalla visual; así la pantalla también rechaza la señal interrumpida). Si después de una suelta el atleta vuelve a agarrar la barra y completa un levantamiento limpio, cuenta ese (acomodarse con las manos arriba no anula).
   - Deuda técnica: la entidad `ViolacionCaidaIncontrolada` conserva el atributo `velocidadPico`, que ahora guarda la altura de las muñecas sobre la cadera (renombrarlo exige migrar el modelo). Las violaciones guardadas con la regla anterior conservan un número que era una velocidad: re-analizar esos videos. Las advertencias no se guardan en Core Data: se recalculan en la pantalla visual.

12. **Press de banca por seguimiento de objetos** (reemplaza a las reglas de banca basadas en la pose descritas en puntos anteriores).
   - **Por qué:** en cuatro videos reales casi de costado, Vision no detectó los hombros ni la cadera del atleta acostado (tampoco girando o recortando la imagen), y en el video con ayudante las poses que informó eran de la ayudante. En un video de 3/4 tampoco detectó hombros ni cadera. Los discos tapan las muñecas.
   - **Cómo:** el atleta elige un cuadro anterior a la bajada y marca tres cosas: disco cercano (imprescindible; su altura es la unidad de medida), disco del otro lado y cadera (opcionales). `SeguidorVision` las sigue con `VNTrackObjectRequest`. `evaluarBanca` recibe solo las trayectorias.
   - **Pausa:** la barra quieta en el pecho ≥ 1.0 s (se mueve menos del 3% de su recorrido, a menos del 8% sobre el fondo). No se cuenta el frenado. Solo usa el disco cercano. En el reglamento IPF 2026 (4.2, 8) se pide mantenerla quieta hasta la orden "Press" y no se encontró que fije una duración: 1 s es el criterio de la app.
   - **Descenso al empujar:** nulo si CUALQUIER disco baja más del 5% de su recorrido entre que deja el pecho y recupera el 95%. Es decisión del autor y es más estricta que el texto IPF 4.2.1 (5), que habla de toda la barra.
   - **Glúteos:** nulo si la cadera sube más del 7% del diámetro del disco respecto del bloqueo inicial, desde ahí hasta antes de guardar la barra.
   - **Resultado por regla:** cada regla de los tres levantamientos informa cumple / no cumple / no evaluable. Con alguna sin evaluar y sin faltas el intento es **incompleto** (no se declara válido). `datosInsuficientes` rechaza el análisis solo cuando no se pudo medir ninguna.
   - **Modelo de datos versión 2** (`VARPOWER 2.xcdatamodel`): entidad `ViolacionDescensoEnSubida` y atributo `Intento.reglasNoEvaluables`. Migración automática, con test.
   - **Calibración:** cuatro videos propios (pausa clara 1.1 s; tocar y subir 0.1 s; glúteo levantado, cadera +16%; descenso a propósito, 28% y 37%). Misma cámara y sesión, un ejemplo de cada falta. Marcando en el primer cuadro y con la barra arriba, con errores simulados de ±10 px, los veredictos finales coincidieron. La pausa es lo más sensible al marcado (una misma pausa midió entre 1.10 y 1.50 s) y los umbrales de pausa y glúteos se ajustaron con estos mismos datos: **falta validar con videos nuevos**.
   - Datos reales de prueba: `DatosRealesBanca.swift` (solo coordenadas).

13. **Recorte manual dentro de la app** — al elegir el levantamiento en **Analizar** se abre `RecortarVideoView`: vista previa, línea de tiempo con dos manijas, "Ver el tramo" y "Usar todo el video" (viene elegido el video entero, así que sin recortar es un solo toque). `PrepararAnalisisView` encadena recorte → marcado (solo banca) → análisis.
   - La lógica es un tipo puro (`SeleccionDeRecorte`): tramo mínimo de 2 s, manija más cercana al dedo, conversión posición ↔ segundos. Elegir el video entero equivale a no pasar rango.
   - El tramo se recuerda por video en `<id>.recorte.json` (`AlmacenDeRecorte`), sin cambiar el modelo de datos; se borra con el video. El video original no se modifica.
   - Sentadilla y peso muerto: el rango va a `analizar(rango:)`. Banca: el cuadro para marcar se elige dentro del tramo y el seguimiento termina en el final del recorte (`seguir(en:marcas:hasta:fpsMaximo:)`).
   - **El visor muestra solo el fragmento:** video, curva, cursor y avance cuadro a cuadro quedan dentro del recorte, y los tiempos se cuentan desde su comienzo (en el visor). Internamente siguen siendo los del video original (`FragmentoDeVideo`).
   - El visor usa el recorte **con el que se hizo ese análisis** (en `<id>.poses.json` o `<id>.banca.json`), no el último recordado. Los análisis de banca anteriores a este cambio no lo tienen: hay que volver a analizarlos para ver solo el fragmento.
   - Verificado en el simulador con un video de banca recortado de 4 a 10 s: válido, mismo levantamiento detectado (5.1–8.3 s del original; 1.2–4.3 s del fragmento), visor de 0 a 6 s que se detiene en el final, y recorte recordado. Sentadilla y peso muerto recortados no se probaron con Vision real (falta el iPhone).

14. **Pantalla de resultado para el atleta** (`ResultadoView`) — reemplaza al aviso emergente: se abre sola al terminar un análisis y con **Ver resultado** en la lista.
   - Veredicto (válido, válido con puntos para revisar, nulo o incompleto) con ícono y texto, no solo color. Secciones: avisos, qué falló (medición, consejo y "Ver este momento"), sin evaluar (cómo medirlo) y reglas cumplidas. Un solo botón principal: ver el video, o volver a analizar si quedó incompleto o no hay video de ese resultado.
   - **Modelo de datos versión 3** (`VARPOWER 3.xcdatamodel`): atributo opcional `Intento.detalle` (JSON, `DetalleDelResultado`) con el estado de cada regla, los avisos, las repeticiones y si el ascenso se completó. Migración automática, con test. Los análisis anteriores muestran veredicto y faltas, **sin dar ninguna regla por cumplida**, y piden volver a analizar.
   - `VideoDelResultado` recalcula lo guardado para el visor y lo compara con el resultado (tramo y reglas incumplidas). Si no coincide (p. ej. un intento posterior rechazado) no ubica faltas y lo aclara.
   - Diseño revisado con la skill `ui-ux-pro-max`: contraste ≥ 4,5:1, zonas táctiles ≥ 44 pt, estilos de texto de iOS (con tamaños de accesibilidad los botones se desplazan con el contenido).
   - Los consejos (`TextosDeResultado.swift`) fueron revisados por el autor. El "al menos un segundo" de la pausa en el pecho es un límite de la app, no del reglamento (ahí manda la orden del juez).
   - Verificado en el simulador: base anterior migrada, análisis sin detalle, banca nulo por pausa corta con una regla sin evaluar, "Ver este momento", "Volver a analizar" y texto grande. Sin probar: sentadilla y peso muerto con Vision real, y VoiceOver.

15. **Sistema de diseño y pantallas de acceso** (PR #15) — la skill `ui-ux-pro-max` aplicada a Entrada, Inicio de sesión y Registro. Componentes compartidos: `PrimaryButton` (relleno), `SecondaryTextButton` (44 pt), `AppTextField` (etiqueta visible, error con ícono, ojo para la contraseña), `MarcaVarpower`. Tres rojos con rol propio en `AppTheme`: `accent` (bordes), `textoDeAcento` (texto, ≥ 4,5:1) y `botonPrincipal` (relleno con letra blanca). Credenciales incorrectas: mensaje único (no revela si el correo existe).
16. **Inicio con historial** (`InicioView`) — reemplaza al placeholder y a la antigua pantalla de importar: resumen (intentos, válidos, nulos), filtros por levantamiento, lista de videos con su veredicto y los kilos, y el botón **Analizar un video**, que abre directo el selector de la galería. Recorrido: galería → datos del levantamiento (kilos y levantamiento, `DatosDelLevantamientoView`) → recorte (y marcado en banca) → análisis → resultado.
   - **Modelo de datos versión 4** (`VARPOWER 4.xcdatamodel`): atributo opcional `Video.pesoKg` (kilos intentados; `pesoEnKilos` como `Double?`). Migración automática, con test. Los videos anteriores no tienen peso.
   - `ModeloDeInicio` / `FilaDelHistorial` / `PesoDelLevantamiento` (sin SwiftUI, con tests). Eliminar un video: deslizar, mantener apretado o la acción de VoiceOver, siempre con confirmación.
   - **Editar el peso** de un video ya importado: deslizar la fila → **Editar peso**, o mantenerla apretada, o la acción de VoiceOver (`EditarPesoView`, `VideoService.actualizarPeso`). Sirve también para videos sin peso.
17. **Captura en vivo con la cámara** — Inicio tiene **Grabar video** (principal) y **Elegir de la galería** (secundario). `CapturaView` abre la cámara trasera (1080p, 30 fps, vertical, con audio, sin límite de duración), con una guía rectangular punteada, cronómetro, selector de lente (0,5×/1×/3×, según el iPhone) y botón para voltear a la cámara frontal. Sin cuenta regresiva. Sin permiso o sin cámara muestra una pantalla explicativa (Abrir Ajustes / galería). Cerrar a mitad de una grabación la descarta. Luego sigue el mismo recorrido: datos del levantamiento → recorte → análisis → resultado.
   - Piezas: `ControlDeCaptura` (listo/grabando, puro, con tests), `CamaraDeCaptura` (AVCaptureSession + AVCaptureMovieFileOutput), `ModeloDeCaptura`, `VistaPreviaDeCamara`. Info.plist: `NSCameraUsageDescription` y `NSMicrophoneUsageDescription`.
   - **Sin verificar en iPhone todavía**: el simulador no tiene cámara (solo se probó la pantalla "sin cámara").

18. **Rediseño de Recortar, Marcar banca y Visor de análisis** — mismo sistema de diseño que las pantallas de acceso e Inicio: encabezado compartido (`EncabezadoDePantalla`: título blanco + botón de salida de 44 pt, en lugar de títulos y botones en rojo `accent`, que no llegaban a 4,5:1), letras más grandes (adiós `caption`/`footnote` en lo importante), todos los botones de al menos 44 pt, rótulos de VoiceOver en los controles del visor y en el selector de momento, las manijas del recorte se ajustan con VoiceOver (de a 0,5 s) y el paso de marcado muestra el color del recuadro junto a su nombre.

19. **Registro en seis pasos y recuperar contraseña** — pasos: datos de acceso → sexo → fecha de nacimiento (ruedas de día/mes/año, muestra la edad; mínimo 14 años) → altura (cm o pies y pulgadas, ruedas) y peso (kg o lb) → **mejores levantamientos** (sentadilla, peso muerto y press de banca; **se puede omitir**) → **sobre vos** (usuario, presentación de hasta 160 caracteres, nacionalidad; **se puede omitir**). Cabecera con botón de volver, barra de progreso y **Omitir** en los dos pasos opcionales. Mismos colores del sistema de diseño.
   - Primer paso: nombre y apellido se guardan con la primera letra en mayúscula; al continuar se verifica que el **correo no esté ya registrado**; la contraseña muestra la lista de requisitos que se va tildando y **deja de marcarse en rojo apenas los cumple**.
   - Lógica sin SwiftUI en `ModeloDeRegistro` (con `RegistroTests`), conversiones en `Medidas`, países en `Paises`. Los pesos y la altura se guardan siempre en kg y cm; `usaLibras` solo recuerda la unidad elegida.
   - **Modelo de datos versión 5** (`VARPOWER 5.xcdatamodel`): `Atleta` suma opcionales `alturaCm`, `usuario`, `bio`, `nacionalidad`, `mejorSentadillaKg`, `mejorPesoMuertoKg`, `mejorBancaKg` y `usaLibras` (por defecto NO). Migración automática. `AuthService.registrarAtleta(... perfil: PerfilDelAtleta)`, `correoYaRegistrado`, `usuarioYaRegistrado` (el usuario es único).
   - **Recuperar contraseña** (`RecuperarContrasenaView`, enlace en el login): **está simulada**. La app no tiene servidor de correo, así que pide el correo y muestra "te enviamos un enlace" (igual exista o no la cuenta) sin enviar nada ni cambiar ninguna contraseña. Queda lista para conectarla a un servicio de correo.
   - Pendiente: ver y editar estos datos del perfil después del registro (hoy solo se cargan al registrarse).
20. **Video en la pantalla de bienvenida** — `EntradaView` muestra arriba, de borde a borde, un video en bucle **sin sonido** (`Resources/VideoDeBienvenida.mp4`, 3,7 MB, la pista de audio se sacó del archivo), fundido con el fondo; debajo siguen "Bienvenido a VARPOWER", la frase y **Comenzar**. Con "Reducir movimiento" activado o con la app en segundo plano el video queda quieto. Componente: `VideoEnBucle`. **Ojo con los derechos:** el video salió de un TikTok de una competencia (con logos de la IPF y de terceros); conviene reemplazarlo por uno propio o con permiso antes de publicar.
21. **Logo nuevo en la app** — `MarcaVarpower` usa ahora el mismo dibujo del ícono (una V blanca atravesada por una barra roja con discos) en lugar del símbolo genérico de pesas. Está hecho con formas de SwiftUI (`LogoVarpower`), así que se ve nítido a cualquier tamaño y crece con el tamaño de letra del sistema. Aparece en Entrada, Inicio de sesión e Inicio.
22. **Esqueleto nuevo, ángulos, recorrido de la barra y velocidad** (inspirado en LIFT APP):
   - **Esqueleto**: círculos chicos huecos (sin relleno, naranja si la confianza es baja) y líneas finas. Muestra los **ángulos de cadera** (hombro–cadera–rodilla) **y rodilla** (cadera–rodilla–tobillo), sin tobillo, en el lado más visible (`MedidorDeAngulos`, corregido por la proporción del video).
   - **Marcado circular del disco**: en sentadilla y peso muerto, tras recortar, se toca el centro del disco y se arrastra al borde (`GeometriaDeMarcado.cajaCircular`); es **omitible** (se analiza igual, sin recorrido ni velocidad). En banca el disco cercano sigue siendo obligatorio y también es circular.
   - **Recorrido de la barra** (centro del disco, `RecorridoDeLaBarra`) dibujado en el visor. En sentadilla y peso muerto se guarda en `<id>.disco.json` (`AlmacenDeBanca.deDisco`); en banca sigue en `<id>.banca.json`. El seguimiento corre a 60 fps.
   - **Velocidad media concéntrica en m/s** (`MedidorDeVelocidad`): escala del disco de 450 mm. Peso muerto: del despegue al bloqueo; sentadilla y banca: del punto más bajo al más alto. También pico y duración. Se muestra en vivo, como insignia al llegar al bloqueo, en la tarjeta del resultado y en el historial ("100 kg · 0,29 m/s").
   - **Se guarda** como filas `MetricaAnalisis` (`velocidad_media_concentrica`, `velocidad_pico`, `tiempo_concentrico`); no hizo falta migrar el modelo.
   - **Captura**: aviso translúcido "Usá un trípode" y **60 fps por defecto** (1080p; cae a 30 si el iPhone no lo permite), con etiqueta de fps. En videos importados se muestra los fps y se recomienda 60 (`LectorDeCuadros`, ≥ 50 se da por bueno).
   - Tests: `VelocidadYAngulosTests`. **Sin verificar en iPhone**: Vision no corre en el simulador (poses, seguimiento, ángulos, recorrido y velocidad), ni la cámara a 60 fps. La precisión de la velocidad asume trípode y cámara de costado.
23. **Resultado y visor rediseñados, gráfico movible y exportar** — `ResultadoView`: portada con un cuadro del video (abre el análisis) y el veredicto encima, fila de métricas (peso, media, pico, subida) y las tarjetas de siempre. `AnalisisVisualView` es ahora **video a pantalla completa** con botones flotantes y el gráfico de altura en una tarjeta **semitransparente que se mueve** (asa de arriba) **y se agranda o achica pellizcando** (0,6× a 1,8×). **Exportar** (ícono de compartir en ambas pantallas): `ExportadorDeVideo` genera un video nuevo, solo con el tramo analizado, con el esqueleto, ángulos, barra, velocidad y el gráfico (donde lo dejó el usuario) dibujados cuadro a cuadro (`CapaDeExportacion` + `ImageRenderer` + `AVMutableVideoComposition`), y abre la hoja de compartir (WhatsApp, etc.). Con progreso y botón Cancelar. Test: `ExportacionDelAnalisisTests` (video sintético). **Sin verificar en iPhone**: con un análisis real, tiempo de exportación y cómo se ve.

24. **Modo guiado con realidad aumentada** (rama `feature/modo-guiado-ar`) — botón **Modo guiado (AR)** en la pantalla de grabar. ARKit (`ARWorldTrackingConfiguration`) maneja la cámara y permite tocar el piso para marcar dónde se para el atleta (círculo y flecha para quedar de costado, con la distancia; ideal 2,5–3 m). Vision, el mismo detector del análisis, lee esos cuadros unas 10 veces por segundo, dibuja el esqueleto y avisa qué parte no se ve (`EncuadreDelAtleta`; alcanza con un lado del cuerpo; en banca no se evalúa). El video se graba limpio con `AVAssetWriter` (16:9, en vertical, como la cámara normal) y sigue el recorrido de siempre. No tiene lentes 0,5×/3× ni cámara frontal; la cámara normal no cambió. Tests: `EncuadreDelAtletaTests`. **Sin probar en iPhone** (en el simulador no hay ARKit).

### ⏳ **PENDIENTE:**

7b. **Captura en vivo con la cámara** (Punto 2, parte 2) — solo se puede probar en un iPhone físico.

9. **Conectar todo** (Punto 5)
   - Flujo completo: captura → análisis → persistencia → visualización (`ResultadoView`)

### ⚠️ **Limitaciones conocidas**

- **Vision no funciona en el simulador de iOS**: `VNDetectHumanBodyPoseRequest` falla con "Unable to setup request" (probado con imagen estática, CPU forzada y otras revisiones). El análisis real solo se puede probar en un iPhone físico. La app muestra un mensaje claro en ese caso, y los tests usan un detector falso.
- **El CI (GitHub Actions) tampoco puede ejecutar Vision**, por la misma razón (corre en simulador).
- **Press de banca:** si el seguidor se queda pegado a otra cosa puede no avisar: hay que mirar los recuadros en el visor. Un descenso en el último 5% del recorrido no se detecta. No se evalúan las órdenes del árbitro, los codos por debajo del hombro, los pies ni el bloqueo de codos. Probado en Mac, simulador (el seguimiento sí funciona ahí) y en el iPhone del autor.
- **Peso muerto filmado de frente**: el recorte funciona, pero el ángulo de la rodilla (regla del bloqueo) NO se puede medir de frente (cadera-rodilla-tobillo quedan alineados: ~180° siempre, así que la regla nunca falla). Para peso muerto hay que filmar de costado.
- **Barra soltada (peso muerto)**: solo se detecta si las manos terminan por encima de la cadera. Soltar la barra y dejar los brazos colgando, o soltarla a pocos centímetros del piso, no se distingue con la pose del cuerpo: haría falta detectar la barra (trabajo futuro). Calibrada con un solo video nulo y uno válido, ambos de frente.
- Las reglas de banca están calibradas con cuatro videos de un solo atleta (punto 12).

### 🎥 **Cámara recomendada**

- **Sentadilla y peso muerto**: de costado, a la altura de la cadera, a 2.5-3 m, con el atleta ocupando al menos la mitad del alto del cuadro y el cuerpo completo a la vista.
- **Press de banca**: casi de costado, girada apenas hacia los pies para que se vean los dos discos; cámara quieta (trípode) y sin zoom; ningún parante tapando los discos. Puede haber un ayudante: la banca no usa la pose. Marcar con la barra arriba y antes de bajarla.
- Celular quieto (apoyado o en trípode), buena luz, ropa que contraste con el fondo.
- Los umbrales de las reglas y de la segmentación (rebote 5%, banda de reposo 5%, recorrido mínimo 0.15, margen 0.2 s) se calibraron con DOS videos reales de sentadilla (uno válido y uno con rebote). Falta calibrar con más casos y con profundidad insuficiente real. Con ruido de ±3% sobre un tramo plano, la medición del rebote queda al límite (4.9% contra 5%).
- Swift 6.2 con aislamiento MainActor por defecto: guardar closures `async` como propiedades produjo un segfault con AVFoundation; se usan protocolos (`MedidorDeVideo`, `ExtractorDePoses`, `DetectorDePose`).

---

## 📐 MODELO DE DATOS (Core Data)

### **Entidades y relaciones:**

```
Atleta (1) ───< (N) Video (1) ──── (1) Intento
                                        ├──< (N) MetricaAnalisis
                                        └──< (N) Violacion (abstracta)
                                                  ├── ViolacionProfundidadInsuficiente
                                                  ├── ViolacionReboteEnFondo
                                                  ├── ViolacionGluteosLevantados
                                                  ├── ViolacionFaltaPausa
                                                  ├── ViolacionRodillaNoExtendida
                                                  ├── ViolacionCaidaIncontrolada
                                                  └── ViolacionDescensoEnSubida   (modelo v2)
```

### **Decisión de diseño: Opción B (7 subclases de Violacion)**

**Motivación:** Permitir queries SQL nativas sobre valores específicos de violaciones (ej: "ángulo promedio en profundidad insuficiente").

**Trade-off aceptado:** Mayor complejidad del modelo a cambio de queries más simples y análisis estadísticos directos en Core Data.

**Alternativa descartada (Opción A):** Serializar el enum completo como JSON (más simple, pero sin queries SQL nativas).

---

## 🔐 SEGURIDAD Y PRIVACIDAD

### **Medidas implementadas:**

1. **Cifrado de datos en reposo:**
   - Core Data configurado con `FileProtectionType.complete`
   - Usa el Secure Enclave del dispositivo iOS
   - Datos inaccesibles cuando el dispositivo está bloqueado

2. **Hashing de contraseñas:**
   - SHA256 con salt aleatorio (vía `PasswordHasher`)
   - Nunca se guarda en texto plano

3. **Arquitectura offline-first:**
   - Vision procesa on-device (sin dependencia de internet)
   - Sin backend central (cero riesgo de filtración de servidor)
   - Resiliencia ante cortes de servicio

4. **Privacidad del desarrollador:**
   - Los datos viven solo en el dispositivo del usuario
   - El desarrollador no tiene acceso técnico a datos de usuarios

5. **Cumplimiento normativo:**
   - Compatible con GDPR (derecho al olvido: borrar app = borrar datos)
   - Ley 25.326 Argentina de Protección de Datos Personales

### **Scripts de defensa de tesis:**

**Cifrado:**
> "Implementé cifrado completo de la base de datos con FileProtectionType.complete, que usa el Secure Enclave del dispositivo. Es la práctica recomendada por Apple Security Guide y cumple con GDPR y la Ley 25.326."

**Offline:**
> "La app funciona 100% offline. Vision procesa on-device, Core Data es local, no hay dependencias de red. Esto es una ventaja sobre sistemas cloud que fallarían sin internet."

**Privacidad del admin:**
> "No hay backend central. Los datos viven solo en el dispositivo del usuario, y yo como desarrollador no tengo acceso técnico a ellos. Si en el futuro se agrega sincronización, se usará cifrado end-to-end."

---

## 🧪 MOTOR DE REGLAS IPF - DOCUMENTACIÓN TÉCNICA

### **Tipos fundamentales:**

```swift
enum NombreArticulacion: Hashable, CaseIterable {
    case hombroIzquierdo, hombroDerecho
    case codoIzquierdo, codoDerecho
    case muñecaIzquierda, muñecaDerecha
    case caderaIzquierda, caderaDerecha
    case rodillaIzquierda, rodillaDerecha
    case tobilloIzquierdo, tobilloDerecho
}

struct Fotograma {
    let timestamp: TimeInterval
    let puntos: [NombreArticulacion: CGPoint]
    let confianzas: [NombreArticulacion: Double]
}

enum TipoLevantamiento: String {
    case sentadilla
    case pressBanca
    case pesoMuerto
}

enum ViolacionRegla: Equatable {
    case datosInsuficientes
    case profundidadInsuficiente(deficit: Double)        // fracción de la escala corporal
    case reboteEnFondo
    case gluteosDespegados(diferenciaAltura: Double)     // fracción del diámetro del disco
    case sinPausaEnPecho(tiempoReal: Double)             // segundos
    case bloqueoIncompleto(anguloDetectado: Double)      // grados
    case barraSoltada(alturaSobreLaCadera: Double)       // escalas corporales
    case descensoEnLaSubida(caida: Double, ladoLejano: Bool)  // fracción del recorrido
}

enum EstadoDeRegla { case cumple, noCumple(ViolacionRegla), noEvaluable }

struct ResultadoValidacion {
    let reglas: [EvaluacionDeRegla]          // una por regla
    var advertencias: [AdvertenciaRegla]
    var fotogramasDestacados: [Fotograma]
    // calculados: violaciones, veredicto (.valido / .nulo / .incompleto), esValido
}
```

### **Reglas implementadas:**

#### **Sentadilla:**
1. **Profundidad:** La cadera debe descender por debajo de la parte superior de la rodilla
   - Implementación: busca el frame más bajo y mide `(cadera.y - rodilla.y) / escalaCorporal`; negativo = profundidad ok
   - Violación: `.profundidadInsuficiente(deficit:)` (distancia vertical normalizada por la escala corporal; si ambos lados son medibles se informa el más cercano a cumplir)

2. **Rebote:** No debe haber movimiento descendente durante el ascenso (`medirReboteDeLaCadera` + `verificarRebote`)
   - Implementación (robusta al temblor de Vision): suaviza la cadera con una mediana de 0.12 s; después del fondo mide la bajada **desde el punto más alto alcanzado** (no cuadro a cuadro); y solo mira el **ascenso**, hasta que la cadera vuelve a la altura de pie (banda del 5%). Lo que pasa después del lockout no cuenta.
   - Tolerancia: 5% de la distancia hombro-cadera. Calibrada con dos videos reales: uno válido (peor caída 0%) y uno con rebote real (peor caída ~21-24%), así que cualquier valor entre ~3% y ~20% funciona; 5% es conservador. Falta ver rebotes más chicos.
   - Violación: `.reboteEnFondo`
   - Historia: la primera versión comparaba cuadro contra cuadro (3%) sobre datos crudos. Con dos videos reales falló en AMBOS sentidos: marcaba como rebote el balanceo de un atleta ya de pie (falso positivo) y NO detectaba un rebote real, porque era una bajada gradual que nunca llegaba al 3% entre dos cuadros (falso negativo). Hay un test (`SentadillasRealesTests`) que lo documenta.
   - Datos reales de prueba: `VARPOWERTests/DatosReales.swift` guarda solo las COORDENADAS de las articulaciones de esos dos videos (sin imágenes ni video), tal como las entrega el extractor.

#### **Press de Banca:** (sobre el seguimiento de discos y cadera; ver el punto 12)
1. **Pausa en el pecho:** barra quieta ≥ 1.0 s → `.sinPausaEnPecho(tiempoReal:)`
2. **Sin descenso al empujar:** ningún disco baja > 5% de su recorrido → `.descensoEnLaSubida(caida:ladoLejano:)`
3. **Glúteos en el banco:** la cadera no sube > 7% del diámetro del disco → `.gluteosDespegados(diferenciaAltura:)`

#### **Peso Muerto:**
1. **Bloqueo completo:** Rodillas y cadera totalmente extendidas
   - Implementación: busca el pico de altura de cadera, ahí mide ángulo de rodilla ≥170°
   - Violación: `.bloqueoIncompleto(anguloDetectado: Double)`
   - **Corrección documentada:** El lockout no es el último frame del video

2. **Control de la barra:** no se puede soltar la barra de las palmas antes de que vuelva a la plataforma (la velocidad de bajada no es motivo de nulo)
   - Implementación: `detectarSueltaDeBarra` (nulo) y `verificarRegresoALaPlataforma` (revisar); ver el punto 11
   - Violación: `.barraSoltada(alturaSobreLaCadera:)` (en escalas corporales; umbral 0.30)

### **Sistema de coordenadas de Vision:**

⚠️ **IMPORTANTE:** Vision usa coordenadas normalizadas donde:
- Origen (0, 0) está en la **esquina inferior izquierda**
- **Y crece hacia ARRIBA**
- **Esto es inverso a UIKit/SwiftUI**

Por eso `estaPorDebajoDe(_:)` compara con `<` (no `>`).

### **Aproximaciones conocidas:**

**Puntos derivados (sin detección de objetos):**
- `puntoBarra()`: promedio de muñecas (peso muerto; la banca sigue el disco)
- `puntoPecho()`: estimado como 70% de la distancia hombro-cadera desde el hombro
- `escalaCorporal()`: distancia hombro-cadera (como unidad relativa de medida)

**Implicación:** en banca la barra se sigue como objeto (el atleta marca el disco). En peso muerto sigue aproximada por las muñecas.

---

## 🧩 MAPPER DE VIOLACIONES (ViolacionRegla ↔ Core Data)

### **Problema:**
Core Data no soporta enums con valores asociados nativamente.

### **Solución (Opción B - 7 subclases):**

```swift
ViolacionRegla (enum dominio)  ←→  ViolacionMapper  ←→  7 subclases de Violacion (Core Data)

.profundidadInsuficiente(0.25) ←→  ViolacionProfundidadInsuficiente { deficitProfundidad: 0.25 }
.reboteEnFondo                 ←→  ViolacionReboteEnFondo { }
.gluteosDespegados(0.18)       ←→  ViolacionGluteosLevantados { diferenciaAltura: 0.18 }
.sinPausaEnPecho(0.4)          ←→  ViolacionFaltaPausa { tiempoReal: 0.4 }
.bloqueoIncompleto(165.0)      ←→  ViolacionRodillaNoExtendida { anguloReal: 165.0 }
.barraSoltada(0.8)             ←→  ViolacionCaidaIncontrolada { velocidadPico: 0.8 }  // ver deuda técnica, punto 11
.descensoEnLaSubida(0.28,false) ←→ ViolacionDescensoEnSubida { caida: 0.28, ladoLejano: false }
```

### **Uso:**

```swift
// Persistir violaciones del motor de reglas
ViolacionMapper.persistirViolaciones(
    resultado.violaciones,
    context: context,
    intento: intento
)

// Recuperar violaciones como enum del dominio
let violaciones: [ViolacionRegla] = ViolacionMapper.violacionesDeDominio(intento.violaciones)
```

---

## 🔄 FLUJO COMPLETO (cuando esté terminado)

```
1. Usuario graba video (AVFoundation)
   ↓
2. Video se guarda en disco + entidad Video en Core Data
   ↓
3. Vision procesa el video frame por frame
   ↓
4. Traductor convierte VNHumanBodyPoseObservation → [Fotograma]
   ↓
5. MotorDeReglas.validar(tipo, fotogramas) → ResultadoValidacion
   ↓
6. AnalisisService.guardarAnalisis(resultado, video, tipo)
   ↓
7. Se persiste Intento + Violaciones + Métricas
   ↓
8. ResultadoView muestra:
   - ✅ / ❌ Válido / Inválido
   - Lista de violaciones con detalles
   - Video con overlay 2D (esqueleto + marcadores de violaciones)
```

---

## ⚠️ ESTADO ACTUAL DEL PROYECTO

### **Compilación:**

✅ El proyecto compila (resuelto el 08/10/2026). La causa era que el modelo `.xcdatamodeld` real solo tenía `Atleta` con Codegen "Class Definition", lo que duplicaba la clase manual. Ahora el modelo completo (11 entidades) está en `VARPOWER/Data/VARPOWER.xcdatamodeld` con Codegen Manual/None. Además, `Atleta` ganó el campo `id` (UUID).

### **Tests:**

✅ 258 tests: reglas IPF, segmentación, recorte manual, pantalla de resultado, banca por seguimiento (sintética y real), Core Data y migración, servicios de análisis y marcado. Los de Core Data corren en el hilo principal y en serie (`@MainActor`, `.serialized`).

**Nota:** `AnalisisService.intentosConProfundidadInsuficiente` consulta la subclase `ViolacionProfundidadInsuficiente` directamente (`@type` no es válido en predicados de Core Data).

---

## 📚 RECURSOS Y REFERENCIAS

### **Documentación técnica:**
- Apple Vision Framework: https://developer.apple.com/documentation/vision
- Core Data Programming Guide: https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreData/
- AVFoundation Programming Guide: https://developer.apple.com/av-foundation/

### **Reglas IPF:**
- Technical Rules Book: https://www.powerlifting.sport/rules/codes/info/technical-rules

### **Patrones de diseño aplicados:**
- **Clean Architecture:** Separación de capas (dominio, datos, presentación)
- **Repository Pattern:** `AnalisisService` abstrae Core Data del dominio
- **Mapper Pattern:** `ViolacionMapper` traduce entre capas
- **Dependency Injection:** `PersistenceController` inyectado vía `@Environment`

---

## 🎓 NOTAS PARA LA DEFENSA DEL TFG

### **Preguntas anticipadas y respuestas:**

**P: ¿Por qué no usaste machine learning para detectar violaciones?**
> R: Las reglas IPF son determinísticas y basadas en geometría (ángulos, posiciones). Un modelo de ML sería over-engineering y menos interpretable. La aproximación basada en reglas es más mantenible y auditable.

**P: ¿Qué precisión tiene Vision para detectar articulaciones?**
> R: Vision alcanza ~95% de precisión en condiciones óptimas (buena iluminación, cámara estable). Para este TFG, asumimos condiciones controladas (gimnasio con buena luz). En producción se debería validar cada fotograma por confianza (≥0.5).

**P: ¿Cómo manejas videos de mala calidad?**
> R: El motor retorna `.datosInsuficientes` si no detecta las articulaciones necesarias. La UI debería mostrar un mensaje: "No se pudo analizar el video. Intenta con mejor iluminación y un ángulo lateral claro."

**P: ¿Por qué 7 entidades para Violacion en vez de JSON?**
> R: Para permitir análisis estadísticos directos en Core Data (ej: "¿cuál es el ángulo promedio que alcanzan mis atletas en sentadilla?"). Si solo necesitara persistir el resultado, usaría JSON (Opción A).

**P: ¿Qué pasa si la IPF cambia las reglas?**
> R: El motor está modularizado por levantamiento. Cambiar una regla solo requiere modificar una función en el archivo correspondiente (ej: cambiar el umbral de 170° a 175° en `verificarBloqueoRodilla`).

**P: ¿Esta app reemplaza a los árbitros?**
> R: No. Es una herramienta de entrenamiento para atletas. Los árbitros oficiales siguen siendo necesarios en competencia. Esta app ayuda a detectar errores técnicos durante la preparación.

---

## 📝 TODOs DOCUMENTADOS EN CÓDIGO

### **Motor de reglas:**
- Sin TODOs de métricas pendientes: todas las violaciones informan su valor medido (completado en `feature/metricas-violaciones`).
- Umbrales a validar con videos nuevos: los de `ParametrosDeBanca` (punto 12) y los de sentadilla y peso muerto.

### **Core Data:**
1. Expandir `ResultadoValidacion` para incluir métricas numéricas (profundidad alcanzada, velocidad pico, etc.)

### **Roadmap:**
1. Implementar captura de video (AVFoundation)
2. Integrar Vision framework
3. Crear `ResultadoView` con overlay 2D
4. Conectar flujo completo

---

## 🛠️ COMANDOS ÚTILES

### **Xcode:**
- `Cmd + B`: Compilar
- `Cmd + U`: Correr tests
- `Cmd + R`: Correr app
- `Cmd + Shift + K`: Limpiar
- `Cmd + Option + Shift + K`: Limpiar build folder
- `Cmd + 0`: Toggle navegador izquierdo
- `Cmd + 1`: Project Navigator

### **Git (recomendado):**
```bash
# Inicializar repo
git init
git add .
git commit -m "feat: Motor de reglas IPF + Core Data completo"

# Branching por feature
git checkout -b feature/captura-video
git checkout -b feature/integracion-vision
```

---

## 📊 MÉTRICAS DEL PROYECTO (hasta ahora)

- **Archivos de código Swift:** ~25
- **Líneas de código (aprox):** ~1500
- **Entidades Core Data:** 10 (1 abstracta + 9 concretas)
- **Reglas IPF implementadas:** 6
- **Tests escritos:** 256 + 2 (acceso) + 12 (inicio)
- **Frameworks de iOS usados:** SwiftUI, Core Data, Foundation, AVFoundation, PhotosUI, Vision

---

## 🎯 PRÓXIMOS PASOS INMEDIATOS

1. Probar la pantalla de resultado con videos reales en el iPhone
2. Captura en vivo con la cámara (y el botón Grabar video en el inicio)
3. Rediseño (skill `ui-ux-pro-max`) de Recortar, Marcar banca y Visor de análisis
4. Calibración pendiente: banca con videos nuevos (incluida una pausa corta de 0.5 s), peso muerto de costado y sentadilla alta

---

**Última actualización:** 1 de diciembre de 2026 (inicio con historial y kilos; build y tests OK)  
**Autor del documento:** Claude (Anthropic) + Alexis Guzmán  
**Versión:** 1.0
