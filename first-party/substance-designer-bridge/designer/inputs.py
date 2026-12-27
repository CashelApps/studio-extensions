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
# Studio keeps at most 2000 characters of what a bridge says.
MOST = 1900


def run(app, folder):
    handoff = job.read_job(folder, TOOL)
    entry = handoff["objects"][0]
    wanted = job.words(handoff["arguments"], "material", 64)
    path = job.checked(os.path.join(handoff["work"], entry["asset"] + ".sbs"))
    if not os.path.isfile(path):
        return (f"{job.name_of(entry)} has no Designer material yet. render_material gives it a "
                "plain one, and Make material in Substance Designer opens it to build.")
    package = designing.load(app, path)
    run.package = package
    names = [str(item.getIdentifier()) for item in designing.graphs(package)]
    graph = designing.graph_of(package, wanted)
    found = sorted(designing.outputs(graph))
    inputs = designing.describe(graph)
    lines = [f"{job.name_of(entry)}'s material {graph.getIdentifier()} "
             f"(graphs: {', '.join(names)}; maps: {', '.join(found) or 'none'})."]
    if inputs:
        lines.append(listed(inputs, MOST - len(lines[0]) - 1))
    else:
        lines.append("It has no inputs. Open it in Designer to change its graph.")
    return " ".join(lines)[:MOST]


def listed(inputs, room):
    """Name as many inputs as fit, whole, and say how many more there are."""
    shown = []
    for index, item in enumerate(inputs):
        more = len(inputs) - index - 1
        tail = f" and {more} more" if more else ""
        text = "Inputs: " + json.dumps(shown + [item]) + tail
        if len(text) > room:
            break
        shown.append(item)
    left = len(inputs) - len(shown)
    tail = f" and {left} more (name one with material to see a smaller graph)" if left else ""
    return ("Inputs: " + json.dumps(shown) + tail)[:room]


def main():
    app, folder = None, None
    run.package = None
    try:
        folder = job.hidden_folder()
        app = designing.designer()
        job.say(folder, says=run(app, folder))
    except Exception as error:
        if folder is not None:
            try:
                job.say(folder, problem=designing.shown(error, FAILED))
            except Exception:
                pass
    finally:
        # Run by hand, or in the window Studio opened to work in, this is the
        # person's own Designer.
        if folder is not None:
            designing.quit_designer(app, run.package)


designing.later(0, main)
