# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.zbrush-bridge.txt.
"""Finish a saved ZBrush sculpt in the person's own background Blender."""

import json
from pathlib import Path
import runpy
import tempfile
from types import SimpleNamespace

import bpy

bridge = SimpleNamespace(**runpy.run_path(str(Path(__file__).with_name("exchange.py"))))


def done(result):
    bridge.check("FINISHED" in result, "Blender cancelled the operation. The model was left alone.")


def triangles(item):
    return sum(len(face.vertices) - 2 for face in item.data.polygons)


def reduce_mesh(high, keep, cells):
    low = high.copy()
    low.data = high.data.copy()
    bpy.context.collection.objects.link(low)
    high.select_set(False)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    if cells:
        low.data.remesh_voxel_size = max(high.dimensions) / cells
        done(bpy.ops.object.voxel_remesh())
    before = triangles(high)
    available = triangles(low)
    bridge.check(available > 0, "The remesh came back empty. Try a closed solid or a finer grid.")
    ratio = before * keep / available
    if ratio < 1:
        modifier = low.modifiers.new("Reduce sculpt", "DECIMATE")
        modifier.ratio = ratio
        modifier.use_collapse_triangulate = True
        done(bpy.ops.object.modifier_apply(modifier=modifier.name))
    bridge.check(0 < triangles(low) < before,
                 "Could not reduce this sculpt. Try a larger mesh or a different keep fraction.")
    return low


def bake(high, low, size):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 8
    for item in (high, low):
        for face in item.data.polygons:
            face.use_smooth = True
    done(bpy.ops.object.mode_set(mode="EDIT"))
    done(bpy.ops.mesh.select_all(action="SELECT"))
    done(bpy.ops.uv.smart_project(island_margin=0.01))
    done(bpy.ops.object.mode_set(mode="OBJECT"))
    high.select_set(True)
    material = bpy.data.materials.new("Baked sculpt")
    material.use_nodes = True
    low.data.materials.clear()
    low.data.materials.append(material)
    nodes, links = material.node_tree.nodes, material.node_tree.links
    extent = max(high.dimensions)
    baked = {}
    for kind in ("NORMAL", "AO"):
        image = bpy.data.images.new("Sculpt " + kind, width=size, height=size, alpha=False)
        image.colorspace_settings.name = "Non-Color"
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        nodes.active = node
        done(bpy.ops.object.bake(type=kind, use_selected_to_active=True, normal_space="TANGENT",
                                 cage_extrusion=extent * 0.04, max_ray_distance=extent * 0.1,
                                 margin=max(1, size // 256)))
        image.pack()
        baked[kind] = node.outputs["Color"]
    normal = nodes.new("ShaderNodeNormalMap")
    links.new(baked["NORMAL"], normal.inputs["Color"])
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    links.new(normal.outputs["Normal"], shader.inputs["Normal"])
    # The glTF exporter reads occlusion from this named material input.
    output = nodes.new("ShaderNodeGroup")
    group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    group.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    output.node_tree = group
    links.new(baked["AO"], output.inputs["Occlusion"])
    high.select_set(False)


def finish(job):
    keep = job.args.get("keep", 0.25)
    bridge.check(type(keep) in (float, int) and 0.02 <= keep <= 0.95,
                 "Choose a fraction from 0.02 to 0.95.")
    cells = job.args.get("cells", 64)
    bridge.check(type(cells) is int and 16 <= cells <= 128, "Choose 16 to 128 cells.")
    size = job.args.get("resolution", 512)
    bridge.check(type(size) is int and size in (128, 256, 512, 1024, 2048),
                 "Choose 128, 256, 512, 1024 or 2048 pixels.")
    done(bpy.ops.wm.read_factory_settings(use_empty=True))
    with tempfile.TemporaryDirectory(dir=job.folder) as temp:
        path = Path(temp) / "Sculpt.obj"
        with path.open("x", encoding="ascii") as stream:
            bridge.write_obj(job.sculpt(), stream)
        done(bpy.ops.wm.obj_import(filepath=str(path), forward_axis="NEGATIVE_Z", up_axis="Y"))
        high, = bpy.context.selected_objects
        before = triangles(high)
        bridge.check(before and max(high.dimensions) > 0, bridge.BAD_SCULPT)
        maps = job.tool != "export_sculpt"
        if maps:
            low = reduce_mesh(high, keep, cells if job.tool == "remesh_sculpt" else None)
            bake(high, low, size)
            after = triangles(low)
        else:
            after = before
        output = Path(temp) / "Game.glb"
        done(bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB",
                                       use_selection=True, export_animations=False))
        data = bridge.read(output)
        doc, _ = bridge.header(data)
        bridge.check(len(doc["meshes"]) == 1, "Blender could not isolate the finished model.")
        if maps:
            material = doc["materials"][0]
            bridge.check("normalTexture" in material and "occlusionTexture" in material,
                         "Blender could not embed both baked maps. Check Cycles and the glTF exporter.")
        job.publish(data)
    if maps:
        return f"{before:,} to {after:,} triangles with {size}px normal and occlusion maps."
    return f"Full sculpt exported with {after:,} triangles and no maps."


if __name__ == "__main__":
    folder = bridge.folder()
    try:
        answer = {"says": finish(bridge.Job(folder, editing=False))}
    except Exception as error:
        answer = {"problem": str(error) if isinstance(error, bridge.Problem) else
                  "Could not finish the sculpt. Check the mesh, available memory and Blender installation."}
    bridge.write(folder / "said.json", json.dumps(answer).encode())
