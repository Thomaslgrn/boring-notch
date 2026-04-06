# Boring Notch

macOS menu bar app (Swift/SwiftUI) transformant le notch MacBook en control center. Requiert macOS 14 Sonoma+.

## Build

```bash
xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Release build
```

Pas de tests unitaires dans ce projet.

## Architecture

MVVM + SwiftUI. Deux processus : app principale (`boringNotch/`) + XPC helper (`BoringNotchXPCHelper/`).

- `boringNotchApp.swift` — entry point, menu bar, window lifecycle
- `ContentView.swift` — notch UI principal
- `BoringViewCoordinator.swift` — coordination d'état des vues
- `models/BoringViewModel.swift` — état principal de l'app
- `sizing/matters.swift` — constantes de taille du notch (cornerRadiusInsets, windowSize…)

Music services : architecture pluggable via `MediaControllerProtocol`. `MediaRemoteAdapter` gère Now Playing sur macOS 15.4+.

## Branches

- `dev` — toutes les contributions de code
- `main` — documentation uniquement / releases
- Branches : `feature/{name}` ou `fix/{name}` depuis `dev`

## Règles

- **NEVER** modifier manuellement `Localizable.xcstrings` — passer par Crowdin
- Les releases se déclenchent via `/release` dans un commentaire de PR
- Quand un nouveau fichier Swift est créé, l'ajouter dans `boringNotch.xcodeproj/project.pbxproj`
