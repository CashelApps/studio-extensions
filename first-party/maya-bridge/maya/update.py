# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Send the kept Maya file's model to Studio, without opening Maya's window.

For work saved in Maya while Studio wasn't watching: it opens the file in
the game's work folder, if it is still of the model Studio has, and sends
its linked group back as the same model.
"""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_job as job  # noqa: E402

TOOL = "update_from_maya"


def work(folder, handoff, entry):
    import cashel_maya as maya
    job.known(handoff["arguments"], ())
    job.require(job.still_ours(handoff["work"], entry),
                "There's no Maya file of this model to send. Use Edit in Maya first, "
                "or the model changed in Studio since the file was made.")
    root = maya.from_file(job.working_file(handoff["work"], entry["asset"]), entry)
    scene = maya.export(root, folder, entry)
    return "Sent the model from your Maya file: " + maya.describe(scene) + "." + maya.lost(root)


if __name__ == "__main__":
    job.hidden(TOOL, work)
