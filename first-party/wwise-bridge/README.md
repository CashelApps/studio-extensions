# Bridge for Wwise

Build a game sound event from a live Wwise event, watch it change or request a level edit. This desktop plugin uses your own editor, Python 3.10 or newer and the [Wwise Authoring API](https://www.audiokinetic.com/en/library/edge/?source=SDK&id=waapi.html). The connection stays on this computer. No extra Python packages are needed.

This plugin is made by Cashel and is not made, endorsed or supported by Audiokinetic.

Read the [setup and limits](docs/index.md) and [notice](NOTICE-cashel.wwise-bridge.txt). For a local check, run `python3 -B scripts/test_sound_bridges.py` from the repository root with Node.js available. The tests use stand-ins for both editors. Test on a copy of a real project before using it for important work.
