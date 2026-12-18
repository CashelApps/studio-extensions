# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-painter-bridge.txt.
"""Start the Studio's job script inside Substance 3D Painter.

Painter runs no script it is handed, only the plugins it finds where its
SUBSTANCE_PAINTER_PLUGINS_PATH setting points. The Studio points that
setting at this folder when it opens Painter for Bridge for Substance 3D
Painter, and names the tool's script in CASHEL_BRIDGE_SCRIPT. This plugin
runs that script and nothing else: one of the bridge's own scripts, in
the bridge's painter folder. Started any other way, it does nothing.
"""

import os
import runpy
import sys

# Painter's Python writes no cache into the plugin's folder.
sys.dont_write_bytecode = True


def job_script():
    """The bridge script the Studio named, or None when it named none of ours."""
    plugin = os.environ.get("CASHEL_BRIDGE_PLUGIN", "")
    script = os.environ.get("CASHEL_BRIDGE_SCRIPT", "")
    if not (os.path.isabs(plugin) and os.path.isabs(script) and os.environ.get("CASHEL_BRIDGE_JOB")):
        return None
    scripts = os.path.normcase(os.path.join(os.path.realpath(plugin), "painter"))
    path = os.path.realpath(script)
    if os.path.normcase(os.path.dirname(path)) != scripts or not path.endswith(".py"):
        return None
    if os.path.basename(path).startswith("cashel_") or not os.path.isfile(path):
        return None
    return path


def run():
    path = job_script()
    if path is not None:
        runpy.run_path(path, run_name="__main__")


def start_plugin():
    """Painter calls this once it has started. The job runs from its loop."""
    try:
        from PySide6 import QtCore
    except ImportError:
        from PySide2 import QtCore
    QtCore.QTimer.singleShot(0, run)


def close_plugin():
    """Painter calls this as it closes. Nothing is left running."""
