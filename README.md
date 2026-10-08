# VARPOWER

App iOS que analiza la técnica de levantamientos de powerlifting (sentadilla, press de banca y peso muerto) con el framework Vision y valida las reglas técnicas de la IPF. Trabajo Final de Grado.

**Stack:** Swift, SwiftUI, Core Data, Vision, AVFoundation. Funciona 100% offline.

## Requisitos
- Xcode 26+
- iOS Simulator (por ejemplo iPhone 17 Pro)

## Compilar y correr tests
```bash
xcodebuild test -project VARPOWER.xcodeproj -scheme VARPOWER \
  -destination "platform=iOS Simulator,name=iPhone 17 Pro" \
  -only-testing:VARPOWERTests CODE_SIGNING_ALLOWED=NO
```

## Arquitectura
Capas: Presentation (SwiftUI) → Domain (motor de reglas IPF, Swift puro) → Data (Core Data + servicios).
Detalle completo, roadmap y decisiones de diseño en [CONTEXT.md](CONTEXT.md).

## Flujo de trabajo
- `main` siempre compila y pasa los tests.
- Cada cambio va en una rama (`feature/...`, `fix/...`) y entra a `main` por Pull Request.
- Commits en formato [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`, `fix:`, `docs:`, `test:`, `refactor:`, `chore:`).
