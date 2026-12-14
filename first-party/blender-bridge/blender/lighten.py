# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.blender-bridge.txt.
"""Reduce geometry in an isolated Blender session and report measured counts."""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
import cashel_job as job  # noqa: E402


def triangles(meshes):
    """Count evaluated triangles and always release Blender's temporary mesh."""
    graph = bpy.context.evaluated_depsgraph_get()
    count = 0
    for item in meshes:
        evaluated = item.evaluated_get(graph)
        mesh = evaluated.to_mesh()
        try:
            count += sum(len(face.vertices) - 2 for face in mesh.polygons)
        finally:
            evaluated.to_mesh_clear()
    return count


def lighten(folder, entry, keep):
    job.finished(bpy.ops.wm.read_factory_settings(use_empty=True), "Could not start Blender.")
    job.finished(bpy.ops.import_scene.gltf(filepath=os.path.join(folder, entry["file"])),
                 "Blender could not import the GLB.")
    meshes = [item for item in bpy.data.objects if item.type == "MESH"]
    before = triangles(meshes)
    if not before:
        return "has no triangles to reduce. No change."
    if keep == 1:
        return f"already keeps all {before:,} triangles. No change."
    # Applying modifiers during GLB export removes shape keys. Leave facial
    # expressions and other morph targets intact by declining this operation.
    job.require(not job.has_shapes(meshes),
                "This model uses shape keys. Reduce a separate copy manually in Blender to preserve the original.")
    for item in meshes:
        modifier = item.modifiers.new("Cashel lighter", "DECIMATE")
        modifier.ratio = keep
        modifier.use_collapse_triangulate = True
    after = triangles(meshes)
    job.require(after > 0, "No triangles would remain. Try a higher keep value.")
    if after >= before:
        return f"kept {before:,} triangles. No change."
    # This scene contains only this GLB. Include its rig and other non-mesh
    # nodes even if Blender left them hidden or unselected on import.
    job.export_glb(bpy, folder, entry, export_apply=True)
    return f"{before:,} triangles down to {after:,}."


def main():
    folder = job.job_folder()
    try:
        handoff = job.read_job(folder, "lighten_model")
        keep = job.number(handoff["arguments"], "keep", 0.5, 0.02, 1.0)
        lines = []
        for entry in handoff["objects"]:
            result = lighten(folder, entry, keep)
            name = " ".join(entry["name"].split())[:100] or entry["asset"]
            lines.append(f"{name}: {result}")
        job.say(folder, says=" ".join(lines))
    except Exception as error:
        message = str(error) if isinstance(error, job.Problem) else (
            "Blender could not reduce this model. Check the GLB and your local work folder."
        )
        job.say(folder, problem=message)
        raise RuntimeError(message) from None


main()
