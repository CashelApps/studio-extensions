# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.blender-bridge.txt.
"""Discover registered add-on operators. Run only a person's local choices."""

import math
import os
import re

import bpy
import cashel_job as job

LOCAL = "cashel-operators.json"
NAME = re.compile(r"[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*")
DENIED = "Choose a registered operator you have approved in your local cashel-operators.json."


def registered():
    # Normal jobs start with factory settings. Only these two tools need
    # the user's enabled add-ons. Never install, enable or import by name.
    job.finished(bpy.ops.wm.read_userpref(), "Save your Blender preferences first.")
    bpy.context.preferences.filepaths.use_scripts_auto_execute = False
    enabled = sorted(bpy.context.preferences.addons.keys(), key=len, reverse=True)
    found = {}
    for category in dir(bpy.ops):
        if category.startswith("_"):
            continue
        group = getattr(bpy.ops, category)
        for action in dir(group):
            name = f"{category}.{action}"
            if not NAME.fullmatch(name):
                continue
            op = getattr(group, action)
            try:
                data = op.get_rna_type()
            except (AttributeError, KeyError, RuntimeError):
                continue
            cls = bpy.types.Operator.bl_rna_get_subclass_py(data.identifier)
            if cls is None:
                continue
            for addon in enabled:
                if cls.__module__ == addon or cls.__module__.startswith(addon + "."):
                    found[name] = (addon, op, data)
                    break
    return found


def approved():
    path = os.path.join(bpy.utils.user_resource("CONFIG"), LOCAL)
    if not os.path.lexists(path):
        return {}
    job.require(os.path.isabs(path) and os.path.isfile(job.checked(path)), DENIED)
    return job.read_json(path, 64 * 1024)


def properties(data):
    return {p.identifier: p for p in data.properties if p.identifier != "rna_type"}


def permitted(name, addon, data, choices):
    if choices.get(name) != addon:
        return False
    # Refuse operators with file selectors, even for an empty argument list.
    for prop in properties(data).values():
        if prop.identifier in {"filepath", "files", "directory", "filename",
                               "script", "code", "expression", "command"} or (
                prop.type == "STRING" and prop.subtype in {"DIR_PATH", "FILE_PATH", "FILE_NAME"}):
            return False
    return True


def options(prop):
    if prop.is_readonly or prop.is_hidden or getattr(prop, "is_array", False):
        return None
    if prop.type in {"INT", "FLOAT"}:
        return f"{prop.type} {prop.hard_min}..{prop.hard_max}"
    if prop.type == "BOOLEAN":
        return "BOOLEAN"
    if prop.type == "ENUM" and not prop.is_enum_flag:
        choices = [item.identifier for item in prop.enum_items if item.identifier]
        if choices:
            return "ENUM " + "|".join(choices)
    return None


def settings(data, values):
    job.require(isinstance(values, dict) and len(values) <= 64,
                "Give at most 64 settings as one object.")
    fields = properties(data)
    for key, value in values.items():
        field = fields.get(key)
        job.require(field is not None and options(field),
                    "Use a listed numeric, checkbox or choice setting.")
        if field.type == "BOOLEAN":
            ok = type(value) is bool
        elif field.type == "ENUM":
            ok = isinstance(value, str) and value and value in field.enum_items.keys()
        else:
            ok = (type(value) in (float, int) and field.hard_min <= value <= field.hard_max
                  and math.isfinite(value) and (field.type == "FLOAT" or type(value) is int))
        job.require(ok, "An operator setting is out of range or has the wrong type.")
    return values


def describe(args):
    found, choices = registered(), approved()
    wanted = args.get("operator")
    lines = []
    if wanted is not None:
        job.require(isinstance(wanted, str) and wanted in found,
                    "Choose an operator listed by an enabled Blender add-on.")
        addon, _, data = found[wanted]
        for key, prop in properties(data).items():
            text = options(prop)
            detail = f"{text} (default {prop.default})" if text else f"{prop.type} (manual only)"
            lines.append(f"{key} {detail}")
        if not lines:
            lines.append("No settings.")
    else:
        for name, (addon, _, data) in sorted(found.items()):
            flag = "approved" if permitted(name, addon, data, choices) else "manual"
            lines.append(f"{name} ({addon}, {flag})")
        if not lines:
            lines.append("No add-on operators registered. Enable the add-on in Blender first.")
    # Keep every setting reachable, even for a long list of enum choices.
    pages = [""]
    for line in lines:
        for offset in range(0, len(line), 1500):
            part = line[offset:offset + 1500]
            if len(pages[-1]) + len(part) >= 1600:
                pages.append("")
            pages[-1] += part + "\n"
    page = job.integer(args, "page", 1, 1, len(pages))
    return f"Blender add-ons {page}/{len(pages)}\n{pages[page - 1].rstrip()}"


def selection(args, choices):
    if "operator" not in args:
        button = choices.get("button")
        job.require(isinstance(button, dict) and "operator" in button and "settings" not in args,
                    "Choose a button operator and its settings in your local cashel-operators.json.")
        args = button
    name = args.get("operator")
    job.require(isinstance(name, str) and NAME.fullmatch(name) and name in choices, DENIED)
    return name, args.get("settings", {})


def run(meshes, args):
    choices = approved()
    name, requested = selection(args, choices)
    found = registered()
    job.require(name in found, DENIED)
    addon, op, data = found[name]
    job.require(permitted(name, addon, data, choices), DENIED)
    values = settings(data, requested)
    bpy.ops.object.select_all(action="DESELECT")
    for item in meshes:
        item.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    job.require(op.poll(), "This operator needs another context. Use it manually in Blender.")
    job.finished(op("EXEC_DEFAULT", **values), "The add-on cancelled this operation.")
    job.require(any(m.type == "MESH" and m.data.polygons for m in bpy.context.scene.objects),
                "The add-on left no mesh to return.")
    return True, f"Ran {name}."
