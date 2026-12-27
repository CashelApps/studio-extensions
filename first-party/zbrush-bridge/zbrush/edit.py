"""Start an artist session using the ZBrush 2026.1 Python SDK."""

from pathlib import Path
import runpy
import tempfile
from types import SimpleNamespace


KEEP = "ZScript:Keep sculpt for bake"
SEND = "ZScript:Send full sculpt"
ASK = ("The model comes in as a new tool, which can replace the one selected in this window. Choose OK if nothing here "
       "needs saving. Otherwise choose Cancel, save your work, close ZBrush and open the model again from Studio.")
LEFT = "Nothing was brought in. Save your work, close ZBrush, then open the model again from Studio."
KEPT = "This is the sculpt you last kept, not the game's model. "
OLD = ("The model has changed in the game since you last kept a sculpt, so this is the game's model and your kept sculpt "
       "was left out. Keeping two new sculpts removes it. ")
BUSY = ("This ZBrush window already has a model from Studio. Save your project, close ZBrush, then open the model "
        "again from Studio.")


def in_use(sdk):
    """Whether this window already holds a model from Studio, which an import could replace."""
    try:
        return bool(sdk.exists(KEEP))
    except Exception:
        return False


def start(sdk, bridge):
    bridge.check(not in_use(sdk), BUSY)
    # Only the artist can tell whether the window holds work that isn't saved.
    bridge.check(sdk.message_ok_cancel(ASK), LEFT)

    def transfer(command, path, problem):
        # A failed command must not redirect the artist's next file action.
        try:
            sdk.set_next_filename(str(path))
            sdk.press(command)
            bridge.check(not sdk.get_next_filename(), problem)
        finally:
            sdk.set_next_filename()

    job = bridge.Job(bridge.folder(), editing=True)
    data = job.sculpt() if job.previous else job.model
    with tempfile.TemporaryDirectory(dir=job.folder) as temp:
        path = Path(temp) / "Cashel.obj"
        with path.open("x", encoding="ascii") as stream:
            bridge.write_obj(data, stream)
        # ZBrush's SDK dispatches the named file commands. The artist handles
        # positioning, Edit mode, subdivision and every sculpting stroke.
        transfer("Tool:Import", path, "ZBrush did not import the mesh.")
        tool = sdk.get_subtool_id()
        bridge.check(tool > 0, "Import a single mesh into a fresh ZBrush session.")

    ready = False
    retry = "Could not register both return commands. Close ZBrush and reopen the model from Studio."

    def save(publish):
        try:
            bridge.check(ready, retry)
            bridge.check(tool == sdk.get_subtool_id(),
                         "Select the original imported subtool to send it back.")
            with tempfile.TemporaryDirectory(dir=job.folder) as temp:
                path = Path(temp) / "Sculpt.obj"
                transfer("Tool:Export", path, bridge.BAD_SCULPT)
                bridge.check(path.is_file(), bridge.BAD_SCULPT)
                job.save(bridge.from_obj(path), publish)
            sdk.message_ok("Full mesh sent. Check the update in Studio, and save your project separately." if publish else
                           "Sculpt kept for baking. Save your project separately, then close ZBrush and reduce the sculpt in Studio.")
        except Exception as error:
            sdk.message_ok(str(error) if isinstance(error, bridge.Problem) else
                           "Could not return this sculpt. Save your ZBrush project separately.")

    bridge.check(sdk.add_button(
        KEEP, "Stage this subtool without changing the game.",
        lambda sender: save(False)), retry)
    bridge.check(sdk.add_button(
        SEND, "Replace the model in Studio with this full mesh.",
        lambda sender: save(True)), retry)
    ready = True
    which = KEPT if job.previous else OLD if job.state else ""
    sdk.message_ok(which + "Place the imported tool and enter Edit mode. Sculpt by hand. "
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
