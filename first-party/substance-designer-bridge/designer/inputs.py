# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-designer-bridge.txt.
"""Say which sliders a model's Designer material has, and their values."""

import json
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_designer as designing  # noqa: E402
import cashel_job as job  # noqa: E402

TOOL = "list_material_inputs"
FAILED = "Designer could not read this material. Check your local work folder."


def run(app, folder):
    handoff = job.read_job(folder, TOOL)
    entry = handoff["objects"][0]
    wanted = job.words(handoff["arguments"], "material", 64)
    path = job.checked(os.path.join(handoff["work"], entry["asset"] + ".sbs"))
    if not os.path.isfile(path):
        return (f"{job.name_of(entry)} has no Designer material yet. render_material gives it a "
                "plain one, and Paint in Designer opens it to build.")
    package = designing.load(app, path)
    run.package = package
    names = [str(item.getIdentifier()) for item in designing.graphs(package)]
    graph = designing.graph_of(package, wanted)
    found = sorted(designing.outputs(graph))
    inputs = designing.describe(graph)
    lines = [f"{job.name_of(entry)}'s material {graph.getIdentifier()} "
             f"(graphs: {', '.join(names)}; maps: {', '.join(found) or 'none'})."]
    if inputs:
        lines.append("Inputs: " + json.dumps(inputs))
    else:
        lines.append("It has no inputs. Open it in Designer to change its graph.")
    return " ".join(lines)[:1900]


def main():
    app, folder = None, None
    run.package = None
    try:
        app = designing.designer()
        folder = job.job_folder()
        job.say(folder, says=run(app, folder))
    except Exception as error:
        if folder is not None:
            try:
                job.say(folder, problem=designing.shown(error, FAILED))
            except Exception:
                pass
    finally:
        if app is not None:
            designing.quit_designer(app, run.package)


designing.later(0, main)
