# Bridge for Figma

Design a menu, HUD, shop or any other screen as a frame in Figma, and make it one of the game's own screens. The screen stays linked to its frame, so when the design changes in Figma, one update brings the change into the game. The bridge works in the desktop Studio with your own Figma account and a personal access token you keep on your computer. It includes no part of Figma.

Figma is a trademark of Figma, Inc. This plugin is made by Cashel and is not made, endorsed or supported by Figma.

Start with [the setup guide](docs/index.md). Then [make a screen from a frame](docs/screen.md) and [update it](docs/update.md) when the design changes. [Links](docs/links.md) lists what follows Figma, and [layer names](docs/layers.md) explains how a layer becomes a button or shows only sometimes.

## Files and privacy

The bridge is a small Python program that the desktop Studio starts after you say yes in Customize. It reads your Figma token from your system's own password store (the Mac's Keychain, Windows' Credential Manager or Linux's keyring) or from a file only you can read, never from a chat or a tool's input, and it takes the token out of every message it gives. It sends requests only to api.figma.com, with the token, and fetches the pictures Figma hands back only from Figma's own picture hosts. It keeps nothing on disk: each screen's link to its frame, and a fingerprint that tells whether the screen was changed in the Studio, are kept in the game's notes for this plugin.

The `tests` folder holds checks for the program's own logic, run against a stand-in for Figma and the Studio. They need only Python 3.

See [changes](docs/changes.md) and [credits](NOTICE-cashel.figma-bridge.txt).
