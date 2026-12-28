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


# Pictures and stages ---------------------------------------------------------------


def picture(where, name, alt):
    """A picture of the real thing, shipped with the plugin. All are one shape, so each shows whole at any width."""
    return part("Picture", {"picture": f"pictures/{where}-{name}.webp", "alt": alt})


# What stands in a stage's place until the game can show one.
WANTING = {
    "dry": ("Add a sea to see her on it", "Boats float on any sea, lake or pool. A new sea lies just under the land.", ("Add a sea", "add_sea", "waves", None)),
    "waits": (
        "See it in your game",
        "This game hasn't taken the boats' rules yet. Take them and it shows here, live, with every change you make.",
        ("Take the boats' rules", "fix_boats", "download", {"fix": "parts"}),
    ),
    "flat": ("This is a 2D game", "Boats float in 3D games, so there is no sea here to show her on.", None),
}


def stage(name, height, *above, below=(), wanting=("dry", "waits", "flat")):
    """A live view of the game with `above` over it, or what is missing for one."""
    out = [part("Card", {"padding": 4}, [column(*above, {"stage": name, "height": height}, *below, gap=3)], when=on(f"{D}.ready"))]
    for key in wanting:
        title, about, do = WANTING[key]
        slots = None
        if do:
            label, run, icon, args = do
            slots = {"actions": [button(label, run, variant="primary", icon=icon, args=args)]}
        out.append(part("Card", {"padding": 4}, [part("EmptyState", {"title": title, "icon": "waves", "description": about, "isCompact": True}, slots=slots)], when=on(f"{D}.{key}")))
    return out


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


# What each kind's picture shows, for a person who can't see it.
BOATS_SHOWN = {
    "raft": "A log raft under a tan square sail, on an open sea",
    "rowboat": "A teal rowing boat with two benches, on an open sea",
    "dinghy": "A small white sailing dinghy under one sail",
    "skiff": "A green open skiff with an outboard motor",
    "speedboat": "A white and blue speedboat with a wheel and a seat",
    "sloop": "A navy sloop under a white mainsail and jib",
    "cutter": "A black gaff cutter under red sails",
    "catamaran": "A white and teal catamaran under sail",
    "outrigger": "A red outrigger canoe under a slanting cream sail",
    "longship": "A longship with a row of shields and a square sail",
    "brig": "A black two-masted brig under square sails",
    "trawler": "A red trawler with a white wheelhouse and tyres along its side",
    "tug": "A black and orange tug with a tall funnel",
    "lifeboat": "An orange lifeboat with a closed cabin",
    "patrol": "A grey patrol boat with a bridge and a mast",
    "barge": "A long red barge with covered holds and a cabin aft",
}


def boats_page():
    cards = []
    for kind in FACTS["kinds"]:
        cards.append(
            part(
                "ClickableCard",
                {"label": f"Start from {an(kind['label'].lower())}", "padding": 3},
                [
                    column(
                        picture("boat", kind["name"], BOATS_SHOWN[kind["name"]]),
                        row(heading(kind["label"], level=4), words(kind["title"].split(", ")[1], kind="supporting"), between=True, wrap=False),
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
            selector(
                "kind",
                "Compared with a usual",
                [(kind["name"], kind["label"]) for kind in FACTS["kinds"]],
                "sloop",
                "The kind of boat it is built from: what 100 on the sliders in percent means.",
                "What 100% on these sliders means. Change kind starts over from a whole boat.",
            ),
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
            *stage(
                "preview",
                470,
                words("Click the water to place her, or drag her handles. Make it puts her there.", kind="supporting"),
                wanting=("waits",),
            ),
            figures,
            section("What she is like", verdicts, gap=1),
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


def best(label, tone, says):
    return row(part("Badge", {"label": label, "variant": tone}), words(bind=f"{S}.{says}", kind="supporting"))


def sailing_page():
    under_sail, power = on(f"{S}.sails"), on(f"{S}.engine")
    ways = segments("sail_way", "Which way she sails", [("upwind", "Upwind"), ("across", "Across it"), ("downwind", "Downwind")], "across", "Which way she sails: up the wind, her fastest way across it, or down it.", layout="hug")
    return [
        column(
            heading(bind=f"{D}.title", level=2),
            part("Card", {"padding": 4}, [slider("wind_force", "Wind", 0, 12, 5, "How hard the wind blows, in the Beaufort scale from 0 to 12.", says=f"{S}.wind")]),
            part("EmptyState", {"title": "Nothing drives this boat", "icon": "waves", "description": "Give it sails, oars or a motor on the Design page and its speed shows here."}, when=on(f"{S}.still")),
            column(
                *stage(
                    "sailing",
                    470,
                    row(heading("How far she gets on every heading"), ways, between=True),
                    below=[part("Grid", {"columns": {"minWidth": 230, "max": 3}, "gap": 2}, [best("Best way upwind", "yellow", "upwind"), best("Fastest", "blue", "fastest"), best("Best way downwind", "green", "downwind")])],
                ),
                when=under_sail,
            ),
            part(
                "Grid",
                {"columns": {"minWidth": 340, "max": 2}, "gap": 4},
                [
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
            section(None, slider("heel", "Lean", 0, 180, 25, "How far the boat is leaned over, in degrees."), words(bind=f"{T}.now")),
            *stage(
                "leaning",
                470,
                row(heading("Leaned over"), words("Her weight pulls down, the water lifts. The gap between them turns her back, or over.", kind="supporting"), between=True),
            ),
            part(
                "Grid",
                {"columns": {"minWidth": 340, "max": 2}, "gap": 4},
                [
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
            *stage("holed", 440, row(heading("Her holds"), words("Her side seen through, the water in each hold", kind="supporting"), between=True)),
            section(
                None,
                slider("hole_at", "Moment", 0, 100, 40, "How far through the flooding the stage shows, from 0 as it is holed to 100 at the end.", says=f"{H}.now"),
                part(
                    "Grid",
                    {"columns": {"minWidth": 150, "max": 6}, "gap": 3},
                    [part("ProgressBar", {"max": 100, "hasValueLabel": True}, each=f"{H}.holds", bind={"label": "item.label", "value": "item.full", "variant": "item.tone"})],
                ),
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


# What each ready-made weather's picture shows.
WEATHER_SHOWN = {
    "calm": "A sloop on glassy water under a clear sky",
    "trade": "A sloop leaning on small bright waves under scattered cloud",
    "changeable": "A sloop in a chop under broken cloud and a shower",
    "squall": "A sloop laid well over in steep waves and rain under a grey sky",
    "building": "A sloop digging into a rising grey sea under heavy cloud",
    "fog": "A sloop on flat water, half lost in fog",
    "hurricane": "A sloop laid over among great waves, in rain and spray",
}


def weather_page():
    cards = [
        part(
            "ClickableCard",
            {"label": f"Use {one['name'].lower()}", "padding": 3},
            [
                column(
                    picture("weather", one["id"], WEATHER_SHOWN[one["id"]]),
                    row(part("Icon", {"icon": icon, "color": tone}), heading(one["name"], level=4), wrap=False),
                    words(one["about"], kind="supporting"),
                    gap=1.5,
                )
            ],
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
                                column(
                                    *stage(
                                        "weather",
                                        380,
                                        row(heading("On your sea"), words("Drag the moment along, or press Play", kind="supporting"), between=True),
                                        below=[slider("weather_at", "Moment", 0, 100, 0, "The moment of the plan the stage starts at, from 0 to 100 at its end. The game always plays the whole plan.", says=f"{W}.now")],
                                        wanting=("waits",),
                                    ),
                                    when=on(f"{W}.any"),
                                ),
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
    pick = segments("course", "The course", [(one["name"], one["label"]) for one in FACTS["courses"]], "triangle", "The course's shape: " + "; ".join(f"`{one['name']}` ({one['about'].rstrip('.').lower()})" for one in FACTS["courses"]) + ".")
    abouts = [words(one["about"], kind="supporting", when=is_("course", one["name"])) for one in FACTS["courses"]]
    laid = words("It is laid in front of your boat, turned to the wind and shrunk to fit the water. Laying another takes its place.", kind="supporting")
    return [
        column(
            banner("success", "A race is laid", bind={"description": f"{F}.race_says"}, actions=[sure("Take it away", "lay_course", "Take the race away?", "Its line, its buoys and its rivals go. Your boats stay. One Undo brings it back.", "Take it away", args={"take_away": True})], when=on(f"{F}.race")),
            part(
                "EmptyState",
                {"title": "Put a boat in the game first", "icon": "flag", "description": "The race is laid on the water in front of her, set to the wind."},
                slots={"actions": [button("Choose a boat", variant="primary", icon="grid", open=opens("boats"))]},
                when=on(f"{F}.none"),
            ),
            column(*stage("course", 500, pick, *abouts, below=[laid]), when=on(f"{F}.any")),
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


# What each look's picture shows.
GAUGES_SHOWN = {
    "brass": "Dark panels edged in brass: speed, heading, wind, lean and sail beside a dial",
    "glass": "Dark glass panels in cool blue: the readings beside a dial",
    "chart": "Parchment panels in ink and red: the readings beside a compass dial",
    "pixel": "Hard-edged dark blue panels in pixel lettering: the readings beside a dial",
    "cartoon": "White panels with thick outlines and orange bars: the readings beside a sky blue dial",
}


def gauges_page():
    takes("gauges_look", {"type": "string", "enum": [name for name, _, _ in LOOKS]}, "The look to start from. The variables at the top of its block restyle it after.")
    cards = [
        part(
            "ClickableCard",
            {"label": f"Add the {label.lower()} gauges", "padding": 3},
            [
                column(
                    picture("gauges", name, GAUGES_SHOWN[name]),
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



def tried(tool_, about, args=None, **rest):
    """A stage's file: `tool_` tried with the page's values on a copy of the game."""
    return {"viewer": "scene", "trial": {"tool": tool_, "values_of": "dockyard", "args": {**(args or {}), "trial": True}}, "frame": "changed", **rest, "about": about}


def view(name, yaw, pitch, key=None):
    """A named way to look at the boat. `yaw` is round her: 0 her stern, 90 her starboard side, 180 her bow."""
    return {"name": name, **({"shortcut": key} if key else {}), "yaw": yaw, "pitch": pitch}


def looks(*views):
    """A stage's views, each with a button at its top."""
    return {"views": list(views), "tools": [{"kind": "button", "label": one["name"], "place": "top", "does": f"view:{one['name']}"} for one in views]}


ROUND_HER = looks(view("Her side", -90, 6, "1"), view("Her bow", 180, 8, "2"), view("Off her bow", -118, 9, "3"), view("From above", -90, 80, "4"))
# What changes on the boat without leaving the picture of her.
ROUND_HER["tools"] += [
    {"kind": "switch", "key": "marks", "label": "Her sizes", "icon": "axes", "shortcut": "s", "default": True, "about": "Marks her length, beam, height and how much water she needs."},
    {"kind": "colour", "key": "paint", "label": "Hull", "in": "dockyard", "group": "paint"},
    {"kind": "colour", "key": "cloth", "label": "Sails", "in": "dockyard", "group": "paint"},
]


# The pages' live views, by their names in the manifest. `make: False` is for
# one that only shows something and `play` for one that moves as it opens.
STAGES = {
    "preview": (
        "On the water",
        tried(
            "build_boat",
            "Your design afloat in the game, on a copy of it. Nothing changes until you press Make it.",
            pointer=[
                {"pick": "ground", "label": "Place her", "about": "Click the water to put her there."},
                {"handles": "move", "label": "Move her", "about": "Drag her along the water."},
                {"handles": "turn", "label": "Turn her", "about": "Turn her bow."},
            ],
            **ROUND_HER,
        ),
    ),
    "sailing": ("Under sail", tried("show_boat", "Your design under sail on a copy of the game's own sea. Each arrow is how far she gets in the same time. Play sails her.", {"show": "sailing"}, make=False)),
    "leaning": ("Leaned over", tried("show_boat", "Your design leaned over on a copy of the game, with her weight and the water's lift marked. Play lets her go.", {"show": "leaning"}, make=False, **looks(view("From astern", 0, 6, "1"), view("Her side", -90, 6, "2"), view("From above", 0, 80, "3")))),
    "holed": ("Taking on water", tried("show_boat", "Your design holed on a copy of the game, her side seen through. Play carries on from the moment you chose.", {"show": "holed"}, make=False, **looks(view("Her side", -90, 4, "1"), view("Off her bow", -118, 14, "2"), view("From above", -90, 80, "3")))),
    "weather": ("Out in it", tried("set_weather", "The plan's weather on a copy of the game, at the moment you chose. Play goes on from there.", make=False, play=True)),
    "course": ("The course", tried("lay_course", "The course laid from your boat's bow on a copy of the game. Play watches the rivals sail it. Nothing changes until you press Make it.")),
}


# Inputs --------------------------------------------------------------------------

SLIDERS = ["size", *(f"{key}_share" for key in ("beam", "depth", "weight", "keel", "sail", "mast", "power", "rudder", "pump", "planing"))]
DESIGN = ["shape", "top", "rig", "motor", "masts", "holds", *SLIDERS, "ballast", "crew", "walls", "cabin_at", "paint", "stripe", "deck", "cloth"]
WEATHER = [f"weather_{key}" for key in ("steps", "again", "from", "gusty", "ease", "waves", "sky", "lightning_every")]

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
        marks=flag("Marks her sizes on her on the stage. On unless this is false."),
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
    "show_boat": input_of(
        "design",
        "kind",
        *DESIGN,
        "wind_force",
        "sail_way",
        "heel",
        "hole_hold",
        "hole_size",
        "hole_low",
        "hole_crew",
        "hole_at",
        show={
            "type": "string",
            "enum": ["sailing", "leaning", "holed"],
            "description": "What the stage shows: `sailing` (under sail, with how far she gets on every heading), `leaning` (leaned over by `heel`, with her weight and the water's lift) or `holed` (her holds filling).",
        },
        trial=flag("Tries it on the stage's copy of the game."),
    ),
    "read_weather": input_of("plan", *WEATHER, "weather_at"),
    "pick_weather": input_of("plan", ready={"type": "string", "enum": [one["id"] for one in FACTS["ready"]], "description": "A ready-made weather: " + "; ".join(f"`{one['id']}` ({one['about'].rstrip('.').lower()})" for one in FACTS["ready"]) + "."}),
    "set_weather": input_of("plan", *WEATHER, "weather_at", take_away=flag("Takes the weather plan out of the game instead."), trial=flag("Tries it on the stage's copy of the game.")),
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
        trial=flag("Tries it on the stage's copy of the game."),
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


def tool(name, label, description, *faces):
    """A tool under its `label`. The pages have every tool's button where it belongs, so none has one in the popup's own row."""
    return {
        "kind": "tool",
        "id": name,
        "label": label,
        "code": f"studio/{name}.luau",
        "input": f"studio/{name}.schema.json",
        "description": description,
        "faces": [{"socket": socket, "label": label} for socket, label in faces],
    }


KINDS_SAID = ", ".join(kind["name"] for kind in FACTS["kinds"])

STUDIO_PARTS = [
    tool(
        "build_boat",
        "Put the boat in the game",
        "Launches a boat in a 3D game, or refits the one of the same `name` where she lies, keeping what you leave out as she has it. Give `design` in words: a kind, then changes, such as `sloop, length 12, sail 60, paint #1f5a3c`. "
        f"Kinds: {KINDS_SAID}. She gets a hull, cabin, masts and sails drawn from the design, floats, heels and sails by its real sizes and weights, and holes flood her holds. "
        "The players get a Crew and the controls to board and steer her; `sailing: hands` has them trim the sails too. Leave out `at` for the nearest open water to the player. Read a design first with read_design. One change, one Undo.",
        ("palette", "Put a boat in the game"),
        ("assistant.commands", "boat"),
    ),
    tool(
        "load_design",
        "Open a design",
        "Opens a design on the Dockyard's Design page for the person to work on: `start` from a kind, `saved` by name, `open` a boat in the game, or `design` in words. Changes nothing in the game.",
    ),
    tool(
        "save_design",
        "Save the design",
        "Keeps a design under a `name` for this game's Dockyard, or drops one with `forget`. The game itself doesn't change.",
    ),
    tool(
        "read_design",
        "Read the design",
        "Works out a boat from its `design` in words before it is built: its sizes, how deep it sits, its hull speed and top speed, whether it floats, how stiff it is, and what would be wrong with it at sea. Changes nothing.",
        ("palette", "Read a boat's design"),
    ),
    tool(
        "read_sailing",
        "Read how she sails",
        "Works out how fast a design goes: at every angle to a wind of `wind_force` (Beaufort), how far she leans, the best ways upwind and downwind, and her speed under power. Changes nothing.",
    ),
    tool(
        "read_stability",
        "Read how steady she is",
        "Works out how hard a design comes back upright at every lean, the lean past which she goes over, and the wind that would do it. Changes nothing.",
    ),
    tool(
        "read_holes",
        "Try a hole in her",
        "Works out what a hole does to a design: how fast each hold fills, whether her pump keeps up, how she settles, and when she goes under. Changes nothing.",
    ),
    tool(
        "show_boat",
        "Show the boat",
        "Draws the Dockyard's live stages of the page's boat: sailing, leaning or holed. It works only on a stage's copy of the game and refuses anywhere else; build_boat puts a boat in the game.",
    ),
    tool("read_saved", "List saved designs", "Lists the designs saved in this game's Dockyard, in words. Changes nothing."),
    tool(
        "pick_weather",
        "Open a weather",
        "Puts a weather plan on the Dockyard's Weather page to change: a `ready` one, a `plan` in words, or the game's own when neither is given. Changes nothing in the game.",
    ),
    tool(
        "read_weather",
        "Read the forecast",
        "Reads a weather `plan` in words as a forecast: the wind in knots, the waves and the sky of each weather and when it comes, and what the game plays now. Changes nothing.",
    ),
    tool(
        "set_weather",
        "Put the weather in the game",
        "Gives a 3D game with water a weather `plan`, such as `breeze 120 from west, storm 180 from north-west with lightning, repeat`: its wind, waves, clouds, rain and fog change with it as the game plays, and boats and sails feel it. `take_away` removes it. One change, one Undo.",
        ("palette", "Give the sea weather"),
    ),
    tool(
        "read_fleet",
        "Look over the fleet",
        "Lists the game's boats with who sails each and how she lies, the race if there is one, and what would stop them being sailed, each with the `fix` that mends it. Run it after building boats. Changes nothing.",
        ("palette", "Look over the boats"),
    ),
    tool(
        "set_skipper",
        "Set her skipper",
        "Has the game sail a boat by itself, tacking and keeping clear of the rest: `skipper_mode` round (through `skipper_marks`), follow, chase, flee or hold, and none gives her helm back to the players. One change, one Undo.",
        ("palette", "Give a boat a skipper"),
    ),
    tool(
        "lay_course",
        "Lay a race",
        "Lays a race on the water in front of a boat, turned to the wind: a start line, numbered buoys, laps, a countdown that waits for a player at a helm, and up to 7 rivals the game sails. Laying another replaces it; `take_away` removes it. One change, one Undo.",
        ("palette", "Lay a boat race"),
    ),
    tool(
        "add_gauges",
        "Add the gauges",
        "Adds the helm's gauges and the race board to the game's own screen, in a `gauges_look`: brass, glass, chart, pixel or cartoon. They show only to a player at a helm or in a race. Their colours are variables at the top of the block they add, for you to restyle to the game. Another look replaces them; `take_away` removes them. One change, one Undo.",
        ("palette", "Add a boat's gauges"),
    ),
    tool(
        "fix_boats",
        "Fix the boats",
        "Mends what read_fleet found: adds a missing sea, controls, crew or sailor, refits a boat built before a change, moves one lying ashore to open water, names a template boat's design in Boats to come and readies a boat of the game's own to take on water. Everything it can, or one `fix` on one `object`. One change, one Undo.",
        ("palette", "Fix the boats"),
    ),
    tool(
        "add_sea",
        "Add a sea",
        "Adds a wide sea to a 3D game that has no water, just under where the player stands, or at a `level` in metres. One change, one Undo.",
        ("palette", "Add a sea"),
    ),
    {"kind": "panel", "id": "dockyard", "socket": "popup", "label": "Dockyard", "ui": "studio/dockyard.json"},
    *[{"kind": "panel", "id": name, "socket": "popup", "label": label, "stage": f"studio/{name}.json"} for name, (label, _) in STAGES.items()],
]


# Writing them ---------------------------------------------------------------------


def pages(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")) + "\n"


def pretty(value):
    return json.dumps(value, ensure_ascii=False, indent=2) + "\n"


def written():
    manifest = json.loads((PLUGIN / "cashel-plugin.json").read_text())
    manifest["studio_parts"] = STUDIO_PARTS
    out = {"cashel-plugin.json": pretty(manifest), "studio/dockyard.json": pages(POPUP), **{f"studio/{name}.json": pretty(stage_) for name, (_, stage_) in STAGES.items()}}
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
