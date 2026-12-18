# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.blender-bridge.txt.
"""Reduce geometry in an isolated Blender session and report measured counts."""

import bpy
import cashel_job as job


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


def reduce(meshes, arguments):
    keep = job.number(arguments, "keep", 0.5, 0.02, 1.0)
    before = triangles(meshes)
    if not before:
        return False, "has no triangles to reduce. No change."
    if keep == 1:
        return False, f"already keeps all {before:,} triangles. No change."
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
        return False, f"kept {before:,} triangles. No change."
    return True, f"{before:,} triangles down to {after:,}."
