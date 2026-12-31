# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.blender-bridge.txt.
"""Headless operations shared by Studio jobs and the local folder command."""

import math
import os

import bmesh
import bpy
from mathutils import Vector

import cashel_job as job
import lighten


def select(item):
    bpy.ops.object.select_all(action="DESELECT")
    item.select_set(True)
    bpy.context.view_layer.objects.active = item


def static_meshes(meshes):
    job.require(not job.has_shapes(meshes) and not bpy.data.armatures
                and not bpy.data.actions and not any(m.vertex_groups for m in meshes),
                "Use a static model without bones, animation, shape keys or vertex groups.")


def retopologise(meshes, args):
    static_meshes(meshes)
    faces = job.integer(args, "faces", 2000, 20, 200000)
    count = 0
    for item in meshes:
        select(item)
        job.require(len(item.material_slots) <= 1,
                    "Use a single material per mesh to keep its assignment.")
        # GLB splits vertices at hard normals and UV seams. Rejoin coincident
        # vertices before checking for closed, consistently oriented surfaces.
        surface = bmesh.new()
        try:
            surface.from_mesh(item.data)
            by_position, duplicates = {}, {}
            for vertex in surface.verts:
                original = by_position.setdefault(tuple(vertex.co), vertex)
                if original != vertex:
                    duplicates[vertex] = original
            bmesh.ops.weld_verts(surface, targetmap=duplicates)
            job.require(surface.faces and all(e.is_contiguous for e in surface.edges),
                        "QuadriFlow needs a closed mesh with consistent normals.")
            surface.to_mesh(item.data)
        finally:
            surface.free()
        job.finished(bpy.ops.object.quadriflow_remesh(
            mode="FACES", target_faces=faces, use_mesh_symmetry=False,
            preserve_attributes=True,
        ), "QuadriFlow needs a manifold surface with consistent normals.")
        count += len(item.data.polygons)
    return True, f"QuadriFlow produced {count:,} faces before GLB triangulation."


def project(item, margin):
    select(item)
    job.finished(bpy.ops.object.mode_set(mode="EDIT"), "The mesh cannot be edited.")
    try:
        bpy.ops.mesh.select_all(action="SELECT")
        job.finished(bpy.ops.uv.smart_project(island_margin=margin),
                     "Smart UV Project could not unwrap the model.")
    finally:
        bpy.ops.object.mode_set(mode="OBJECT")
    job.require(item.data.uv_layers.active, "The model has no UV coordinates.")


def unwrap(meshes, args):
    margin = job.number(args, "margin", 0.02, 0, 0.2)
    for item in meshes:
        project(item, margin)
    return True, f"Unwrapped {len(meshes)} meshes with Smart UV Project."


def rig(meshes, args):
    """Skin the model to a connected chain along its longest world axis."""
    static_meshes(meshes)
    count = job.integer(args, "bones", 3, 1, 64)
    # Bound in world space without keeping a second copy of every vertex.
    corners = [item.matrix_world @ Vector(v) for item in meshes for v in item.bound_box]
    low = Vector(min(v[i] for v in corners) for i in range(3))
    high = Vector(max(v[i] for v in corners) for i in range(3))
    span = high - low
    axis = max(range(3), key=span.__getitem__)
    step = span[axis] / count
    job.require(step > 1e-5, "The model is too small for this many bones.")
    data = bpy.data.armatures.new("Chain")
    root = bpy.data.objects.new("Chain", data)
    bpy.context.scene.collection.objects.link(root)
    select(root)
    bpy.ops.object.mode_set(mode="EDIT")
    names = []
    try:
        point = (low + high) / 2
        point[axis] = low[axis]
        parent = None
        for index in range(count):
            bone = data.edit_bones.new(f"Chain_{index + 1}")
            names.append(bone.name)
            bone.head = point
            point[axis] += step
            bone.tail = point
            if parent:
                bone.parent = parent
                bone.use_connect = True
            parent = bone
    finally:
        bpy.ops.object.mode_set(mode="OBJECT")
    for item in meshes:
        transform = item.matrix_world.copy()
        item.parent = root
        item.matrix_world = transform
        item.modifiers.new("Chain", "ARMATURE").object = root
        groups = [item.vertex_groups.new(name=name) for name in names]
        for vertex in item.data.vertices:
            height = ((transform @ vertex.co)[axis] - low[axis]) / step - 0.5
            height = max(0, min(count - 1, height))
            first = math.floor(height)
            blend = height - first
            groups[first].add([vertex.index], 1 - blend, "REPLACE")
            if blend:
                groups[first + 1].add([vertex.index], blend, "REPLACE")
    return True, f"Rigged the model with {count} connected bones."


def ao_material(original, image, uv):
    material = original.copy() if original else bpy.data.materials.new("Baked")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    source = nodes.new("ShaderNodeUVMap")
    source.uv_map = uv
    links.new(source.outputs["UV"], texture.inputs["Vector"])
    # The glTF exporter recognises the Occlusion socket on this node group.
    group = bpy.data.node_groups.get("glTF Material Output")
    if group is None:
        group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        group.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    target = next((node for node in nodes if node.type == "GROUP" and node.node_tree == group), None)
    if target is None:
        target = nodes.new("ShaderNodeGroup")
        target.node_tree = group
    links.new(texture.outputs["Color"], target.inputs["Occlusion"])
    nodes.active = texture
    return material


def bake(meshes, args):
    size = job.integer(args, "size", 512, 64, 2048)
    job.require(size * size * len(meshes) <= 16 * 1024 * 1024,
                "Use a smaller bake size or split this model into fewer meshes.")
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 8
    for item in meshes:
        layers = item.data.uv_layers
        job.require(len(layers) < 2, "Leave one of the first two UV layers free for the bake.")
        # Blender moves a mesh's UV layers when one is added or the mesh is
        # edited, so each is kept by its name and looked up again.
        before = layers.active.name if layers.active else None
        baked = layers.new(name="Baked shadows").name
        layers.active = layers[baked]
        project(item, 0.04)
        image = bpy.data.images.new("Baked shadows", width=size, height=size, alpha=False)
        image.colorspace_settings.name = "Non-Color"
        if not item.material_slots:
            item.data.materials.append(None)
        for slot in item.material_slots:
            slot.material = ao_material(slot.material, image, baked)
        job.finished(bpy.ops.object.bake(type="AO", uv_layer=baked, use_clear=True,
                                         margin=max(1, size // 128)),
                     "Ambient occlusion baking needs Cycles and a mesh with surface area.")
        image.pack()
        if before is not None:
            layers = item.data.uv_layers
            layers.active = layers[before]
    return True, f"Baked {len(meshes)} ambient occlusion maps at {size} pixels."


JOBS = {
    "lighten_model": lighten.reduce,
    "retopologise_model": retopologise,
    "unwrap_model": unwrap,
    "rig_model": rig,
    "bake_model": bake,
}


def verify_result(document, action):
    """A completed export can still omit a map or skin. Keep the original in that case."""
    parts = [part for mesh in document.get("meshes", []) for part in mesh["primitives"]]
    job.require(parts, "Blender exported no mesh.")
    for part in parts:
        attributes = part["attributes"]
        if action is unwrap:
            job.require("TEXCOORD_0" in attributes, "Blender exported no UV layout.")
        if action is rig:
            job.require(document.get("skins") and {"JOINTS_0", "WEIGHTS_0"} <= attributes.keys(),
                        "Blender could not export the skin and bones.")
        if action is bake:
            ao = document["materials"][part["material"]].get("occlusionTexture")
            job.require(ao and f"TEXCOORD_{ao.get('texCoord', 0)}" in attributes,
                        "Blender could not embed the baked shadows and their UVs.")


def process(folder, entry, action, args):
    job.finished(bpy.ops.wm.read_factory_settings(use_empty=True), "Could not start Blender.")
    job.import_glb(bpy, os.path.join(folder, entry["file"]))
    meshes = [item for item in bpy.data.objects if item.type == "MESH"]
    job.require(meshes and all(item.data.polygons for item in meshes), "Choose a model with faces.")
    target = job.integer(args, "faces", 2000, 20, 200000) if action is retopologise else 0
    job.check_mesh_budget(meshes, target)
    for item in meshes:
        if item.data.users > 1:
            item.data = item.data.copy()
    changed, message = action(meshes, args)
    if changed:
        # Apply modifiers created by a trusted add-on as well as Decimate.
        current = [item for item in bpy.data.objects if item.type == "MESH"]
        job.check_mesh_budget(current)
        apply = any(mod.type != "ARMATURE" for item in current for mod in item.modifiers)
        job.require(not apply or not job.has_shapes(current),
                    "Applying modifiers would remove shape keys. Edit a copy in Blender.")
        job.export_glb(bpy, folder, entry, verify=lambda doc: verify_result(doc, action),
                       export_apply=apply)
    return message
