# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.blender-bridge.txt.
"""Keep one named collection per Studio asset in the managed Blender file."""

import os
import shutil
import sys

# Keep the plugin folder unchanged when Blender imports the helper.
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
import cashel_job as job  # noqa: E402

LINK = "cashel_link"
ASSET = "cashel_asset"
CONTENT = "cashel_content"


def linked(entries):
    """A missing or duplicated link must never export an unrelated scene."""
    by_link = {}
    for collection in bpy.data.collections:
        link = collection.get(LINK)
        if isinstance(link, str):
            by_link.setdefault(link, []).append(collection)
    for entry in entries:
        found = by_link.get(entry["link"], [])
        job.require(len(found) == 1 and found[0].get(ASSET) == entry["asset"],
                    "Keep exactly one original linked collection for each Studio model.")
        collection = found[0]
        job.require(any(item.type == "MESH" for item in collection.all_objects),
                    "Put the model's mesh inside its linked collection and save again.")
        yield collection, entry


def write_back(folder, entries):
    # The glTF exporter can target a collection directly. No selection is
    # changed and other selected objects never enter the exported model.
    for collection, entry in list(linked(entries)):
        job.export_glb(
            bpy, folder, entry,
            collection=collection.name,
            export_apply=not job.has_shapes(collection.all_objects),
        )


def tell(message):
    """A save error must leave the artist's own file alone."""
    print(message)
    if not bpy.app.background:
        def draw(menu, _context):
            menu.layout.label(text=message)
        try:
            bpy.context.window_manager.popup_menu(draw, title="Bridge for Blender", icon="INFO")
        except RuntimeError:
            # Blender may be closing a window when a final save arrives.
            pass


def watch(folder, entries, path):
    seen = {"time": os.stat(path).st_mtime_ns}

    def saving(*_):
        """Blender can't be stopped from here, so keep what another window saved since."""
        try:
            time = os.stat(path).st_mtime_ns
            if time == seen["time"]:
                return
            theirs = job.checked(f"{path[:-6]}-previous-{time}.blend")
            try:
                shutil.copy2(path, theirs)
            except OSError:
                # A full disk can still rename. This save writes a new file.
                os.replace(path, theirs)
            seen["time"] = time
            tell("Another window saved this model since it was opened here. Its file is kept beside this one, "
                 "with -previous- in its name.")
        except (OSError, job.Problem):
            tell("Another window may have saved this model since it was opened here. Use Save As to keep both.")

    def listen():
        # Ordinary handlers go when another file opens, so what is saved there
        # never reaches this model.
        bpy.app.handlers.save_pre.append(saving)
        bpy.app.handlers.save_post.append(saved)

    @bpy.app.handlers.persistent
    def loaded(*_):
        """Follow the model's file again when it is opened again here, and say so when another is."""
        try:
            if os.path.realpath(bpy.data.filepath) == path:
                seen["time"] = os.stat(path).st_mtime_ns
                listen()
            else:
                tell("Another file is open, so saves don't go to Studio. Open the model's own file again to go on.")
        except OSError:
            tell("The model's own file is missing. Open the model again from Studio.")

    def saved(*_):
        try:
            if os.path.realpath(bpy.data.filepath) != path:
                tell("This copy is separate. Save the original linked Blender file to update Studio.")
                return
            seen["time"] = os.stat(path).st_mtime_ns
            write_back(folder, entries)
        except Exception as error:
            tell(str(error) if isinstance(error, job.Problem)
                 else "Blender saved your work, but Studio could not receive the GLB. Check the link and retry.")

    # Only after our initial save, so opening the bridge never updates the game.
    listen()
    bpy.app.handlers.load_post.append(loaded)


def still_ours(path, work, entries):
    return os.path.isfile(path) and all(
        entry.get("content") and entry["content"] == job.kept_content(work, entry["asset"])
        for entry in entries
    )


def bring_in(folder, handoff, path):
    job.finished(bpy.ops.wm.read_homefile(use_empty=True), "Blender could not start a fresh scene.")
    scene = bpy.context.scene
    for entry in handoff["objects"]:
        objects = job.import_glb(bpy, os.path.join(folder, entry["file"]))
        job.require(any(item.type == "MESH" for item in objects), "The GLB contains no mesh.")
        collection = bpy.data.collections.new(entry["name"] or entry["asset"])
        collection[LINK] = entry["link"]
        collection[ASSET] = entry["asset"]
        if entry.get("content"):
            collection[CONTENT] = entry["content"]
        scene.collection.children.link(collection)
        for item in objects:
            collection.objects.link(item)
            for owner in list(item.users_collection):
                if owner != collection:
                    owner.objects.unlink(item)

    # A Studio edit invalidates the kept file. Preserve the artist's layers,
    # modifiers and extra objects before creating its replacement.
    if os.path.exists(path):
        previous = path[:-6] + "-previous-" + handoff["job"] + ".blend"
        job.require(os.path.isfile(path) and not os.path.lexists(previous))
        os.rename(path, previous)
        tell("Your earlier Blender file doesn't match the model Studio has now, so it is kept beside this one, "
             "with -previous- in its name.")
    job.finished(bpy.ops.wm.save_as_mainfile(filepath=path), "Blender could not save the working file.")
    job.require(os.path.isfile(path) and os.path.realpath(bpy.data.filepath) == path)
    for entry in handoff["objects"]:
        job.write_json(
            os.path.join(handoff["work"], entry["asset"] + ".studio.json"),
            {"content": entry.get("content")},
        )


def main():
    folder = job.job_folder()
    handoff = job.read_job(folder, "edit_in_blender")
    work, entries = handoff["work"], handoff["objects"]
    path = job.checked(os.path.join(work, entries[0]["asset"] + ".blend"))
    if still_ours(path, work, entries):
        job.finished(bpy.ops.wm.open_mainfile(filepath=path, use_scripts=False),
                     "The linked Blender file could not be opened.")
        list(linked(entries))
    else:
        bring_in(folder, handoff, path)
    watch(folder, entries, path)


try:
    main()
except Exception as error:
    tell(str(error) if isinstance(error, job.Problem)
         else "Studio could not open this model. Check the GLB and your local work folder.")
