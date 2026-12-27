# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-designer-bridge.txt.
"""What the Designer tools share: a material package, its inputs and its maps.

Written from scratch against the public documentation of Substance 3D
Designer's Python API. It copies no code from Designer or from any Designer
connector, and uses only the public names of Designer's modules.
"""

import math
import os
import re
import shutil

import cashel_glb as glb
import cashel_job as job
import cashel_png as png

TITLE = "Bridge for Substance 3D Designer"
TOO_OLD = "Bridge for Substance 3D Designer needs Designer 12 or newer."
GRAPH = "material"
# The usages Designer's outputs carry, and the identifiers and labels
# a graph made by hand often has instead, for each map a GLB takes.
SLOTS = {
    "base": ("basecolor", "base_color", "diffuse", "albedo", "color"),
    "roughness": ("roughness",),
    "metallic": ("metallic", "metalness"),
    "normal": ("normal",),
    "ao": ("ambientocclusion", "ambient_occlusion", "ao"),
    "emissive": ("emissive", "emission"),
}
SIZES = (256, 512, 1024, 2048)
MOST_INPUTS = 64
# The oldest Designer these scripts are for. A release sold on Steam may
# carry its year instead, and 2022 is the year of version 12.
LEAST, LEAST_YEAR = 12, 2022


def designer():
    """Designer's application. It exists only inside Designer's Python."""
    import sd
    app = sd.getContext().getSDApplication()
    try:
        found = re.search(r"\d+", str(app.getVersion()))
    except Exception:
        found = None
    if found is not None:
        major = int(found.group())
        job.require(major >= (LEAST_YEAR if major >= 2000 else LEAST), TOO_OLD)
    return app


def qt():
    """Designer's Qt: PySide6 in newer releases, PySide2 before."""
    try:
        from PySide6 import QtCore, QtWidgets
    except ImportError:
        from PySide2 import QtCore, QtWidgets
    return QtCore, QtWidgets


def later(seconds, then):
    """Run `then` from Designer's own loop, never inside the call that asked."""
    QtCore, _ = qt()
    QtCore.QTimer.singleShot(int(seconds * 1000), then)


def at_quit(then):
    """Run `then` when Designer closes in the ordinary way."""
    try:
        _, QtWidgets = qt()
        QtWidgets.QApplication.instance().aboutToQuit.connect(then)
    except Exception:
        pass


def tell(message):
    """Show a short line in Designer, where the person is working."""
    print(message)
    try:
        QtCore, QtWidgets = qt()
        box = QtWidgets.QMessageBox(QtWidgets.QMessageBox.Information, TITLE, "")
        # A model's name is somebody else's text: show tags in it as they are.
        box.setTextFormat(QtCore.Qt.PlainText)
        box.setText(message)
        box.setModal(False)
        box.show()
        tell.boxes = [box]  # Keep it alive until the next one.
    except Exception:
        pass


def shown(error, otherwise):
    """Only the plugin's own plain messages reach the person or Studio."""
    if isinstance(error, (job.Problem, glb.GlbProblem, png.PngProblem)):
        return str(error)
    return otherwise


def quit_designer(app, package=None):
    """End a hidden job. Its package is saved by then.

    A job is one call that holds Designer's only thread from start to end,
    so the person can't have begun anything of their own in its window.
    """
    try:
        if package is not None:
            app.getPackageMgr().unloadUserPackage(package)
    except Exception:
        pass
    finally:
        _, QtWidgets = qt()
        QtWidgets.QApplication.quit()


def load(app, path):
    package = app.getPackageMgr().loadUserPackage(path)
    job.require(package is not None, "Designer could not open the model's material.")
    return package


def saved_at(app, path):
    """The open package that is saved at `path` now, or None.

    Save As moves the package a person had open to another file, and the
    original can then be opened again as a new one.
    """
    try:
        for package in app.getPackageMgr().getUserPackages():
            if job.same_file(package.getFilePath(), path):
                return package
    except Exception:
        pass
    return None


def graphs(package):
    found = []
    for resource in package.getChildrenResources(True):
        try:
            if resource.getClassName() == "SDSBSCompGraph":
                found.append(resource)
        except Exception:
            continue
    return found


def graph_of(package, wanted=None):
    """The material graph: the only one, or the one named."""
    found = graphs(package)
    job.require(found, "The material package holds no graph. Add one in Designer.")
    names = [str(item.getIdentifier()) for item in found]
    if wanted is not None:
        job.require(wanted in names, "The material package has no graph called "
                                     f"{wanted}. It has: {', '.join(names)}.")
        return found[names.index(wanted)]
    job.require(len(found) == 1, "The material package holds more than one graph. Choose "
                                 f"material from: {', '.join(names)}.")
    return found[0]


def _usage_names(node):
    names = []
    try:
        usages = node.getAnnotationPropertyValueFromId("usages")
        for index in range(usages.getSize()):
            names.append(str(usages.getItem(index).get().getName()))
    except Exception:
        pass
    for key in ("identifier", "label"):
        try:
            names.append(str(node.getAnnotationPropertyValueFromId(key).get()))
        except Exception:
            pass
    return [name.casefold() for name in names if name]


def outputs(graph):
    """Each map slot the graph's outputs give, by usage first and name second."""
    found = {}
    for node in graph.getOutputNodes():
        names = _usage_names(node)
        for slot, aliases in SLOTS.items():
            if slot not in found and any(name in aliases for name in names):
                found[slot] = node
                break
    return found


def texture(node):
    """The picture an output node computed."""
    from sd.api.sdproperty import SDPropertyCategory
    for prop in node.getProperties(SDPropertyCategory.Output):
        value = node.getPropertyValue(prop)
        if value is not None and value.get() is not None:
            return value.get()
    for prop in node.getProperties(SDPropertyCategory.Input):
        for connection in node.getPropertyConnections(prop):
            source = connection.getInputPropertyNode()
            value = source.getPropertyValue(connection.getInputProperty())
            if value is not None and value.get() is not None:
                return value.get()
    job.require(False, "Designer computed no picture for one of the graph's outputs.")


def set_size(graph, size):
    from sd.api.sdbasetypes import int2
    from sd.api.sdproperty import SDPropertyCategory, SDPropertyInheritanceMethod
    from sd.api.sdvalueint2 import SDValueInt2
    power = int(round(math.log2(size)))
    prop = graph.getPropertyFromId("$outputsize", SDPropertyCategory.Input)
    graph.setPropertyInheritanceMethod(prop, SDPropertyInheritanceMethod.Absolute)
    graph.setInputPropertyValueFromId("$outputsize", SDValueInt2.sNew(int2(power, power)))


def graph_inputs(graph):
    """The graph's own sliders: every input but Designer's $ settings."""
    from sd.api.sdproperty import SDPropertyCategory
    found = []
    for prop in graph.getProperties(SDPropertyCategory.Input):
        identifier = str(prop.getId())
        if not identifier.startswith("$"):
            found.append(prop)
    return found


def plain_value(value):
    """A Designer value as JSON: a number, true or false, text or a list."""
    if value is None:
        return None
    inner = value.get()
    if isinstance(inner, (bool, int, float, str)):
        return round(inner, 4) if isinstance(inner, float) else inner
    for keys in (("r", "g", "b", "a"), ("x", "y", "z", "w")):
        parts = [getattr(inner, key) for key in keys if hasattr(inner, key)]
        if parts:
            return [round(p, 4) if isinstance(p, float) else p for p in parts]
    return None


def describe(graph):
    """Each slider as identifier, label, kind and value, for the assistant."""
    lines = []
    for prop in graph_inputs(graph)[:MOST_INPUTS]:
        kind = str(prop.getType().getId())
        label = str(prop.getLabel() or prop.getId())
        value = plain_value(graph.getPropertyValue(prop))
        lines.append({"input": str(prop.getId()), "label": label, "kind": kind, "value": value})
    return lines


def _numbers(raw, count, kind, identifier):
    if count == 1:
        raw = [raw]
    job.require(isinstance(raw, list) and len(raw) == count
                and all(type(n) in (int, float) and math.isfinite(n) for n in raw),
                f"Give {identifier} as {'a number' if count == 1 else f'a list of {count} numbers'}.")
    return [int(n) if kind.startswith("int") else float(n) for n in raw]


def value_for(kind, raw, identifier):
    """A Designer value of the slider's kind from the assistant's JSON."""
    from sd.api import sdbasetypes as base
    if kind == "bool":
        from sd.api.sdvaluebool import SDValueBool
        job.require(type(raw) is bool, f"Give {identifier} as true or false.")
        return SDValueBool.sNew(raw)
    if kind == "string":
        from sd.api.sdvaluestring import SDValueString
        job.require(isinstance(raw, str) and len(raw) <= 200, f"Give {identifier} as short text.")
        return SDValueString.sNew(raw)
    if kind == "ColorRGBA":
        from sd.api.sdvaluecolorrgba import SDValueColorRGBA
        if isinstance(raw, str):
            raw = list(job.colour({identifier: raw}, identifier, None)) + [1.0]
        elif isinstance(raw, list) and len(raw) == 3:
            raw = raw + [1.0]
        r, g, b, a = _numbers(raw, 4, kind, identifier)
        return SDValueColorRGBA.sNew(base.ColorRGBA(r, g, b, a))
    sizes = {"float": 1, "float2": 2, "float3": 3, "float4": 4,
             "int": 1, "int2": 2, "int3": 3, "int4": 4}
    job.require(kind in sizes, f"{identifier} is a kind of input this plugin cannot set.")
    numbers = _numbers(raw, sizes[kind], kind, identifier)
    module = __import__(f"sd.api.sdvalue{kind}", fromlist=["x"])
    maker = getattr(module, f"SDValue{kind[0].upper()}{kind[1:]}")
    if len(numbers) == 1:
        return maker.sNew(numbers[0])
    return maker.sNew(getattr(base, kind)(*numbers))


def set_inputs(graph, wanted):
    """Set the sliders the assistant gave, and refuse any the graph lacks."""
    job.require(isinstance(wanted, dict) and len(wanted) <= MOST_INPUTS,
                f"Give inputs as at most {MOST_INPUTS} input names, each with a value.")
    props = {str(prop.getId()): prop for prop in graph_inputs(graph)}
    if wanted and not props:
        job.require(False, "This material has no inputs to set. Open it in Designer to change "
                           "its graph, or expose some of its settings as inputs.")
    for identifier, raw in wanted.items():
        job.require(identifier in props, f"The material has no input called {identifier}. "
                                         f"It has: {', '.join(sorted(props)[:30])}.")
        prop = props[identifier]
        job.require(not prop.isReadOnly(), f"The material's input {identifier} cannot be changed.")
        graph.setPropertyValue(prop, value_for(str(prop.getType().getId()), raw, identifier))
    return len(wanted)


def starter(app, path):
    """A new material package with one plain graph: grey, half rough, not metal."""
    from sd.api.sbs.sdsbscompgraph import SDSBSCompGraph
    from sd.api.sdbasetypes import ColorRGBA, float2
    from sd.api.sdtypeusage import SDTypeUsage
    from sd.api.sdvaluearray import SDValueArray
    from sd.api.sdvaluecolorrgba import SDValueColorRGBA
    from sd.api.sdvaluestring import SDValueString
    from sd.api.sdvalueusage import SDUsage, SDValueUsage
    manager = app.getPackageMgr()
    package = manager.newUserPackage()
    graph = SDSBSCompGraph.sNew(package)
    graph.setIdentifier(GRAPH)
    plain = {"baseColor": ((0.6, 0.6, 0.6), "RGBA", "sRGB"),
             "roughness": ((0.5, 0.5, 0.5), "L", "Raw"),
             "metallic": ((0.0, 0.0, 0.0), "L", "Raw"),
             "normal": ((0.5, 0.5, 1.0), "RGBA", "Raw")}
    for row, (usage, (rgb, channels, space)) in enumerate(plain.items()):
        uniform = graph.newNode("sbs::compositing::uniform")
        uniform.setPosition(float2(-200, row * 150))
        uniform.setInputPropertyValueFromId("outputcolor", SDValueColorRGBA.sNew(ColorRGBA(*rgb, 1.0)))
        output = graph.newNode("sbs::compositing::output")
        output.setPosition(float2(200, row * 150))
        usages = SDValueArray.sNew(SDTypeUsage.sNew(), 0)
        usages.pushBack(SDValueUsage.sNew(SDUsage.sNew(usage, channels, space)))
        output.setAnnotationPropertyValueFromId("usages", usages)
        output.setAnnotationPropertyValueFromId("identifier", SDValueString.sNew(usage.lower()))
        uniform.newPropertyConnectionFromId("unique_filter_output", output, "inputNodeOutput")
    manager.savePackageAs(package, path)
    return package


def still_open(work, entry, job_id):
    """Note the material as open again between two slow steps, unless another window has it now."""
    try:
        if not job.open_elsewhere(work, entry, job_id):
            job.say_open(work, entry, job_id)
    except Exception:
        # A note that can't be written must never get in the way of the work.
        pass


def maps(graph, folder, directx, alive=None):
    """Compute the graph and turn its outputs into the maps a GLB carries.

    `alive` is called between the slow steps.
    """
    alive = alive or (lambda: None)
    found = outputs(graph)
    job.require("base" in found, "The graph has no base colour output. Give one output the "
                                 "baseColor usage.")
    graph.compute()
    alive()
    scratch = job.checked(os.path.join(folder, "maps"))
    shutil.rmtree(scratch, ignore_errors=True)
    os.mkdir(scratch)
    try:
        pictures = {}
        for slot, node in found.items():
            path = os.path.join(scratch, slot + ".png")
            texture(node).save(path)
            job.require(os.path.isfile(path), "Designer could not save a map.")
            pictures[slot] = png.read(job.read_bytes(path, 256 * 1024 * 1024))
            alive()
    finally:
        shutil.rmtree(scratch, ignore_errors=True)
    slots = {"base": png.colour(pictures["base"])}
    if "roughness" in pictures or "metallic" in pictures:
        key = "orm" if "ao" in pictures else "mr"
        slots[key] = png.packed(pictures.get("roughness"), pictures.get("metallic"), pictures.get("ao"))
    if "normal" in pictures:
        slots["normal"] = png.normal(pictures["normal"], directx)
    if "emissive" in pictures:
        slots["emissive"] = png.colour(pictures["emissive"])
    return slots


def bring_back(graph, folder, entry, directx, ready=None, alive=None):
    """Put the material's maps on every material of the model and publish it.

    `ready` is called once the model is made, and stops it by raising.
    """
    mesh = job.read_bytes(os.path.join(folder, entry["file"]))
    slots = maps(graph, folder, directx, alive)
    document, _ = glb.read(mesh)
    count = len(glb.materials(document))
    data = glb.retexture(mesh, {number: dict(slots) for number in range(count)})
    saving = os.path.join(folder, "saving-" + entry["asset"] + ".glb")
    try:
        job.write_bytes(saving, data)
        job.check_glb(saving)
        if ready is not None:
            ready()
        job.publish(saving, job.checked(os.path.join(folder, entry["back"])))
    finally:
        if os.path.exists(saving):
            os.unlink(saving)
    return count
