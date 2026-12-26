# Copyright (c) 2026 Cashel. See NOTICE-cashel.marvelous-designer-bridge.txt.
"""Cashel Studio's script for Marvelous Designer: press Run in the Python Editor.

Studio opens Marvelous Designer with this script for every tool of the
bridge. Press Run once to bring the character in, and again to send the
clothes back. The job comes from the setting Studio gave the program it
started, so the same script serves every tool, and you can also add it
once in the Plug-in Manager and run it from the Plugins menu.
"""

import os
import sys


def places():
    """Where this plugin's marvelous folder may be, most certain first.

    The Python Editor may run the script's text with no file name, so the
    file Marvelous Designer was opened with and Studio's settings for the
    program it started are tried too.
    """
    found = []
    try:
        found.append(os.path.dirname(os.path.abspath(__file__)))
    except NameError:
        pass
    for argument in sys.argv[1:] if isinstance(getattr(sys, "argv", None), list) else []:
        if isinstance(argument, str) and os.path.basename(argument) == "run.py":
            found.append(os.path.dirname(os.path.abspath(argument)))
    script = os.environ.get("CASHEL_BRIDGE_SCRIPT")
    if script:
        found.append(os.path.dirname(os.path.abspath(script)))
    plugin = os.environ.get("CASHEL_BRIDGE_PLUGIN")
    if plugin:
        found.append(os.path.join(os.path.abspath(plugin), "marvelous"))
    return found


def here():
    """This plugin's marvelous folder, or None when it can't be found."""
    for folder in places():
        if os.path.isfile(os.path.join(folder, "cashel_marvelous.py")):
            return folder
    return None


class Marvelous:
    """Marvelous Designer's own script modules, by the names the helpers use."""

    def __init__(self):
        import ApiTypes
        import export_api
        import fabric_api
        import import_api
        import pattern_api
        import utility_api
        self.ApiTypes = ApiTypes
        self.export_api = export_api
        self.fabric_api = fabric_api
        self.import_api = import_api
        self.pattern_api = pattern_api
        self.utility_api = utility_api


def main():
    # Keep the plugin folder unchanged when Python imports the helpers.
    sys.dont_write_bytecode = True
    folder = here()
    if folder is None:
        print("Cashel: the bridge couldn't find its own files. In Marvelous Designer's Plug-in Manager, "
              "add run.py from the bridge's marvelous folder, then run it from the Plugins menu.")
        return
    if folder not in sys.path:
        sys.path.insert(0, folder)
    import cashel_marvelous
    cashel_marvelous.press(Marvelous())


main()
