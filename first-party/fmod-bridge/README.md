# Bridge for FMOD Studio

Build a game sound event from a live FMOD Studio event, watch it change or request a level edit. This desktop plugin uses your own editor, Python 3.10 or newer and the [FMOD Studio scripting terminal](https://www.fmod.com/docs/2.03/studio/scripting-terminal-reference.html). The connection stays on this computer. No extra Python packages are needed.

This plugin is made by Cashel and is not made, endorsed or supported by Firelight Technologies.

Read the [setup and limits](docs/index.md) and [notice](NOTICE-cashel.fmod-bridge.txt). For a local check, run `python3 -B scripts/test_sound_bridges.py` from the repository root with Node.js available. The tests use stand-ins for both editors. Test on a copy of a real project before using it for important work.
