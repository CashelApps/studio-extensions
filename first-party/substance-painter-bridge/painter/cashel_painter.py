# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-painter-bridge.txt.
"""What both Painter tools share: a project, its maps, and the model they make.

Written from scratch against the public documentation of Substance 3D
Painter's Python API. It copies no code from Painter or from any Painter
connector, and uses only the public names of Painter's modules.
"""

import os
import re
import shutil
import types

import cashel_glb as glb
import cashel_job as job

# The oldest Painter with every part of the API these tools use: the
# layerstack and colormanagement modules came with Painter 10.0.
LEAST = (10, 0)
TOO_OLD = "Bridge for Substance 3D Painter needs Painter 10.0 or newer."
MAP_ENDINGS = {"base": "-base.png", "orm": "-orm.png", "mr": "-mr.png",
               "normal": "-normal.png", "emissive": "-emissive.png"}
# Painter's map names in an export preset.
AO = ("meshMap", "ambient_occlusion")


def painter():
    """Painter's own modules. They exist only inside Painter's Python.

    The version is checked first, so an older Painter is told it is too
    old rather than failing on a module it doesn't have.
    """
    import substance_painter.application
    check_version(substance_painter)
    import substance_painter.baking
    import substance_painter.colormanagement
    import substance_painter.event
    import substance_painter.export
    import substance_painter.layerstack
    import substance_painter.logging
    import substance_painter.project
    import substance_painter.resource
    import substance_painter.textureset
    sp = substance_painter
    return types.SimpleNamespace(
        application=sp.application, baking=sp.baking, colormanagement=sp.colormanagement,
        event=sp.event, export=sp.export, layerstack=sp.layerstack, logging=sp.logging,
        project=sp.project, resource=sp.resource, textureset=sp.textureset)


def qt():
    """Painter's Qt: PySide6 from Painter 10, PySide2 before."""
    try:
        from PySide6 import QtCore, QtWidgets
    except ImportError:
        from PySide2 import QtCore, QtWidgets
    return QtCore, QtWidgets


def later(seconds, then):
    """Run `then` from Painter's own loop, never inside the call that asked."""
    QtCore, _ = qt()
    QtCore.QTimer.singleShot(int(seconds * 1000), then)


def at_quit(then):
    """Run `then` when Painter closes in the ordinary way."""
    try:
        _, QtWidgets = qt()
        QtWidgets.QApplication.instance().aboutToQuit.connect(then)
    except Exception:
        pass


def check_version(sp):
    try:
        version = tuple(int(part) for part in tuple(sp.application.version_info())[:2])
    except (AttributeError, TypeError, ValueError):
        version = (0, 0)
    job.require(version >= LEAST, TOO_OLD)


def tell(sp, message):
    """Show a short line in Painter, where the person is working."""
    print(message)
    try:
        sp.logging.warning(message)
    except Exception:
        pass
    try:
        QtCore, QtWidgets = qt()
        box = QtWidgets.QMessageBox(QtWidgets.QMessageBox.Information,
                                    "Bridge for Substance 3D Painter", "")
        # A model's name is somebody else's text: show tags in it as they are.
        box.setTextFormat(QtCore.Qt.PlainText)
        box.setText(message)
        box.setModal(False)
        box.show()
        tell.boxes = [box]  # Keep it alive until the next one.
    except Exception:
        pass


def quit_painter(sp):
    """End a hidden job. Its project is saved or thrown away by then, and a
    project the person opened in its window is kept by `keep_theirs` first.

    With no Painter modules (`sp` None, when they didn't load), Painter
    is closed through its Qt loop, so a job never waits out its time.
    """
    try:
        if sp is not None and sp.project.is_open():
            sp.project.close()
    finally:
        close = getattr(getattr(sp, "application", None), "close", None)
        try:
            if close is None:
                raise AttributeError("close")
            close()
        except Exception:
            _, QtWidgets = qt()
            QtWidgets.QApplication.instance().quit()


def keep_theirs(sp, path):
    """Keep what isn't saved yet of a project the person opened in a job's window.

    True when it went into a copy at `path`, False when there was nothing
    to keep, and None when it couldn't be kept.
    """
    try:
        if not sp.project.needs_saving():
            return False
        job.require(not os.path.lexists(path))
        sp.project.save_as_copy(path)
        return True if os.path.isfile(path) else None
    except Exception:
        return None


def once(sp, kind, then):
    """Call `then(event)` the next time Painter sends `kind`, and only then."""
    def handler(event):
        sp.event.DISPATCHER.disconnect(kind, handler)
        then(event)
    sp.event.DISPATCHER.connect_strong(kind, handler)


def when_ready(sp, then):
    """Call `then()` once the open project can be changed and saved."""
    if sp.project.is_in_edition_state():
        later(0, then)
    else:
        once(sp, sp.event.ProjectEditionEntered, lambda _event: then())


def create(sp, mesh, size):
    """A new project on the model, its normal maps in glTF's OpenGL direction."""
    settings = sp.project.Settings(
        normal_map_format=sp.project.NormalMapFormat.OpenGL,
        default_texture_resolution=size,
        import_cameras=False,
    )
    sp.project.create(mesh_file_path=mesh, settings=settings)


def texture_sets(sp):
    return list(sp.textureset.all_texture_sets())


def set_name(texture_set):
    name = texture_set.name
    return str(name() if callable(name) else name)


def has_ao(sp, texture_set):
    """Whether the texture set has ambient occlusion baked to export."""
    try:
        usage = sp.textureset.MeshMapUsage.AO
        return texture_set.get_mesh_map_resource(usage) is not None
    except Exception:
        return False


def channel(dest, src, kind, name):
    return {"destChannel": dest, "srcChannel": src, "srcMapType": kind, "srcMapName": name}


def file_name(number, name):
    """What a texture set's pictures are called: Painter's own name for the set.

    The name comes from a material in the model, so one that could mean
    another folder or another of Painter's tokens gets a plain name instead.
    """
    odd = (re.search(r'[\x00-\x1f/\\:*?"<>|$]|\.\.', name) or name.startswith(".") or len(name) > 100)
    return f"cashel-set-{number}" if odd else "$textureSet"


def preset(name, alpha, ao, start):
    """Painter's export preset for one material as the GLB takes it back."""
    colour = [channel(c, c, "documentMap", "basecolor") for c in "RGB"]
    if alpha:
        colour.append(channel("A", "L", "documentMap", "opacity"))
    packed = [channel("G", "L", "documentMap", "roughness"),
              channel("B", "L", "documentMap", "metallic")]
    # glTF reads occlusion from red. Without a baked one, red is unused.
    packed.insert(0, channel("R", "L", *AO) if ao else channel("R", "L", "documentMap", "roughness"))
    pictures = {"fileFormat": "png", "bitDepth": "8", "dithering": False, "paddingAlgorithm": "infinite"}
    return {"name": name, "maps": [
        {"fileName": start + MAP_ENDINGS["base"][:-4], "channels": colour, "parameters": pictures},
        {"fileName": start + MAP_ENDINGS["orm" if ao else "mr"][:-4], "channels": packed,
         "parameters": pictures},
        {"fileName": start + MAP_ENDINGS["normal"][:-4],
         "channels": [channel(c, c, "virtualMap", "Normal_OpenGL") for c in "RGB"],
         "parameters": pictures},
        {"fileName": start + MAP_ENDINGS["emissive"][:-4],
         "channels": [channel(c, c, "documentMap", "emissive") for c in "RGB"],
         "parameters": pictures},
    ]}


def plain_name(name):
    return re.sub(r"[^0-9a-z]", "", name.casefold())


def match(material_names, set_names):
    """Which material each texture set paints: Painter names sets after them."""
    if len(material_names) == 1 and len(set_names) == 1:
        return {set_names[0]: 0}
    by_name = {}
    for number, name in enumerate(material_names):
        by_name.setdefault(plain_name(name), number)
    found = {}
    for name in set_names:
        number = by_name.get(plain_name(name))
        job.require(number is not None,
                    f"Painter's texture set {name[:60]} matches no material of the model. "
                    "Keep the texture sets Painter made from the model's materials.")
        found[name] = number
    return found


def blending(document, number):
    materials = document.get("materials") or []
    if 0 <= number < len(materials) and isinstance(materials[number], dict):
        return materials[number].get("alphaMode", "OPAQUE") in ("MASK", "BLEND")
    return False


def export_maps(sp, folder, entry):
    """Export every texture set's maps and return the model that shows them."""
    mesh = job.read_bytes(os.path.join(folder, entry["file"]))
    document, _ = glb.read(mesh)
    sets = texture_sets(sp)
    job.require(sets, "The Painter project has no texture sets to bring back.")
    names = [set_name(item) for item in sets]
    matched = match(glb.materials(document), names)
    for item in sets:
        job.require(not item.has_uv_tiles(),
                    "Bridge for Painter brings back one picture per material. Turn off UV tiles.")
    painting = job.checked(os.path.join(folder, "painting"))
    shutil.rmtree(painting, ignore_errors=True)
    os.mkdir(painting)
    try:
        wants = {name: (blending(document, matched[name]), has_ao(sp, item), file_name(number, name))
                 for number, (name, item) in enumerate(zip(names, sets))}
        presets = {key: f"cashel-{number}" for number, key in enumerate(sorted(set(wants.values())))}
        config = {
            "exportShaderParams": False,
            "exportPath": painting,
            "defaultExportPreset": next(iter(presets.values())),
            "exportPresets": [preset(name, *key) for key, name in sorted(presets.items())],
            "exportList": [{"rootPath": name, "exportPreset": presets[wants[name]]} for name in names],
        }
        result = sp.export.export_project_textures(config)
        status = getattr(result.status, "name", str(result.status))
        # A Warning still exports: it is what Painter says when a texture
        # set lacks a channel the preset asks for, such as Emissive.
        job.require(status in ("Success", "Warning"),
                    "Painter could not export the maps. Check Painter's log.")
        maps = {}
        for (name, _stack), paths in dict(result.textures).items():
            number = matched.get(str(name))
            job.require(number is not None, "Painter exported a texture set the model doesn't have.")
            slots = maps.setdefault(number, {})
            for path in paths:
                real = os.path.realpath(str(path))
                job.require(os.path.normcase(os.path.dirname(real)) == os.path.normcase(os.path.realpath(painting)),
                            "Painter wrote a map outside the job.")
                # The file names are the preset's, so each map is told by its ending.
                for slot, ending in MAP_ENDINGS.items():
                    if os.path.basename(real).endswith(ending):
                        job.require(slot not in slots, "Painter exported one map twice.")
                        slots[slot] = job.read_bytes(real, 256 * 1024 * 1024)
        job.require(maps and all("base" in slots for slots in maps.values()),
                    "Painter exported no colour map. Keep a Base Color channel in each texture set.")
        return glb.retexture(mesh, maps), len(maps)
    finally:
        shutil.rmtree(painting, ignore_errors=True)


def bring_back(sp, folder, entry):
    """Export, rebuild the model, and publish only a whole GLB for Studio."""
    data, count = export_maps(sp, folder, entry)
    return publish_glb(folder, entry, data), count


def publish_glb(folder, entry, data):
    saving = os.path.join(folder, "saving-" + entry["asset"] + ".glb")
    try:
        job.write_bytes(saving, data)
        job.check_glb(saving)
        job.publish(saving, job.checked(os.path.join(folder, entry["back"])))
    finally:
        if os.path.exists(saving):
            os.unlink(saving)
    return data
