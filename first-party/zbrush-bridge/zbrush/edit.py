"""Start an artist session using the ZBrush 2026.1 Python SDK."""

from pathlib import Path
import runpy
import tempfile
from types import SimpleNamespace


def start(sdk, bridge):
    job = bridge.Job(bridge.folder(), editing=True)
    data = job.sculpt() if job.previous else job.model
    with tempfile.TemporaryDirectory(dir=job.folder) as temp:
        path = Path(temp) / "Cashel.obj"
        with path.open("x", encoding="ascii") as stream:
            bridge.write_obj(data, stream)
        # ZBrush's SDK dispatches the named file commands. The artist handles
        # positioning, Edit mode, subdivision and every sculpting stroke.
        sdk.set_next_filename(str(path))
        sdk.press("Tool:Import")
        bridge.check(not sdk.get_next_filename(), "ZBrush did not import the mesh.")
        tool = sdk.get_subtool_id()
        bridge.check(tool > 0, "Import a single mesh into a fresh ZBrush session.")

    def save(publish):
        try:
            bridge.check(tool == sdk.get_subtool_id(),
                         "Select the original imported subtool to send it back.")
            with tempfile.TemporaryDirectory(dir=job.folder) as temp:
                path = Path(temp) / "Sculpt.obj"
                sdk.set_next_filename(str(path))
                sdk.press("Tool:Export")
                bridge.check(not sdk.get_next_filename() and path.is_file(), bridge.BAD_SCULPT)
                job.save(bridge.from_obj(path), publish)
            sdk.message_ok("Full mesh sent. Check the update in Studio." if publish else
                           "Sculpt kept for baking. Save your project separately, then close ZBrush and reduce the sculpt in Studio.")
        except Exception as error:
            sdk.message_ok(str(error) if isinstance(error, bridge.Problem) else
                           "Could not return this sculpt. Save your ZBrush project separately.")

    sdk.add_button("ZScript:Keep sculpt for bake", "Stage this subtool without changing the game.",
                   lambda sender: save(False))
    sdk.add_button("ZScript:Send full sculpt", "Replace the model in Studio with this full mesh.",
                   lambda sender: save(True))
    sdk.message_ok("Place the imported tool and enter Edit mode. Sculpt by hand. "
                   "Use ZScript > Keep sculpt for bake, or Send full sculpt to replace the game model immediately.")


if __name__ == "__main__":
    import zbrush.commands as commands

    helper = Path(__file__).resolve().parents[1] / "blender" / "exchange.py"
    exchange = SimpleNamespace(**runpy.run_path(str(helper)))
    try:
        start(commands, exchange)
    except Exception as problem:
        commands.message_ok(str(problem) if isinstance(problem, exchange.Problem) else
                            "Could not open this model. Use ZBrush 2026.1 or later and a static GLB.")
