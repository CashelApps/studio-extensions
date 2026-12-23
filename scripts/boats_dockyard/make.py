"""Writes the Dockyard's pages, its tools' inputs and their manifest entries.

    python scripts/boats_dockyard/make.py          # write them
    python scripts/boats_dockyard/make.py --check  # say whether they are up to date

The Dockyard is one form of about fifty controls that a dozen tools read, so
each control is written once here and goes into the page and into the input
of every tool that takes it. `facts.json` holds what comes from the plugin's
own rules. When they change, `facts.luau` beside this file prints it again and
`--facts` keeps what it prints:

    luau first-party/boats-and-sea scripts/boats_dockyard/facts.luau | python scripts/boats_dockyard/make.py --facts
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
PLUGIN = HERE.parents[1] / "first-party" / "boats-and-sea"
if "--facts" in sys.argv:
    printed = json.dumps(json.load(sys.stdin), indent=1, ensure_ascii=False, sort_keys=True)
    # A row of numbers reads better on one line.
    printed = re.sub(r"\[[-\d.,\s]+\]", lambda row: re.sub(r"\s+", " ", row[0]).replace("[ ", "[").replace(" ]", "]"), printed)
    (HERE / "facts.json").write_text(printed + "\n")
FACTS = json.loads((HERE / "facts.json").read_text())
START = FACTS["start"]
KINDS = [kind["name"] for kind in FACTS["kinds"]]

# What the pages show live, and where each tool's answer is found.
READS = ["read_design", "read_sailing", "read_stability", "read_holes", "read_weather", "read_fleet", "read_saved"]
D, S, T, H, W, F, KEPT = (f"read.{name}" for name in READS)


# Parts ---------------------------------------------------------------------


def part(name, props=None, children=None, **rest):
    """One Astryx part. `bind`, `when`, `run`, `key` and the rest go beside it."""
    out = {"astryx": name}
    out.update({key: value for key, value in rest.items() if value is not None})
    if props:
        out["props"] = props
    if children is not None:
        out["children"] = children
    return out


def column(*children, gap=4, padding=None, **rest):
    return part("VStack", {"gap": gap} | ({"padding": padding} if padding else {}), list(children), **rest)


def row(*children, gap=2, between=False, wrap=True, **rest):
    props = {"gap": gap, "vAlign": "center"}
    if between:
        props["hAlign"] = "between"
    if wrap:
        props["wrap"] = "wrap"
    return part("HStack", props, list(children), **rest)


def section(title, *children, note=None, gap=3, **rest):
    """A card with a title. A chart says its own, so its card needs none."""
    top = [row(heading(title), words(note, kind="supporting"), between=True)] if note else [heading(title)]
    return part("Card", {"padding": 4}, [column(*(top if title else []), *children, gap=gap)], **rest)


def folded(title, *children, note=None, is_open=False, **rest):
    props = {"trigger": title, "defaultIsOpen": is_open}
    if note:
        props["note"] = note
    return part("Collapsible", props, [column(*children, gap=3)], **rest)


def words(text=None, bind=None, kind="body", **rest):
    props = {"type": kind}
    if bind:
        return part("Text", props, bind={"children": bind}, **rest)
    return part("Text", props, text, **rest)


def heading(text=None, bind=None, level=3):
    return part("Heading", {"level": level}, None if bind else text, bind={"children": bind} if bind else None)


def button(label, run=None, variant="secondary", icon=None, args=None, tooltip=None, size=None, **rest):
    props = {"label": label, "variant": variant}
    if icon:
        props["icon"] = icon
    if tooltip:
        props["tooltip"] = tooltip
    if size:
        props["size"] = size
    return part("Button", props, run=run, args=args, **rest)


def opens(page):
    """A page to turn to. `chosen` is an item to show there, and a page with none by that name just opens."""
    return {"page": page, "chosen": page}


def sure(label, run, title, description, action, args=None, icon="trash", size="sm", **rest):
    """A button that asks first, for what takes something away."""
    return part(
        "AlertDialog",
        {
            "button": {"label": label, "icon": icon, "variant": "secondary", "size": size},
            "title": title,
            "description": description,
            "actionLabel": action,
            "cancelLabel": "Keep it",
            "actionVariant": "destructive",
        },
        run=run,
        args=args,
        **rest,
    )


def banner(status, title=None, description=None, bind=None, actions=None, **rest):
    props = {"status": status}
    if title:
        props["title"] = title
    if description:
        props["description"] = description
    return part("Banner", props, bind=bind, slots={"endContent": actions} if actions else None, **rest)


def is_(key, value):
    return {"key": key, "is": value}


def isnt(key, value):
    return {"key": key, "not": value}


def on(key):
    return {"key": key}


# Controls --------------------------------------------------------------------
#
# Each control is a part on a page and a property of the inputs of the tools
# that take it: `CONTROLS` gathers the second as the first is drawn.

CONTROLS: dict[str, dict] = {}


def takes(key, schema, about):
    CONTROLS[key] = {**schema, "description": about}


def slider(key, label, low, high, default, about, step=1, says=None, input_low=None, input_high=None, whole=False, **rest):
    props = {"label": label, "min": low, "max": high, "step": step, "valueDisplay": "text"}
    takes(key, {"type": "integer" if whole else "number", "minimum": low if input_low is None else input_low, "maximum": high if input_high is None else input_high}, about)
    return part("Slider", props, key=key, default=default, bind={"description": says} if says else None, **rest)


def share(key, label, what, says, high=300, **rest):
    """A slider in hundredths of what the kind usually has, with its size under its name."""
    return slider(
        f"{key}_share",
        label,
        25 if key not in ("sail", "rudder", "pump", "keel") else 0,
        high,
        100,
        f"{what}, as a percentage of what this kind of boat has at this size: 100 is usual.",
        step=5,
        says=f"{D}.sizes.{says}",
        input_high=400,
        **rest,
    )


def selector(key, label, options, default, about, description=None, hidden=False, **rest):
    values, shown = [], []
    for one in options:
        value, name, more = one if len(one) == 3 else (*one, None)
        values.append(value)
        shown.append({"value": value, "label": name, **({"description": more} if more else {})})
    props = {"label": label, "options": shown}
    if description:
        props["description"] = description
    if hidden:
        props["isLabelHidden"] = True
    takes(key, {"type": "string", "enum": values}, about)
    return part("Selector", props, key=key, default=default, **rest)


def segments(key, label, options, default, about, layout="fill", **rest):
    takes(key, {"type": "string", "enum": [value for value, _ in options]}, about)
    return part(
        "SegmentedControl",
        {"label": label, "layout": layout, "size": "sm"},
        [part("SegmentedControlItem", {"value": value, "label": name}) for value, name in options],
        key=key,
        default=default,
        **rest,
    )


def switch(key, label, default, about, description=None, **rest):
    props = {"label": label, "labelPosition": "start", "labelSpacing": "spread"}
    if description:
        props["description"] = description
    takes(key, {"type": "boolean"}, about)
    return part("Switch", props, key=key, default=default, **rest)


def colour(key, label, default, about, swatches):
    takes(key, {"type": "string", "pattern": "^#[0-9a-fA-F]{6}$"}, about)
    return part("Colour", {"label": label, "swatches": [{"label": name, "hex": hex_} for name, hex_ in swatches]}, key=key, default=default)


def number(key, label, low, high, default, about, step=None, units=None, whole=False, description=None, **rest):
    props = {"label": label, "min": low, "max": high}
    if step:
        props["step"] = step
    if units:
        props["units"] = units
    if whole:
        props["isIntegerOnly"] = True
    if description:
        props["description"] = description
    takes(key, {"type": "integer" if whole else "number", "minimum": low, "maximum": high}, about)
    return part("NumberInput", props, key=key, default=default, **rest)


def text(key, label, about, placeholder=None, description=None, limit=80, **rest):
    props = {"label": label, "hasClear": True}
    if placeholder:
        props["placeholder"] = placeholder
    if description:
        props["description"] = description
    takes(key, {"type": "string", "maxLength": limit}, about)
    return part("TextInput", props, key=key, default="", **rest)


def object_field(key, label, about, tip=None):
    takes(key, {"type": "string"}, about)
    field = {"kind": "object", "key": key, "label": label}
    if tip:
        field["about"] = tip
    return {"field": field}


# Drawings ----------------------------------------------------------------------


def of(path, times=None, plus=None):
    out = {"of": path}
    if times is not None:
        out["times"] = times
    if plus is not None:
        out["plus"] = plus
    return out


def live_ring(root, name, count, start=1):
    return [[of(f"{root}.{name}x{i}"), of(f"{root}.{name}y{i}")] for i in range(start, count + 1)]


def poly(points, **rest):
    return {"step": "polyline", "points": points, **rest}


def line(x1, y1, x2, y2, **rest):
    return {"step": "line", "x1": x1, "y1": y1, "x2": x2, "y2": y2, **rest}


def said(x, y, what, **rest):
    return {"step": "text", "x": x, "y": y, "text": what, **rest}


def group(steps, **rest):
    return {"step": "group", "steps": steps, **rest}


# A person 1 high, standing on 0: drawn at 1.75 m to give a boat its size.
PERSON = [
    {"step": "circle", "x": 0, "y": -0.9, "r": 0.09, "fill": "muted"},
    poly([[-0.13, -0.78], [0.13, -0.78], [0.1, -0.42], [0.08, 0], [-0.08, 0], [-0.1, -0.42]], closed=True, fill="muted"),
]

SHEET = {"hull": "surface", "ink": "text", "sail": "yellow-soft", "house": "grey-soft", "sea": "blue"}


def blueprint():
    """The boat from its side, on the Design page."""
    at = f"{D}.side"
    steps = [poly(live_ring(at, f"s{i}", 4), closed=True, fill=SHEET["sail"], stroke="muted", width=1, opacity=of(f"{at}.s{i}")) for i in range(1, 11)]
    steps += [poly(live_ring(at, f"m{i}", 2), stroke=SHEET["ink"], width=3, opacity=of(f"{at}.m{i}")) for i in range(1, 4)]
    steps += [
        poly(live_ring(at, "k", 4), closed=True, fill="muted", opacity=of(f"{at}.fin")),
        poly(live_ring(at, "c", 4), closed=True, fill=SHEET["house"], stroke=SHEET["ink"], width=1.5, opacity=of(f"{at}.top")),
        poly(live_ring(at, "h", 51), closed=True, fill=SHEET["hull"], stroke=SHEET["ink"], width=2.5),
    ]
    steps += [poly(live_ring(at, f"w{i}", 2), stroke="muted", width=1.5, dashed=True, opacity=of(f"{at}.w{i}")) for i in range(1, 6)]
    water = of(f"{at}.water")
    steps += [
        {"step": "rect", "x": 0, "y": water, "w": 640, "h": of(f"{at}.water", -1, 380), "r": 0, "fill": "blue-soft", "opacity": 0.55},
        line(0, water, 640, water, stroke=SHEET["sea"], width=2),
        group(PERSON, move=[34, water], scale=of(f"{at}.person")),
        line(of(f"{at}.x1"), of(f"{at}.under"), of(f"{at}.x2"), of(f"{at}.under"), stroke="muted", width=1),
        line(of(f"{at}.x1"), of(f"{at}.under", 1, -5), of(f"{at}.x1"), of(f"{at}.under", 1, 5), stroke="muted", width=1),
        line(of(f"{at}.x2"), of(f"{at}.under", 1, -5), of(f"{at}.x2"), of(f"{at}.under", 1, 5), stroke="muted", width=1),
        said(of(f"{at}.middle"), of(f"{at}.under", 1, 16), of(f"{at}.length_words"), align="middle", size="label", fill="muted"),
        line(of(f"{at}.x2", 1, 22), water, of(f"{at}.x2", 1, 22), of(f"{at}.deep"), stroke="muted", width=1),
        line(of(f"{at}.x2", 1, 17), of(f"{at}.deep"), of(f"{at}.x2", 1, 27), of(f"{at}.deep"), stroke="muted", width=1),
        said(of(f"{at}.x2", 1, 30), of(f"{at}.needs_y"), of(f"{at}.needs_words"), size="label", fill="muted"),
        {"step": "circle", "x": of(f"{at}.gx"), "y": of(f"{at}.gy"), "r": 6, "fill": "surface", "stroke": "red", "width": 2},
        {"step": "circle", "x": of(f"{at}.gx"), "y": of(f"{at}.gy"), "r": 2, "fill": "red"},
    ]
    return {"w": 640, "h": 380, "steps": steps}


def leaning():
    """The boat from astern, leaned over, on the Stability page."""
    at = f"{T}.end_on"
    boat = [
        poly(live_ring(at, "k", 2), stroke="muted", width=5, opacity=of(f"{at}.fin")),
        poly(live_ring(at, "m", 2), stroke=SHEET["ink"], width=3, opacity=of(f"{at}.mast")),
        poly(live_ring(at, "c", 4), closed=True, fill=SHEET["house"], stroke=SHEET["ink"], width=1.5, opacity=of(f"{at}.top")),
        poly(live_ring(at, "d", 2), stroke=SHEET["ink"], width=5, opacity=of(f"{at}.deck")),
    ]
    boat += [poly(live_ring(at, f"r{i}", 22), closed=True, fill=SHEET["hull"], stroke=SHEET["ink"], width=2.5, opacity=of(f"{at}.r{i}")) for i in range(1, 4)]
    water = of(f"{at}.water")
    gx, gy, bx, by = (of(f"{at}.{name}") for name in ("gx", "gy", "bx", "by"))
    return {
        "w": 440,
        "h": 300,
        "steps": [
            group(boat, move=[gx, gy], turn=of(f"{at}.turn")),
            {"step": "rect", "x": 0, "y": water, "w": 440, "h": of(f"{at}.water", -1, 300), "r": 0, "fill": "blue-soft", "opacity": 0.55},
            line(0, water, 440, water, stroke=SHEET["sea"], width=2),
            line(bx, by, bx, of(f"{at}.by", 1, -62), stroke="green", width=4, opacity=of(f"{at}.up")),
            poly([[of(f"{at}.bx", 1, -7), of(f"{at}.by", 1, -58)], [of(f"{at}.bx", 1, 7), of(f"{at}.by", 1, -58)], [bx, of(f"{at}.by", 1, -72)]], closed=True, fill="green", opacity=of(f"{at}.up")),
            line(bx, by, bx, of(f"{at}.by", 1, -62), stroke="red", width=4, opacity=of(f"{at}.over")),
            poly([[of(f"{at}.bx", 1, -7), of(f"{at}.by", 1, -58)], [of(f"{at}.bx", 1, 7), of(f"{at}.by", 1, -58)], [bx, of(f"{at}.by", 1, -72)]], closed=True, fill="red", opacity=of(f"{at}.over")),
            line(gx, gy, gx, of(f"{at}.gy", 1, 62), stroke="text", width=4),
            poly([[of(f"{at}.gx", 1, -7), of(f"{at}.gy", 1, 58)], [of(f"{at}.gx", 1, 7), of(f"{at}.gy", 1, 58)], [gx, of(f"{at}.gy", 1, 72)]], closed=True, fill="text"),
            {"step": "circle", "x": gx, "y": gy, "r": 6, "fill": "surface", "stroke": "text", "width": 2},
        ],
    }


def polar():
    """The boat's speed at every angle to the wind, on the Sailing page."""
    at = f"{S}.polar"
    rings = [186 / 3 * i for i in (1, 2, 3)]
    steps = [{"step": "circle", "x": 220, "y": 220, "r": r, "stroke": "border", "width": 1} for r in rings]
    steps += [line(220, 34, 220, 406, stroke="border", width=1), line(34, 220, 406, 220, stroke="border", width=1)]
    steps += [
        poly(live_ring(at, "p", 72), closed=True, fill="blue-soft", stroke="accent", width=2.5, opacity=of(f"{at}.up")),
        line(220, 220, of(f"{at}.ux"), of(f"{at}.uy"), stroke="yellow", width=2, dashed=True, opacity=of(f"{at}.up")),
        {"step": "circle", "x": of(f"{at}.ux"), "y": of(f"{at}.uy"), "r": 5, "fill": "yellow", "opacity": of(f"{at}.up")},
        line(220, 220, of(f"{at}.dx"), of(f"{at}.dy"), stroke="green", width=2, dashed=True, opacity=of(f"{at}.up")),
        {"step": "circle", "x": of(f"{at}.dx"), "y": of(f"{at}.dy"), "r": 5, "fill": "green", "opacity": of(f"{at}.up")},
        line(220, 4, 220, 22, stroke=SHEET["sea"], width=3),
        poly([[213, 20], [227, 20], [220, 32]], closed=True, fill=SHEET["sea"]),
        said(232, 18, "Wind", size="label", fill="muted"),
    ]
    steps += [said(224, 220 - r + 14, of(f"{at}.ring{i}"), size="label", fill="muted") for i, r in enumerate(rings, 1)]
    return {"w": 440, "h": 440, "steps": steps}


def holds():
    """The boat with water in its holds, on the Holes page."""
    at = f"{H}.drawing"
    boat = [poly(live_ring(at, "h", 51), closed=True, fill=SHEET["hull"])]
    for i in range(1, 7):
        boat.append(poly(live_ring(at, f"t{i}", 24), closed=True, fill="blue", opacity=of(f"{at}.o{i}")))
        boat.append(line(of(f"{at}.wx{i}"), of(f"{at}.wy{i}"), of(f"{at}.wx{i}"), of(f"{at}.wf{i}"), stroke=SHEET["ink"], width=2, opacity=of(f"{at}.w{i}")))
    boat.append(poly(live_ring(at, "h", 51), closed=True, stroke=SHEET["ink"], width=2.5))
    hole = {"step": "circle", "x": of(f"{at}.hx"), "y": of(f"{at}.hy"), "r": of(f"{at}.hr"), "fill": "red-soft", "stroke": "red", "width": 2.5}
    water = of(f"{at}.water")
    return {
        "w": 640,
        "h": 300,
        "steps": [
            group(boat, move=[of(f"{at}.cx"), of(f"{at}.cy")], turn=of(f"{at}.turn")),
            {"step": "rect", "x": 0, "y": water, "w": 640, "h": of(f"{at}.water", -1, 300), "r": 0, "fill": "blue-soft", "opacity": 0.45},
            line(0, water, 640, water, stroke=SHEET["sea"], width=2),
            group([hole], move=[of(f"{at}.cx"), of(f"{at}.cy")], turn=of(f"{at}.turn")),
        ],
    }


def plainer(points, by=1.5):
    """A line with the points a straight run doesn't need taken out."""
    if len(points) < 3:
        return points
    (x1, y1), (x2, y2) = points[0], points[-1]
    long = ((x2 - x1) ** 2 + (y2 - y1) ** 2) ** 0.5
    most, at = 0.0, 0
    for i, (x, y) in enumerate(points[1:-1], 1):
        off = abs((x2 - x1) * (y1 - y) - (x1 - x) * (y2 - y1)) / long if long else ((x - x1) ** 2 + (y - y1) ** 2) ** 0.5
        if off > most:
            most, at = off, i
    if most <= by:
        return [points[0], points[-1]]
    return plainer(points[: at + 1], by)[:-1] + plainer(points[at:], by)


def outline(kind):
    """A kind of boat on its card."""
    d = kind["drawing"]
    steps = [poly(ring, closed=True, fill=SHEET["sail"], stroke="muted", width=2) for ring in d["sails"]]
    steps += [poly(ring, stroke=SHEET["ink"], width=5) for ring in d["masts"]]
    if "fin" in d:
        steps.append(poly(d["fin"], closed=True, fill="muted"))
    if "top" in d:
        steps.append(poly(d["top"], closed=True, fill=SHEET["house"], stroke=SHEET["ink"], width=3))
    steps.append(poly(plainer(d["hull"]), closed=True, fill=SHEET["hull"], stroke=SHEET["ink"], width=4))
    steps.append({"step": "rect", "x": 0, "y": d["water"], "w": 640, "h": 380 - d["water"], "r": 0, "fill": "blue-soft", "opacity": 0.6})
    steps.append(line(0, d["water"], 640, d["water"], stroke=SHEET["sea"], width=3))
    steps.append(group(PERSON, move=[60, d["water"]], scale=d["person"]))
    return {"w": 640, "h": 380, "steps": steps}


def course(one):
    """A course from above on its card, the wind blowing down it."""
    points = [one["line"], *one["marks"]]
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    wide, tall = max(xs) - min(xs), max(ys) - min(ys)
    scale = min(150 / max(wide, 1), 84 / max(tall, 1))
    cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2

    def at(p):
        return [round(100 + (p[0] - cx) * scale, 1), round(62 + (p[1] - cy) * scale, 1)]

    drawn = [at(p) for p in points]
    steps = [poly(drawn, stroke="accent", width=2, dashed=True)]
    steps += [{"step": "circle", "x": p[0], "y": p[1], "r": 4.5, "fill": "yellow"} for p in drawn[1:-1]]
    sx, sy = drawn[0]
    steps.append(line(sx - 12, sy, sx + 12, sy, stroke="text", width=3))
    steps += [line(16, 8, 16, 26, stroke="blue", width=2.5), poly([[11, 24], [21, 24], [16, 33]], closed=True, fill="blue")]
    return {"w": 200, "h": 120, "steps": steps}


def draw(steps, height, label):
    return {"draw": steps, "height": height, "label": label}


# Pages ---------------------------------------------------------------------------

ADD_SEA = button("Add a sea", "add_sea", variant="primary", icon="waves", size="sm")


def dry(root):
    return banner(
        "info",
        "This game has no water yet",
        "Boats float on any sea, lake or pool. Add a sea and it lies just under the land, so nothing floods.",
        actions=[ADD_SEA],
        when=on(f"{root}.dry"),
    )


def flat(root):
    return banner("warning", "This is a 2D game", "Boats float, sail and sink in 3D games. You can still design one here.", when=on(f"{root}.flat"))


def an(noun):
    return ("an " if noun[0] in "aeiou" else "a ") + noun


def boats_page():
    cards = []
    for kind in FACTS["kinds"]:
        cards.append(
            part(
                "ClickableCard",
                {"label": f"Start from {an(kind['label'].lower())}", "padding": 3},
                [
                    column(
                        draw(outline(kind), 118, f"{kind['label']} from the side"),
                        row(heading(kind["label"], level=4), words(kind["drawing"]["title"].split(", ")[1], kind="supporting"), between=True, wrap=False),
                        words(kind["about"], kind="supporting"),
                        gap=1.5,
                    )
                ],
                run="load_design",
                args={"start": kind["name"]},
            )
        )
    kept = part(
        "Table",
        {
            "columns": [
                {"key": "name", "header": "Name"},
                {"key": "kind", "header": "Boat", "width": 200},
                {"key": "words", "header": "In words", "kind": "mono"},
                {"key": "do", "header": "", "kind": "actions", "width": 190, "buttons": [{"label": "Open", "run": "load_design", "icon": "pencil"}, {"label": "Forget", "run": "save_design", "icon": "trash"}]},
            ],
            "density": "compact",
            "dividers": "rows",
        },
        bind={"data": f"{KEPT}.designs"},
        when=on(f"{KEPT}.any"),
    )
    return [
        column(
            words("Pick a boat to start from, then make it yours on the Design page. Each floats, sails and sinks by its own size, shape and weight."),
            part("Grid", {"columns": {"minWidth": 210, "max": 4}, "gap": 3}, cards),
            section("Your saved designs", kept, words("Save one on the Design page and it waits here for your next boat.", kind="supporting", when=on(f"{KEPT}.none"))),
            gap=4,
        )
    ]


def option(items):
    return [(one["value"], one["label"], one.get("about")) for one in items]


PAINTS = [("Navy", "#1f3a5f"), ("Signal red", "#b3261e"), ("Racing green", "#1f5a3c"), ("Buff", "#d9b066"), ("White", "#f4f1e8"), ("Black", "#22262b"), ("Sky", "#6fb7d9"), ("Coral", "#ff7a59")]
WOODS = [("Teak", "#c79a63"), ("Oak", "#a5763f"), ("Weathered", "#8e8371"), ("Grey deck", "#8d99a3"), ("Red lead", "#8a3b2c"), ("White", "#eeeae0")]
CLOTHS = [("Cream", "#f7f5ef"), ("Tan", "#b5633a"), ("White", "#ffffff"), ("Black", "#2a2d31"), ("Gold", "#e7c25a"), ("Crimson", "#a3202c"), ("Aqua", "#86d3cf")]


def design_page():
    sails, engine, divided = on(f"{D}.sails"), on(f"{D}.engine"), on(f"{D}.divided")
    controls = [
        section(
            "Your boat",
            text("name", "Name", "The boat's name. A boat of the same name in the game is refitted; a new name adds another.", placeholder="Kestrel", limit=40),
            object_field("boat", "Boat in the game", "The boat in the game this design refits, by its id. Empty for a new one.", "The one this design refits. Empty, the design is a new boat."),
            row(words(bind=f"{D}.title", kind="label"), button("Change kind", icon="grid", size="sm", open=opens("boats")), between=True),
            slider("size", "Size", 50, 200, 100, "The boat's length as a percentage of its kind's usual length. The whole boat grows with it.", says=f"{D}.sizes.length", input_low=25, input_high=400),
            note="Everything grows with its size",
        ),
        folded(
            "Hull",
            selector("shape", "Shape", option(FACTS["shapes"]), START["shape"], "The hull's shape."),
            share("beam", "Beam", "How wide it is", "beam"),
            share("depth", "Hull depth", "How deep the hull is from deck to keel line", "depth"),
            share("weight", "Weight", "How heavy it is", "weight"),
            share("keel", "Keel", "How far the keel reaches below the hull", "keel"),
            slider("ballast", "Weight in the keel", 0, 70, START["ballast"], "How much of the boat's weight sits low in its keel, as a percentage. More stands it up straighter.", says=f"{D}.sizes.ballast"),
            share("rudder", "Rudder", "The rudder's area", "rudder"),
            is_open=True,
            note="Shape, width and weight",
        ),
        folded(
            "Sails",
            selector("rig", "Rig", option(FACTS["rigs"]), START["rig"], "Its sails, or none."),
            segments("masts", "Masts", [("1", "1 mast"), ("2", "2 masts"), ("3", "3 masts")], START["masts"], "How many masts it has.", when=sails),
            share("sail", "Sail area", "How much sail it carries", "sail", when=sails),
            share("mast", "Mast height", "How tall its masts are", "mast", when=sails),
            slider("crew", "Crew who lean out", 0, 1000, START["crew"], "The weight in kilograms of crew who lean out to hold the boat up.", step=5, says=f"{D}.sizes.crew", input_high=2000, when=sails),
            is_open=True,
            note="Rig, area and mast",
        ),
        folded(
            "Motor",
            selector("motor", "Driven by", option(FACTS["motors"]), START["motor"], "What drives it besides the wind."),
            share("power", "Power", "How strong its motor or its rowers are", "power", when=engine),
            share("planing", "Rises onto the water at", "The speed it lifts onto the water at", "planing", when=on(f"{D}.planes")),
            note="Oars, outboards, engines",
        ),
        folded(
            "Deck and holds",
            selector("top", "On deck", option(FACTS["tops"]), START["top"], "What stands on the deck."),
            slider("cabin_at", "Cabin, forward or aft", -34, 38, START["cabin_at"], "Where the cabin stands along the hull, in percent of its length: below 0 is forward, above it aft."),
            segments("holds", "Watertight holds", [(str(i), str(i)) for i in range(1, 7)], START["holds"], "How many parts the hull is divided into. A hole floods one at a time."),
            slider("walls", "Walls between holds", 0, 100, START["walls"], "How high the walls between holds reach, in percent. Water over the top floods the next one.", step=5, says=f"{D}.sizes.walls", when=divided),
            share("pump", "Bilge pump", "How fast its pump clears water", "pump"),
            note="Cabins, walls and the pump",
        ),
        folded(
            "Paint",
            part(
                "Grid",
                {"columns": 2, "gap": 3},
                [
                    colour("paint", "Hull", START["paint"], "The hull's colour, such as #1f3a5f.", PAINTS),
                    colour("stripe", "Stripe", START["stripe"], "The stripe's colour.", PAINTS),
                    colour("deck", "Deck", START["deck"], "The deck's colour.", WOODS),
                    colour("cloth", "Sails", START["cloth"], "The sails' colour.", CLOTHS),
                ],
            ),
            note="Hull, stripe, deck and sails",
        ),
        folded(
            "How she handles in play",
            selector(
                "sailing",
                "Who trims the sails",
                [("crew", "Her crew does", "Players only steer. The sails set themselves."), ("hands", "The players do", "Players pull the sails in and let them out, and it pays to do it well.")],
                "crew",
                "Who sets the sails in play: `crew`, by themselves, or `hands`, by the players' own controls.",
                when=sails,
            ),
            switch("moors", "Stays where she is left", True, "Whether an empty boat holds its place in the water rather than drifting away.", "Off, an empty boat drifts with the wind and current."),
            note="Sail handling and mooring",
        ),
        folded(
            "The design in words",
            part("CodeBlock", {"language": "text", "isWrapped": True}, bind={"code": f"{D}.words"}),
            text("words", "Or write one", "A design in words, for the page to open.", placeholder="cutter, length 16, sail 180, paint #1f5a3c", description="A kind, then what to change. The assistant writes these too.", limit=400),
            button("Open these words", "load_design", icon="pencil", size="sm", args={"design": {"bind": "words"}}, when=isnt("words", "")),
            note="Copy, paste or ask for one",
        ),
    ]
    build_new = button("Put it in the game", "build_boat", variant="primary", icon="waves", when=on(f"{D}.fresh"), tooltip="Launches her on the nearest open water to the player")
    refit = button("Refit her in the game", "build_boat", variant="primary", icon="check", when=on(f"{D}.standing"), tooltip="Builds the boat over again where she lies")
    another = button("Add as another", "build_boat", icon="plus", args={"another": True}, when=on(f"{D}.standing"), tooltip="Launches a second boat to this design")
    save = button("Save design", "save_design", icon="keep", tooltip="Keeps it on the Boats page")
    verdicts = part(
        "Item",
        {"density": "compact", "align": "start"},
        each=f"{D}.verdicts",
        bind={"label": "item.words", "description": "item.why"},
        slots={"startContent": [part("StatusDot", bind={"variant": "item.tone", "label": "item.words"})]},
    )
    figures = part(
        "MetadataList",
        {"columns": "multi", "orientation": "vertical"},
        [part("MetadataListItem", None, [words(bind="item.value", kind="label")], each=f"{D}.figures", bind={"label": "item.label"})],
    )
    right = [
        column(
            row(heading(bind=f"{D}.title", level=2), row(save, another, build_new, refit), between=True),
            part("Text", {"type": "supporting"}, bind={"children": f"{D}.about"}),
            dry(D),
            flat(D),
            part("Card", {"padding": 2, "variant": "muted"}, [draw(blueprint(), 380, "The boat from its side, with its waterline, length and how deep it sits")]),
            words("The red ring is where her weight balances. The person stands 1.8 m tall.", kind="supporting"),
            figures,
            section("What she is like", verdicts, gap=1),
            section(
                "On the water",
                {"stage": "preview", "height": 420},
                note="Click the water to place her, or drag her handles. Make it puts her there",
                when=on(f"{D}.ready"),
            ),
            section(
                "On the water",
                part(
                    "EmptyState",
                    {"title": "See her afloat in your game", "icon": "waves", "description": "This game hasn't taken the boats' rules yet. Take them and she floats here, moving with every slider.", "isCompact": True},
                    slots={"actions": [button("Take the boats' rules", "fix_boats", variant="primary", icon="download", args={"fix": "parts"})]},
                ),
                when=on(f"{D}.waits"),
            ),
            gap=4,
            padding=3,
        )
    ]
    return [
        {
            "split": "design",
            "panels": [
                {"label": "Settings", "min": 300, "start": 360, "ui": [column(*controls, gap=3, padding=3)]},
                {"label": "The boat", "min": 420, "start": 700, "ui": right},
            ],
        }
    ]


def sailing_page():
    under_sail, power = on(f"{S}.sails"), on(f"{S}.engine")
    return [
        column(
            heading(bind=f"{D}.title", level=2),
            part("Card", {"padding": 4}, [slider("wind_force", "Wind", 0, 12, 5, "How hard the wind blows, in the Beaufort scale from 0 to 12.", says=f"{S}.wind")]),
            part("EmptyState", {"title": "Nothing drives this boat", "icon": "waves", "description": "Give it sails, oars or a motor on the Design page and its speed shows here."}, when=on(f"{S}.still")),
            part(
                "Grid",
                {"columns": {"minWidth": 340, "max": 2}, "gap": 4},
                [
                    section(
                        "Speed at every angle to the wind",
                        draw(polar(), 400, "The boat's speed at every angle to the wind, the wind from the top"),
                        row(part("Badge", {"label": "Best way upwind", "variant": "yellow"}), words(bind=f"{S}.upwind", kind="supporting")),
                        row(part("Badge", {"label": "Best way downwind", "variant": "green"}), words(bind=f"{S}.downwind", kind="supporting")),
                        row(part("Badge", {"label": "Fastest", "variant": "blue"}), words(bind=f"{S}.fastest", kind="supporting")),
                        note="Further out is faster",
                    ),
                    column(
                        section(
                            "On each point of sail",
                            part(
                                "Table",
                                {
                                    "columns": [{"key": "way", "header": "Heading"}, {"key": "speed", "header": "Speed", "width": 84}, {"key": "heel", "header": "Leans", "width": 72}, {"key": "sail", "header": "Sail up", "width": 92}],
                                    "density": "compact",
                                    "dividers": "rows",
                                },
                                bind={"data": f"{S}.ways"},
                            ),
                        ),
                        section(
                            None,
                            part(
                                "Chart",
                                {"kind": "line", "label": "Speed across the wind", "x": "force", "unit": "kn", "xLabel": "Force of wind", "series": [{"field": "knots", "label": "Speed"}], "height": 180},
                                bind={"rows": f"{S}.forces"},
                            ),
                        ),
                        gap=4,
                    ),
                ],
                when=under_sail,
            ),
            part(
                "Grid",
                {"columns": {"minWidth": 340, "max": 2}, "gap": 4},
                [
                    section(
                        None,
                        part(
                            "Chart",
                            {"kind": "line", "label": "Lean across the wind", "x": "force", "unit": "°", "xLabel": "Force of wind", "series": [{"field": "heel", "label": "Lean"}], "height": 260},
                            bind={"rows": f"{S}.forces"},
                        ),
                        when=under_sail,
                    ),
                    section(
                        "Under power",
                        words(bind=f"{S}.engine_words", kind="label"),
                        part(
                            "Chart",
                            {
                                "kind": "line",
                                "label": "What pushes and what holds back",
                                "x": "knots",
                                "xLabel": "Knots",
                                "series": [{"field": "push", "label": "Push"}, {"field": "drag", "label": "Water's drag"}],
                                "description": "She goes as fast as where the two lines cross.",
                                "height": 220,
                            },
                            bind={"rows": f"{S}.push", "unit": f"{S}.unit"},
                        ),
                        when=power,
                    ),
                ],
            ),
            gap=4,
        )
    ]


def stability_page():
    return [
        column(
            row(heading(bind=f"{D}.title", level=2), words(bind=f"{T}.limit", kind="label"), between=True),
            part(
                "Grid",
                {"columns": {"minWidth": 340, "max": 2}, "gap": 4},
                [
                    section(
                        "Leaned over",
                        slider("heel", "Lean", 0, 180, 25, "How far the boat is leaned over, in degrees, for its drawing."),
                        draw(leaning(), 330, "The boat from behind, leaned over in the water"),
                        words(bind=f"{T}.now"),
                        note="Down is its weight, up is the water",
                    ),
                    section(
                        None,
                        part(
                            "Chart",
                            {
                                "kind": "line",
                                "label": "How hard it comes back at each lean",
                                "x": "heel",
                                "unit": "m",
                                "xLabel": "Lean, degrees",
                                "series": [{"field": "arm", "label": "Brings it back"}, {"field": "wind", "label": "Wind on its sails"}],
                                "description": "Under zero, it goes on over.",
                                "height": 300,
                            },
                            bind={"rows": f"{T}.curve"},
                        ),
                        column(
                            slider("gust_force", "Gust", 0, 12, 5, "How hard the gust on its sails blows, in the Beaufort scale from 0 to 12.", says=f"{T}.gust"),
                            gap=3,
                            when=on(f"{T}.sails"),
                        ),
                    ),
                ],
            ),
            banner("info", "To stand up better", "More beam holds her level in small waves. Weight low in the keel brings her back from big leans. Tall masts and high cabins tip her."),
            gap=4,
        )
    ]


def holes_page():
    return [
        column(
            row(heading(bind=f"{D}.title", level=2), words(bind=f"{H}.pump", kind="label"), between=True),
            *[banner(tone, bind={"title": f"{H}.ends", "description": f"{H}.hole"}, when=is_(f"{H}.tone", tone)) for tone in ("error", "warning", "success")],
            section(
                "Her holds",
                draw(holds(), 320, "The boat cut open along its length, with the hole and the water in each hold"),
                slider("hole_at", "Moment", 0, 100, 40, "How far through the flooding the drawing shows, from 0 as it is holed to 100 at the end.", says=f"{H}.now"),
                note="Drag the moment along to watch her fill",
            ),
            part(
                "Grid",
                {"columns": {"minWidth": 320, "max": 2}, "gap": 4},
                [
                    section(
                        "The hole",
                        slider("hole_hold", "Which hold", 1, 6, 1, "Which hold the hole is in, counted from the bow.", whole=True),
                        slider("hole_size", "How big", 5, 100, 40, "How big the hole is, in percent of the biggest a blow makes in this boat.", step=5),
                        slider("hole_low", "How low", 0, 100, 60, "How far under the waterline the hole is: 0 is at the water, 100 at the keel.", step=5),
                        slider("hole_crew", "People bailing", 0, 12, 0, "How many people bail with buckets.", whole=True),
                    ),
                    section(
                        None,
                        part(
                            "Chart",
                            {"kind": "area", "label": "How full she is", "x": "time", "unit": "%", "max": 100, "series": [{"field": "water", "label": "Full", "colour": "#3a86c8"}], "height": 250},
                            bind={"rows": f"{H}.filling", "xLabel": f"{H}.unit"},
                        ),
                    ),
                ],
            ),
            gap=4,
        )
    ]


def weather_page():
    cards = [
        part(
            "ClickableCard",
            {"label": f"Use {one['name'].lower()}", "padding": 3},
            [column(row(part("Icon", {"icon": icon, "color": tone}), heading(one["name"], level=4), wrap=False), words(one["about"], kind="supporting"), gap=1)],
            run="pick_weather",
            args={"ready": one["id"]},
        )
        for one, (icon, tone) in zip(FACTS["ready"], [("sun", "yellow"), ("waves", "teal"), ("umbrella", "blue"), ("rain", "blue"), ("gauge", "orange"), ("cloud", "gray"), ("bolt", "red")], strict=True)
    ]
    step = [
        {"kind": "choice", "key": "weather", "label": "Weather", "options": FACTS["forces"], "default": FACTS["forces"][4]},
        {"kind": "number", "key": "minutes", "label": "Lasts", "min": 0.1, "max": 60, "step": 0.5, "default": 2, "unit": "min"},
        {"kind": "choice", "key": "from", "label": "Wind from", "options": FACTS["ways"], "default": FACTS["ways"][0]},
        {"kind": "choice", "key": "brings", "label": "Brings", "options": FACTS["brings"], "default": FACTS["brings"][0]},
    ]
    CONTROLS["weather_steps"] = {
        "type": "array",
        "maxItems": 24,
        "description": "The plan's weathers in order. `plan` says the same in words.",
        "items": {
            "type": "object",
            "properties": {
                "weather": {"type": "string", "enum": FACTS["forces"], "description": "How hard it blows."},
                "minutes": {"type": "number", "minimum": 0.1, "maximum": 60, "description": "How many minutes it lasts."},
                "from": {"type": "string", "enum": FACTS["ways"], "description": "Where its wind comes from."},
                "brings": {"type": "string", "enum": FACTS["brings"], "description": "The sky it brings."},
            },
        },
    }
    return [
        column(
            row(
                words(bind=f"{W}.game", kind="supporting"),
                row(
                    button("Open the game's weather", "pick_weather", icon="pencil", size="sm", when=on(f"{W}.has")),
                    sure("Take it away", "set_weather", "Take the weather away?", "The wind and waves stay as they are set in the game. One Undo brings the plan back.", "Take it away", args={"take_away": True}, when=on(f"{W}.has")),
                ),
                between=True,
            ),
            dry(W),
            part("Grid", {"columns": {"minWidth": 190, "max": 4}, "gap": 3}, cards),
            {
                "split": "weather",
                "panels": [
                    {
                        "label": "The plan",
                        "min": 320,
                        "start": 420,
                        "ui": [
                            column(
                                section(
                                    "The plan, one weather after another",
                                    {"field": {"kind": "list", "key": "weather_steps", "label": "Weathers", "item": step}},
                                    switch("weather_again", "Goes round again", True, "Whether the plan starts again at its end.", "Off, the last weather stays."),
                                ),
                                folded(
                                    "How it feels",
                                    slider("weather_waves", "Waves", 0, 1.5, 0.5, "How high the waves stand for the wind: 1 is the open ocean, 0.5 a sheltered sea, 0 flat.", step=0.05),
                                    slider("weather_gusty", "Gusts", 0, 1, 0.4, "How much the wind gusts.", step=0.05),
                                    slider("weather_ease", "Seconds from one to the next", 1, 300, 30, "How many seconds one weather takes to turn into the next."),
                                    slider("weather_from", "Wind at the start", 0, 359, 270, "Where the wind comes from until the plan says, in degrees from north."),
                                    slider("weather_lightning_every", "Seconds between lightning", 2, 60, 9, "About how many seconds pass between flashes in a storm."),
                                    switch("weather_sky", "Changes the sky too", True, "Whether the plan sets the clouds, rain and fog as well as the wind and waves.", "Off, it moves only the wind and the waves."),
                                    note="Waves, gusts and lightning",
                                ),
                                padding=3,
                            )
                        ],
                    },
                    {
                        "label": "The forecast",
                        "min": 340,
                        "start": 560,
                        "ui": [
                            column(
                                row(words(bind=f"{W}.says"), button("Put it in the game", "set_weather", variant="primary", icon="check", when=on(f"{W}.any")), between=True),
                                section(
                                    "Forecast",
                                    part(
                                        "Chart",
                                        {"kind": "area", "label": "Wind", "x": "minute", "unit": "kn", "xLabel": "Minutes played", "series": [{"field": "gusts", "label": "Gusts"}, {"field": "knots", "label": "Wind"}], "limit": 34, "limitLabel": "Gale", "height": 210},
                                        bind={"rows": f"{W}.chart"},
                                    ),
                                    part(
                                        "Chart",
                                        {"kind": "area", "label": "Waves", "x": "minute", "unit": "m", "xLabel": "Minutes played", "series": [{"field": "waves", "label": "Height", "colour": "#3a86c8"}], "height": 150},
                                        bind={"rows": f"{W}.chart"},
                                    ),
                                    when=on(f"{W}.any"),
                                ),
                                section(
                                    None,
                                    part(
                                        "Table",
                                        {
                                            "columns": [
                                                {"key": "starts", "header": "At", "width": 72},
                                                {"key": "what", "header": "Weather"},
                                                {"key": "tone", "header": "Sailing", "kind": "badge", "tones": {"Easy": "success", "Lively": "warning", "Rough": "error"}, "width": 80},
                                                {"key": "wind", "header": "Wind", "width": 114},
                                                {"key": "seas", "header": "Waves", "width": 76},
                                            ],
                                            "density": "compact",
                                            "dividers": "rows",
                                        },
                                        bind={"data": f"{W}.steps"},
                                    ),
                                    when=on(f"{W}.any"),
                                ),
                                part("EmptyState", {"title": "No weather on the page yet", "icon": "cloud", "description": "Pick a ready-made weather above, or add one to the plan."}, when=on(f"{W}.empty")),
                                padding=3,
                            )
                        ],
                    },
                ],
            },
            gap=4,
        )
    ]


SKIPPERS = [
    ("round", "Sails round marks", "Round buoys or any objects, tacking where it must."),
    ("follow", "Follows a boat", "Keeps station behind it."),
    ("chase", "Chases a boat", "Runs it down."),
    ("flee", "Runs from a boat", "Keeps away when it comes near."),
    ("hold", "Holds its place", "Stays where it starts."),
    ("none", "Waits for a player", "Gives the helm back."),
]


def fleet_page():
    has = on(f"{F}.any")
    return [
        column(
            dry(F),
            flat(F),
            part(
                "EmptyState",
                {"title": "No boats in the game yet", "icon": "waves", "description": "Pick one on the Boats page, make it yours and put it on the water."},
                slots={"actions": [button("Choose a boat", variant="primary", icon="grid", open=opens("boats"))]},
                when=on(f"{F}.none"),
            ),
            section(
                "Boats in the game",
                part(
                    "Item",
                    {"align": "center"},
                    each=f"{F}.boats",
                    bind={"label": "item.name", "description": "item.about"},
                    slots={
                        "startContent": [part("Avatar", {"shape": "rounded"}, bind={"name": "item.name"})],
                        "endContent": [
                            row(
                                part("Badge", bind={"label": "item.state", "variant": "item.badge"}),
                                button("Refit", "load_design", size="sm", icon="pencil", args={"open": {"bind": "item.id"}}, tooltip="Opens her on the Design page"),
                                gap=3,
                            )
                        ],
                    },
                ),
                when=has,
            ),
            section(
                "A skipper of her own",
                words("The game can sail a boat by itself: a rival, a pirate, a ferry on its rounds.", kind="supporting"),
                part(
                    "Grid",
                    {"columns": {"minWidth": 260, "max": 2}, "gap": 3},
                    [
                        object_field("skipper_boat", "Boat", "The boat, by its id or name."),
                        selector("skipper_mode", "What she does", SKIPPERS, "round", "What the skipper does: round, follow, chase, flee, hold, or none to give the helm back to the players."),
                    ],
                ),
                text("skipper_marks", "Marks to sail round", "The objects she sails round, in order, split by commas.", placeholder="buoy-1, buoy-2, harbour", description="Objects by id, in order. Empty, she takes the race's buoys.", limit=400, when=is_("skipper_mode", "round")),
                column(
                    object_field("skipper_target", "Which boat or object", "The boat or object she follows, chases or runs from. The nearest boat with a player aboard when empty.", "Empty, she picks the nearest boat with a player aboard"),
                    slider("skipper_distance", "How near, in metres", 5, 300, 25, "How many metres she keeps from it, or how near it may come before she runs."),
                    gap=3,
                    when=isnt("skipper_mode", "round"),
                ),
                slider("skipper_throttle", "Throttle", 0.1, 1, 0.8, "How much of her motor she uses, from 0 to 1.", step=0.05),
                row(button("Set her skipper", "set_skipper", variant="primary", icon="check")),
                when=has,
            ),
            gap=4,
        )
    ]


def race_page():
    choices = [
        part(
            "ClickableCard",
            {"label": f"Lay the {one['label'].lower()} course", "padding": 3},
            [column(draw(course(one), 120, f"The {one['label'].lower()} course from above"), heading(one["label"], level=4), words(one["about"], kind="supporting"), gap=1)],
            run="lay_course",
            args={"course": one["name"]},
        )
        for one in FACTS["courses"]
    ]
    takes("course", {"type": "string", "enum": [one["name"] for one in FACTS["courses"]]}, "The course's shape: " + "; ".join(f"`{one['name']}` ({one['about'].rstrip('.').lower()})" for one in FACTS["courses"]) + ".")
    return [
        column(
            banner("success", "A race is laid", bind={"description": f"{F}.race_says"}, actions=[sure("Take it away", "lay_course", "Take the race away?", "Its line, its buoys and its rivals go. Your boats stay. One Undo brings it back.", "Take it away", args={"take_away": True})], when=on(f"{F}.race")),
            part(
                "EmptyState",
                {"title": "Put a boat in the game first", "icon": "flag", "description": "The race is laid on the water in front of her, set to the wind."},
                slots={"actions": [button("Choose a boat", variant="primary", icon="grid", open=opens("boats"))]},
                when=on(f"{F}.none"),
            ),
            section(
                "Set it up",
                part(
                    "Grid",
                    {"columns": {"minWidth": 260, "max": 3}, "gap": 4},
                    [
                        slider("course_laps", "Laps", 1, 20, 2, "How many laps the race has.", whole=True, input_high=100),
                        slider("course_rivals", "Rivals", 0, 7, 2, "How many boats the game sails against the players, up to 7.", whole=True),
                        slider("course_size", "Length, in metres", 40, 1500, 150, "How long the course is, in metres.", step=10, input_low=30, input_high=3000),
                        selector("course_rival", "Rivals sail", [("the same as yours", "The same as yours")] + [(kind["name"], kind["label"]) for kind in FACTS["kinds"] if kind["name"] not in ("raft", "barge")], "the same as yours", "The boats the rivals sail: the same as yours, or a kind."),
                        selector("course_wind", "Laid for a wind from", [("as it blows", "As it blows"), *((way, way.capitalize()) for way in FACTS["ways"][1:])], "as it blows", "Where the wind the course is laid to comes from."),
                        slider("course_countdown", "Count down, in seconds", 0, 30, 5, "How many seconds it counts down once a player takes a helm."),
                    ],
                ),
            ),
            words("Press a course to lay it in front of your boat. It turns to the wind and shrinks to fit the water, and laying another takes its place.", kind="supporting"),
            part("Grid", {"columns": {"minWidth": 165, "max": 5}, "gap": 3}, choices),
            gap=4,
        )
    ]


LOOKS = [
    ("brass", "Brass", "Dark sea-chest panels with brass edges. Old ships and adventures."),
    ("glass", "Glass", "Clear dark glass and a cool blue. Modern boats and simulators."),
    ("chart", "Chart", "Ink on parchment, like a navigator's chart. Pirates and storybooks."),
    ("pixel", "Pixel", "Hard edges and bright blocks. Pixel art and retro games."),
    ("cartoon", "Cartoon", "Thick outlines and sunny colours. Cartoon and family games."),
]


# How each look is drawn on its card, in the page's own colours: the panel,
# its edge and how thick that is, its corners, and its bright parts.
LOOK_DRAWN = {
    "brass": {"fill": "yellow-soft", "edge": "yellow", "line": 2, "corner": 9, "bright": "yellow"},
    "glass": {"fill": "blue-soft", "edge": "border", "line": 1, "corner": 14, "bright": "blue"},
    "chart": {"fill": "surface", "edge": "muted", "line": 2, "corner": 3, "bright": "red"},
    "pixel": {"fill": "purple-soft", "edge": "purple", "line": 4, "corner": 0, "bright": "purple"},
    "cartoon": {"fill": "green-soft", "edge": "text", "line": 4, "corner": 18, "bright": "green"},
}


def gauges_drawn(name):
    look = LOOK_DRAWN[name]
    edge = {"stroke": look["edge"], "width": look["line"]}
    blocky = name == "pixel"
    dial = {"step": "rect", "x": 14, "y": 12, "w": 72, "h": 72, "r": 0} if blocky else {"step": "circle", "x": 50, "y": 48, "r": 37}
    ticks = [{"step": "line", "x1": 50, "y1": 15, "x2": 50, "y2": 21}, {"step": "line", "x1": 50, "y1": 75, "x2": 50, "y2": 81}, {"step": "line", "x1": 17, "y1": 48, "x2": 23, "y2": 48}, {"step": "line", "x1": 77, "y1": 48, "x2": 83, "y2": 48}]
    hull = [[50, 30], [58, 38], [58, 66], [42, 66], [42, 38]] if blocky else [[50, 27], [56, 37], [58, 50], [55, 66], [45, 66], [42, 50], [44, 37]]
    return {
        "w": 240,
        "h": 96,
        "steps": [
            {"step": "rect", "x": 3, "y": 3, "w": 234, "h": 90, "r": look["corner"], "fill": look["fill"], **edge},
            {**dial, "fill": "surface", **edge},
            *[{**tick, "stroke": "muted", "width": 2} for tick in ticks],
            {"step": "polyline", "points": hull, "closed": True, "stroke": "text", "width": 2},
            {"step": "line", "x1": 50, "y1": 42, "x2": 60, "y2": 64, "stroke": look["bright"], "width": 4},
            {"step": "polyline", "points": [[66, 30], [81, 21], [73, 37]], "closed": True, "fill": look["bright"]},
            {"step": "text", "x": 104, "y": 40, "text": "6.4 knots", "size": "heading"},
            {"step": "text", "x": 104, "y": 59, "text": "Wind 14 kn", "size": "label", "fill": "muted"},
            {"step": "rect", "x": 104, "y": 69, "w": 116, "h": 8, "r": 0 if blocky else 4, "fill": "surface", "stroke": "border", "width": 1},
            {"step": "rect", "x": 104, "y": 69, "w": 74, "h": 8, "r": 0 if blocky else 4, "fill": look["bright"]},
        ],
    }


def gauges_page():
    takes("gauges_look", {"type": "string", "enum": [name for name, _, _ in LOOKS]}, "The look to start from. The variables at the top of its block restyle it after.")
    cards = [
        part(
            "ClickableCard",
            {"label": f"Add the {label.lower()} gauges", "padding": 3},
            [
                column(
                    draw(gauges_drawn(name), 96, f"The {label.lower()} gauges: a dial with the wind, and the speed beside it"),
                    heading(label, level=4),
                    words(about, kind="supporting"),
                    gap=1,
                )
            ],
            run="add_gauges",
            args={"gauges_look": name},
        )
        for name, label, about in LOOKS
    ]
    return [
        column(
            words("Gauges for whoever is at the helm: speed, heading, wind, lean, sail trim and water aboard, with a warning when she is holed. They show only aboard a boat, on the game's own screen."),
            section(
                "What to show",
                switch("gauges_helm", "The helm's gauges", True, "Adds the helm's dial, readings and warnings.", "A dial with the wind, the no-go zone and the boom, and her readings beside it."),
                switch("gauges_race", "The race board", True, "Adds the race's place, lap, clock and an arrow to the next mark.", "Your place, the lap, the clock and an arrow to the next buoy."),
                row(
                    words("Side of the screen", kind="label"),
                    segments("gauges_side", "Side of the screen", [("left", "Left"), ("right", "Right")], "right", "Which corner the helm's gauges sit in.", layout="hug"),
                    between=True,
                ),
            ),
            words("Press a look to add it. Press another to change it.", kind="supporting"),
            part("Grid", {"columns": {"minWidth": 220, "max": 3}, "gap": 3}, cards),
            row(sure("Take the gauges away", "add_gauges", "Take the gauges away?", "They come off the game's screen and the rest of it stays. One Undo brings them back.", "Take them away", args={"take_away": True})),
            gap=4,
        )
    ]


def checks_page():
    tones = {"Fix this": "error", "Worth a look": "warning", "Idea": "info"}
    return [
        column(
            *[
                banner(status, bind={"title": f"{F}.summary"}, actions=[button("Fix all", "fix_boats", variant="primary", icon="check", size="sm")] if status != "success" else None, when=is_(f"{F}.tone", status))
                for status in ("error", "warning", "success")
            ],
            part(
                "Card",
                {"padding": 3},
                [
                    part(
                        "Item",
                        {"align": "start"},
                        each=f"{F}.problems",
                        bind={"label": "item.words", "description": "item.why"},
                        slots={
                            "startContent": [part("Badge", {"label": tone, "variant": variant}, when=is_("item.tone", tone)) for tone, variant in tones.items()],
                            "endContent": [button("Fix it", "fix_boats", size="sm", icon="check", args={"fix": {"bind": "item.fix"}, "object": {"bind": "item.object"}}, when=on("item.fixable"))],
                        },
                    )
                ],
                when=on(f"{F}.trouble"),
            ),
            row(button("Check again", icon="restart", size="sm", refresh=True)),
            gap=4,
        )
    ]


PAGES = [
    ("boats", "Boats", "grid", "Boat", boats_page),
    ("design", "Design", "pencil", "Boat", design_page),
    ("sailing", "Sailing", "compass", "Boat", sailing_page),
    ("stability", "Stability", "gauge", "Boat", stability_page),
    ("holes", "Holes", "layers", "Boat", holes_page),
    ("weather", "Weather", "cloud", "Sea", weather_page),
    ("fleet", "Fleet", "waves", "Game", fleet_page),
    ("race", "Race", "flag", "Game", race_page),
    ("gauges", "Gauges", "screens", "Game", gauges_page),
    ("checks", "Checks", "shieldCheck", "Game", checks_page),
]

POPUP = {
    "theme": "studio",
    "mode": "studio",
    "nav": "sidebar",
    "reads": READS,
    "pages": [{"id": name, "title": title, "icon": icon, "group": where, "ui": page()} for name, title, icon, where, page in PAGES],
}

STAGE = {
    "viewer": "scene",
    "trial": {"tool": "build_boat", "values_of": "dockyard", "args": {"trial": True}},
    "frame": "changed",
    "pointer": [
        {"pick": "ground", "label": "Place her", "about": "Click the water to put her there."},
        {"handles": "move", "label": "Move her", "about": "Drag her along the water."},
        {"handles": "turn", "label": "Turn her", "about": "Turn her bow."},
    ],
    "about": "Your design afloat in the game, on a copy of it. Nothing changes until you press Make it.",
}


# Inputs --------------------------------------------------------------------------

SLIDERS = ["size", *(f"{key}_share" for key in ("beam", "depth", "weight", "keel", "sail", "mast", "power", "rudder", "pump", "planing"))]
DESIGN = ["shape", "top", "rig", "motor", "masts", "holds", *SLIDERS, "ballast", "crew", "walls", "cabin_at", "paint", "stripe", "deck", "cloth"]
WEATHER = [f"weather_{key}" for key in ("steps", "again", "from", "gusty", "ease", "waves", "sky", "lightning_every")]

takes("kind", {"type": "string", "enum": KINDS}, "The kind of boat it starts from.")
takes(
    "design",
    {"type": "string", "maxLength": 400},
    "The boat in words, in place of the sliders: a kind, then what to change, split by commas, such as `sloop`, `cutter, length 16, sail 180, paint #1f5a3c` or `trawler, power 400, holds 5`. "
    f"Kinds: {', '.join(KINDS)}. Sizes are in metres, kilograms, square metres and kilowatts: length, beam, depth, weight, keel, ballast, sail, mast, masts, power, rudder, holds, walls, pump, crew. Also shape, top, rig, motor, paint, stripe, deck, cloth.",
)
takes("plan", {"type": "string", "maxLength": 384}, "The weather in words: each one's force or name, its seconds and, if it matters, where from and what it brings, split by commas, ending in `repeat` to go round again. Such as `breeze 120 from west, strong 60 with rain, storm 180 from north-west with lightning, repeat`.")
takes("row", {"type": "object", "properties": {key: {"type": "string"} for key in ("id", "name", "words", "fix", "object")}}, "A row of the page's table, given by its buttons.")

AT = {"type": "object", "properties": {"x": {"type": "number"}, "z": {"type": "number"}}, "required": ["x", "z"], "description": "Where on the water to put it, in metres in the world. The nearest open water to the player when left out."}
POINTER = {
    "type": "object",
    "description": "What the person's pointer did on the stage. Leave it out.",
    "properties": {
        "strokes": {"type": "array", "items": {"type": "object"}},
        "picked": {"type": "array", "items": {"type": "object"}},
        "moved": {"type": "array", "items": {"type": "object"}},
    },
}


def flag(about):
    return {"type": "boolean", "description": about}


def input_of(*keys, **more):
    return {"type": "object", "properties": {**{key: CONTROLS[key] for key in keys}, **more}}


INPUTS = {
    "build_boat": input_of(
        "design",
        "name",
        "sailing",
        "moors",
        "kind",
        *DESIGN,
        "boat",
        at=AT,
        facing={"type": "number", "minimum": 0, "maximum": 360, "description": "Which way her bow points, in degrees from north."},
        another=flag("Adds another boat even if one has this name."),
        trial=flag("Tries it on the stage's copy of the game."),
        pointer=POINTER,
    ),
    "read_design": input_of("design", "boat", "kind", *DESIGN),
    "read_sailing": input_of("design", "wind_force", "kind", *DESIGN),
    "read_stability": input_of("design", "heel", "gust_force", "kind", *DESIGN),
    "read_holes": input_of("design", "hole_hold", "hole_size", "hole_low", "hole_crew", "hole_at", "kind", *DESIGN),
    "load_design": input_of(
        "design",
        "name",
        "row",
        start={"type": "string", "enum": KINDS, "description": "A kind of boat to start from."},
        saved={"type": "string", "description": "A saved design, by its name."},
        open={"type": "string", "description": "A boat in the game, by its id or name."},
        object={"type": "string", "description": "The object chosen in the Objects tab."},
    ),
    "save_design": input_of("design", "name", "row", "kind", *DESIGN, forget={"type": "string", "description": "The saved design to forget, by its name."}),
    "read_saved": input_of(),
    "read_weather": input_of("plan", *WEATHER),
    "pick_weather": input_of("plan", ready={"type": "string", "enum": [one["id"] for one in FACTS["ready"]], "description": "A ready-made weather: " + "; ".join(f"`{one['id']}` ({one['about'].rstrip('.').lower()})" for one in FACTS["ready"]) + "."}),
    "set_weather": input_of("plan", *WEATHER, take_away=flag("Takes the weather plan out of the game instead.")),
    "read_fleet": input_of(),
    "set_skipper": input_of(
        "skipper_boat",
        "skipper_mode",
        "skipper_marks",
        "skipper_target",
        "skipper_distance",
        "skipper_throttle",
        "row",
        laps={"type": "integer", "minimum": 0, "maximum": 1000, "description": "How many times round before she stops; 0 for ever."},
        power={"type": "number", "minimum": 0.2, "maximum": 3, "description": "How strong her motor is against her design's: 1 is the same. For an easier or harder rival."},
    ),
    "lay_course": input_of(
        "course",
        "course_size",
        "course_laps",
        "course_rivals",
        "course_rival",
        "course_wind",
        "course_countdown",
        "boat",
        course_boat={"type": "string", "description": "The boat it is laid in front of, by its id or name. The one on the page, else the first a player can sail."},
        take_away=flag("Takes the race out of the game instead."),
    ),
    "add_gauges": input_of("gauges_look", "gauges_helm", "gauges_race", "gauges_side", take_away=flag("Takes the gauges off the screen instead.")),
    "fix_boats": input_of(
        "row",
        fix={"type": "string", "enum": ["sea", "parts", "refit", "berth", "to_come", "hull", "crew", "controls", "sailor"], "description": "Only this fix, as a finding of read_fleet names it. Everything that can be fixed when left out."},
        object={"type": "string", "description": "Only this object, by its id."},
        level={"type": "number", "description": "The height of a sea it adds, in metres."},
    ),
    "add_sea": input_of(level={"type": "number", "description": "The height of the water, in metres. Just under where the player stands when left out."}),
}


# The manifest -------------------------------------------------------------------


def tool(name, description, *faces):
    return {
        "kind": "tool",
        "id": name,
        "code": f"studio/{name}.luau",
        "input": f"studio/{name}.schema.json",
        "description": description,
        "faces": [{"socket": socket, "label": label} for socket, label in faces],
    }


KINDS_SAID = ", ".join(kind["name"] for kind in FACTS["kinds"])

STUDIO_PARTS = [
    tool(
        "build_boat",
        "Launches a boat in a 3D game, or refits the one of the same `name` where she lies, keeping what you leave out as she has it. Give `design` in words: a kind, then changes, such as `sloop, length 12, sail 60, paint #1f5a3c`. "
        f"Kinds: {KINDS_SAID}. She gets a hull, cabin, masts and sails drawn from the design, floats, heels and sails by its real sizes and weights, and holes flood her holds. "
        "The players get a Crew and the controls to board and steer her; `sailing: hands` has them trim the sails too. Leave out `at` for the nearest open water to the player. Read a design first with read_design. One change, one Undo.",
        ("popup", "Put the boat in the game"),
        ("palette", "Put a boat in the game"),
        ("assistant.commands", "boat"),
    ),
    tool(
        "load_design",
        "Opens a design on the Dockyard's Design page for the person to work on: `start` from a kind, `saved` by name, `open` a boat in the game, or `design` in words. Changes nothing in the game.",
        ("popup", "Open a design"),
    ),
    tool(
        "save_design",
        "Keeps a design under a `name` for this game's Dockyard, or drops one with `forget`. The game itself doesn't change.",
        ("popup", "Save the design"),
    ),
    tool(
        "read_design",
        "Works out a boat from its `design` in words before it is built: its sizes, how deep it sits, its hull speed and top speed, whether it floats, how stiff it is, and what would be wrong with it at sea. Changes nothing.",
        ("popup", "Read the design"),
        ("palette", "Read a boat's design"),
    ),
    tool(
        "read_sailing",
        "Works out how fast a design goes: at every angle to a wind of `wind_force` (Beaufort), how far she leans, the best ways upwind and downwind, and her speed under power. Changes nothing.",
        ("popup", "Read how she sails"),
    ),
    tool(
        "read_stability",
        "Works out how hard a design comes back upright at every lean, the lean past which she goes over, and the wind that would do it. Changes nothing.",
        ("popup", "Read how steady she is"),
    ),
    tool(
        "read_holes",
        "Works out what a hole does to a design: how fast each hold fills, whether her pump keeps up, how she settles, and when she goes under. Changes nothing.",
        ("popup", "Try a hole in her"),
    ),
    tool("read_saved", "Lists the designs saved in this game's Dockyard, in words. Changes nothing.", ("popup", "List saved designs")),
    tool(
        "pick_weather",
        "Puts a weather plan on the Dockyard's Weather page to change: a `ready` one, a `plan` in words, or the game's own when neither is given. Changes nothing in the game.",
        ("popup", "Open a weather"),
    ),
    tool(
        "read_weather",
        "Reads a weather `plan` in words as a forecast: the wind in knots, the waves and the sky of each weather and when it comes, and what the game plays now. Changes nothing.",
        ("popup", "Read the forecast"),
    ),
    tool(
        "set_weather",
        "Gives a 3D game with water a weather `plan`, such as `breeze 120 from west, storm 180 from north-west with lightning, repeat`: its wind, waves, clouds, rain and fog change with it as the game plays, and boats and sails feel it. `take_away` removes it. One change, one Undo.",
        ("popup", "Put the weather in the game"),
        ("palette", "Give the sea weather"),
    ),
    tool(
        "read_fleet",
        "Lists the game's boats with who sails each and how she lies, the race if there is one, and what would stop them being sailed, each with the `fix` that mends it. Run it after building boats. Changes nothing.",
        ("popup", "Look over the fleet"),
        ("palette", "Look over the boats"),
    ),
    tool(
        "set_skipper",
        "Has the game sail a boat by itself, tacking and keeping clear of the rest: `skipper_mode` round (through `skipper_marks`), follow, chase, flee or hold, and none gives her helm back to the players. One change, one Undo.",
        ("popup", "Set her skipper"),
        ("palette", "Give a boat a skipper"),
    ),
    tool(
        "lay_course",
        "Lays a race on the water in front of a boat, turned to the wind: a start line, numbered buoys, laps, a countdown that waits for a player at a helm, and up to 7 rivals the game sails. Laying another replaces it; `take_away` removes it. One change, one Undo.",
        ("popup", "Lay a race"),
        ("palette", "Lay a boat race"),
    ),
    tool(
        "add_gauges",
        "Adds the helm's gauges and the race board to the game's own screen, in a `gauges_look`: brass, glass, chart, pixel or cartoon. They show only to a player at a helm or in a race. Their colours are variables at the top of the block they add, for you to restyle to the game. Another look replaces them; `take_away` removes them. One change, one Undo.",
        ("popup", "Add the gauges"),
        ("palette", "Add a boat's gauges"),
    ),
    tool(
        "fix_boats",
        "Mends what read_fleet found: adds a missing sea, controls, crew or sailor, refits a boat built before a change, moves one lying ashore to open water, names a template boat's design in Boats to come and readies a boat of the game's own to take on water. Everything it can, or one `fix` on one `object`. One change, one Undo.",
        ("popup", "Fix the boats"),
        ("palette", "Fix the boats"),
    ),
    tool(
        "add_sea",
        "Adds a wide sea to a 3D game that has no water, just under where the player stands, or at a `level` in metres. One change, one Undo.",
        ("popup", "Add a sea"),
        ("palette", "Add a sea"),
    ),
    {"kind": "panel", "id": "dockyard", "socket": "popup", "label": "Dockyard", "ui": "studio/dockyard.json"},
    {"kind": "panel", "id": "preview", "socket": "popup", "label": "On the water", "stage": "studio/preview.json"},
]


# Writing them ---------------------------------------------------------------------


def pages(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")) + "\n"


def pretty(value):
    return json.dumps(value, ensure_ascii=False, indent=2) + "\n"


def written():
    manifest = json.loads((PLUGIN / "cashel-plugin.json").read_text())
    manifest["studio_parts"] = STUDIO_PARTS
    out = {"cashel-plugin.json": pretty(manifest), "studio/dockyard.json": pages(POPUP), "studio/preview.json": pretty(STAGE)}
    for part_ in STUDIO_PARTS:
        if part_["kind"] == "tool":
            out[part_["input"]] = pretty(INPUTS[part_["id"]])
    return out


def main() -> int:
    stale = []
    for name, words_ in written().items():
        file = PLUGIN / name
        if not file.exists() or file.read_text() != words_:
            stale.append(name)
            if "--check" not in sys.argv:
                file.write_text(words_)
    if "--check" in sys.argv:
        for name in stale:
            print(f"{name} is not what make.py writes: run python scripts/boats_dockyard/make.py")
        return 1 if stale else 0
    print(f"Wrote {len(stale)} files." if stale else "Everything was up to date.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
