# Leap Island

Lightweight native macOS Dynamic Island dashboard app, built with Swift and SwiftUI. A compact island sits at the notch (or top center) of your screen and expands into a live status view.

[![CI](https://github.com/Viljolo/leap-island/actions/workflows/ci.yml/badge.svg)](https://github.com/Viljolo/leap-island/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange)

> **Status:** the repository was just created. The full app source is being pushed from its development branch; until then CI skips the build steps.

## Demo

<!-- TODO: replace with a GIF / screenshots, e.g. docs/demo.gif -->
_Demo GIF and screenshots coming soon (collapsed island and expanded status view)._

## Features

- Native Swift/SwiftUI and AppKit, no external dependencies
- Lightweight `NSPanel` island at the notch / top center of the screen
- Collapsed and expanded states with smooth animations
- Dashboard for task and agent status, updated through a simple push interface
- Unit-tested core logic (`swift test`)

## Install

### Option 1: Download a release (easiest)

1. Download the latest `LeapIsland.zip` from [Releases](https://github.com/Viljolo/leap-island/releases).
2. Unzip, move `LeapIsland.app` to `/Applications` and open it.

### Option 2: Build from source

Requires macOS 14+ and Xcode / Swift 5.9+.

```bash
git clone https://github.com/Viljolo/leap-island.git
cd leap-island
./build-app.sh && open LeapIsland.app
```

Run the tests:

```bash
swift test
```

## Pushing status to the island

Status updates can be pushed to the running app, for example with the bundled test script:

```bash
./scripts/test-push-status.sh
```

See the source for the exact payload format once the code is published.

## Contributing

Contributions are welcome.

1. Open an issue first for larger changes (use the bug report or feature request template).
2. Fork the repo, create a branch and make your change.
3. Run `swift test` and make sure `./build-app.sh` succeeds.
4. Open a pull request using the template; include a screenshot for UI changes.

## License

[MIT](LICENSE) © 2026 Ville-Juhani Karjalainen
