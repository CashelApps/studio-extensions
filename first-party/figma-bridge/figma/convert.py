"""Turn a Figma frame, as Figma's REST API gives it, into a Cashel game screen.

A game screen is HTML, CSS and SVG (engine E-0064). This module reads the
node tree of one frame (GET /v1/files/:key/nodes with geometry=paths) and
writes one screen: a <style> block with one short rule per layer, then the
layers as elements. It makes no network requests: the pictures it needs are
listed by `plan`, fetched by the caller and handed to `build`.

Every line it writes is short, except the line holding an inline picture, so
the Studio's file reader shows each line whole and a later update can tell
whether the screen was changed by hand (`fingerprint`, with the screen's size
for what a picture's line hides).

Written for Python 3.9, the oldest Python a Mac ships, with the standard
library only.
"""

import hashlib
import math
import re
import unicodedata

# The most a game screen may hold, in bytes (the Game document's limit).
SCREEN_LIMIT = 131072
# Room kept under the limit for the marker line and rounding.
SCREEN_MARGIN = 2048
# How much of each line a fingerprint reads: the Studio's reader always
# shows at least this much of a line too long to show whole.
FINGERPRINT_LINE = 512
# A line is broken at the next place it can be once it is this long, so what
# comes after it stays inside FINGERPRINT_LINE.
SHORT_LINE = 240
# How much of a name from the design is said, and the longest layer name read
# for attributes.
SAID_NAME = 80
MOST_NAME = 2000

VECTOR_TYPES = {"VECTOR", "BOOLEAN_OPERATION", "STAR", "LINE", "ELLIPSE",
                "REGULAR_POLYGON", "POLYGON"}
FRAME_TYPES = {"FRAME", "COMPONENT", "COMPONENT_SET", "INSTANCE", "SECTION"}
CONTAINER_TYPES = FRAME_TYPES | {"GROUP"}
SKIPPED_TYPES = {"SLICE", "CONNECTOR", "STICKY", "SHAPE_WITH_TEXT", "CODE_BLOCK",
                 "STAMP", "WIDGET", "EMBED", "LINK_UNFURL", "MEDIA", "WASHI_TAPE",
                 "TABLE", "TABLE_CELL"}

# Elements a layer may ask to be, with `[tag=button]` in its name.
TAGS = {"div", "span", "button", "p", "h1", "h2", "h3", "section", "header",
        "footer", "nav", "ul", "li", "label"}
# Attributes a layer may carry from its name. Event handlers (`on...`), links,
# raw markup and inline styles never, bound with `:` or not: a screen sends the
# game named actions with `@click` and is styled by the rules this module writes.
PLAIN_ATTRIBUTE = r"(?:class|id|title|aria-[a-z]+|role|disabled)"
ATTRIBUTE = re.compile(r"^(?:@[a-zA-Z][\w.:-]*|(?::|v-bind:)" + PLAIN_ATTRIBUTE +
                       r"|v-(?:if|else-if|else|show|for)|" + PLAIN_ATTRIBUTE + r")$")
SPECIAL = {"asset", "tag"}
# The attributes that say when a layer shows.
SHOWS = {"v-if", "v-show", "v-else", "v-else-if"}
ASSET_ID = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_./-]{0,127}$")
NAME_ATTRIBUTES = re.compile(r"\[([^\[\]]*)\]\s*$")
ATTRIBUTE_TOKEN = re.compile(r"""\s*([^\s=]+)(?:\s*=\s*("[^"]*"|'[^']*'|[^\s"']+))?""")

BLEND = {"MULTIPLY": "multiply", "SCREEN": "screen", "OVERLAY": "overlay",
         "DARKEN": "darken", "LIGHTEN": "lighten", "COLOR_DODGE": "color-dodge",
         "COLOR_BURN": "color-burn", "HARD_LIGHT": "hard-light",
         "SOFT_LIGHT": "soft-light", "DIFFERENCE": "difference",
         "EXCLUSION": "exclusion", "HUE": "hue", "SATURATION": "saturation",
         "COLOR": "color", "LUMINOSITY": "luminosity"}
JUSTIFY = {"MIN": "flex-start", "CENTER": "center", "MAX": "flex-end",
           "SPACE_BETWEEN": "space-between"}
ALIGN = {"MIN": "flex-start", "CENTER": "center", "MAX": "flex-end",
         "BASELINE": "baseline"}
TEXT_ALIGN = {"LEFT": "left", "RIGHT": "right", "CENTER": "center", "JUSTIFIED": "justify"}
TEXT_CASE = {"UPPER": "uppercase", "LOWER": "lowercase", "TITLE": "capitalize"}
FIT = {"FILL": "cover", "CROP": "cover", "FIT": "contain", "TILE": "none"}


class ConvertError(Exception):
    """Why a frame can't become a screen, in words for the person."""


def plain(name, most=SAID_NAME):
    """A name from the design as it may be said: one line, no hidden
    characters, and short. A design may come from anybody, and its names are
    read by the assistant too."""
    words = "".join(" " if unicodedata.category(c)[0] in "CZ" else c for c in str(name or "")[:4 * most])
    words = " ".join(words.split())
    return words if len(words) <= most else words[:most - 3].rstrip() + "..."


def quoted(name, most=SAID_NAME):
    """`plain`, in quotes, so where the name ends is clear."""
    return '"%s"' % plain(name, most).replace('"', "'")


def marked(words):
    """A short mark of the whole of `words`, for when they are kept cut."""
    return hashlib.sha256(words.encode("utf-8", "replace")).hexdigest()[:16]


def fold(text, mark, column=0, long=SHORT_LINE):
    """`text` broken onto a new line at the next `mark` once a line is over
    `long`: in place of a space, after any other mark."""
    pieces = text.split(mark)
    out = [pieces[0]]
    column += len(pieces[0])
    for piece in pieces[1:]:
        if column > long:
            out.append("\n" if mark == " " else mark + "\n")
            column = 0
        else:
            out.append(mark)
            column += len(mark)
        out.append(piece)
        column += len(piece)
    return "".join(out)


def number(value):
    """A CSS number: at most two decimals, no trailing zeros."""
    if value is None or not math.isfinite(value):
        return "0"
    text = "%.2f" % value
    text = text.rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def px(value):
    text = number(value)
    return text if text == "0" else text + "px"


def css_family(family):
    """A font's family name as it may stand inside CSS quotes: letters, digits,
    spaces and . ' - _ only, so a name can never end the style or the rule."""
    return re.sub(r"[^\w .'\-]", "", str(family))[:100].strip()


def colour(paint_colour, opacity=1.0):
    """Figma's 0-1 colour as CSS, its alpha multiplied by `opacity`."""
    r = round(max(0.0, min(1.0, paint_colour.get("r", 0))) * 255)
    g = round(max(0.0, min(1.0, paint_colour.get("g", 0))) * 255)
    b = round(max(0.0, min(1.0, paint_colour.get("b", 0))) * 255)
    a = max(0.0, min(1.0, paint_colour.get("a", 1) * opacity))
    if a >= 0.999:
        return "#%02x%02x%02x" % (r, g, b)
    return "rgba(%d,%d,%d,%s)" % (r, g, b, number(a) if a >= 0.01 else "0")


def escape_text(text):
    """Escapes text for HTML, leaving `{{ }}` joining words as written. Joining
    words holding a `<` are escaped and shown as text instead, since a `<` there
    could end the element for any reader that doesn't know them."""
    return "".join(html for html, _ in escaped_pieces(text))


def joining(text):
    """`text` cut into (piece, whether it is `{{ }}` joining words), in one
    pass however many braces are never closed."""
    pieces, at = [], 0
    while True:
        start = text.find("{{", at)
        end = text.find("}}", start + 2) if start >= 0 else -1
        if end < 0:
            pieces.append((text[at:], False))
            return pieces
        pieces.append((text[at:start], False))
        pieces.append((text[start:end + 2], True))
        at = end + 2


def escaped_pieces(text):
    """The text's HTML as (piece, whether a line may break at its spaces)."""
    pieces = []
    for part, joins in joining(text):
        if joins and "<" not in part:
            pieces.append((part, False))
        elif part:
            pieces.append((part.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"), not joins))
    return pieces


def quote_attribute(value):
    value = value.replace("&", "&amp;")
    if '"' not in value:
        return '"%s"' % value
    if "'" not in value:
        return "'%s'" % value
    return '"%s"' % value.replace('"', "&quot;")


def slug(text, most=64):
    """A screen id from a frame's name: lowercase letters, digits and dashes."""
    text = NAME_ATTRIBUTES.sub("", text or "")
    out = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
    return out[:most].strip("-") or "screen"


def layer_attributes(name):
    """The attributes a layer's name asks for, `Play [@click=play v-if=ready]`.

    Gives (attributes, special, problems): attributes in order, the special
    `asset` and `tag` values, and words for anything refused.
    """
    match = NAME_ATTRIBUTES.search(name or "") if len(name or "") <= MOST_NAME else None
    if not match:
        return [], {}, []
    attributes, special, problems = [], {}, []
    for token in ATTRIBUTE_TOKEN.finditer(match.group(1)):
        key, raw = token.group(1), token.group(2)
        if not key:
            continue
        value = None
        if raw is not None:
            value = raw[1:-1] if raw[:1] in "\"'" and len(raw) >= 2 else raw
        if key in SPECIAL:
            if value is None:
                problems.append("`%s` in a layer's name needs a value, such as [%s=...]" % (key, key))
            elif key == "tag" and value.lower() not in TAGS:
                problems.append("a layer can't be a <%s>; it may be one of %s" % (plain(value, 40), ", ".join(sorted(TAGS))))
            elif key == "asset" and not ASSET_ID.match(value):
                problems.append("`%s` isn't an asset id" % plain(value, 40))
            else:
                special[key] = value.lower() if key == "tag" else value
        elif ATTRIBUTE.match(key) and not key.lower().lstrip("@:").startswith("on"):
            attributes.append((key, value))
        else:
            problems.append("`%s` can't be set from a layer's name, so it was left out" % plain(key, 40))
    return attributes, special, problems


def visible_paints(paints):
    return [p for p in (paints or []) if p.get("visible", True) is not False]


def box_of(node):
    """The layer's unrotated box in Figma's page space: (x, y, w, h), the angle in
    radians and whether it is flipped."""
    bounds = node.get("absoluteBoundingBox") or {}
    bx, by = bounds.get("x", 0.0) or 0.0, bounds.get("y", 0.0) or 0.0
    bw, bh = bounds.get("width", 0.0) or 0.0, bounds.get("height", 0.0) or 0.0
    size = node.get("size") or {}
    w = size.get("x", bw) if size else bw
    h = size.get("y", bh) if size else bh
    angle, flipped = 0.0, False
    transform = node.get("relativeTransform")
    if transform and len(transform) == 2:
        a, c = transform[0][0], transform[0][1]
        b, d = transform[1][0], transform[1][1]
        angle = math.atan2(b, a)
        flipped = (a * d - b * c) < 0
        if abs(angle) < 1e-4:
            angle = 0.0
    if not angle and not flipped:
        return (bx, by, bw, bh), 0.0, False
    cx, cy = bx + bw / 2, by + bh / 2
    return (cx - w / 2, cy - h / 2, w, h), angle, flipped


def gradient_css(paint, w, h):
    """A Figma gradient paint as a CSS gradient over a box w by h."""
    handles = paint.get("gradientHandlePositions") or []
    stops = paint.get("gradientStops") or []
    opacity = paint.get("opacity", 1)
    if len(handles) < 2 or not stops:
        return None
    kind = paint.get("type")
    h0 = (handles[0]["x"] * w, handles[0]["y"] * h)
    h1 = (handles[1]["x"] * w, handles[1]["y"] * h)
    if kind == "GRADIENT_LINEAR":
        dx, dy = h1[0] - h0[0], h1[1] - h0[1]
        if abs(dx) < 1e-6 and abs(dy) < 1e-6:
            return None
        angle = math.atan2(dx, -dy)
        ux, uy = math.sin(angle), -math.cos(angle)
        length = abs(w * math.sin(angle)) + abs(h * math.cos(angle)) or 1.0
        parts = []
        for stop in stops:
            s = stop.get("position", 0)
            px_, py_ = h0[0] + s * dx, h0[1] + s * dy
            t = ((px_ - w / 2) * ux + (py_ - h / 2) * uy) / length + 0.5
            parts.append("%s %s%%" % (colour(stop["color"], opacity), number(t * 100)))
        return "linear-gradient(%sdeg,%s)" % (number(math.degrees(angle) % 360), ",".join(parts))
    if kind in ("GRADIENT_RADIAL", "GRADIENT_DIAMOND"):
        h2 = (handles[2]["x"] * w, handles[2]["y"] * h) if len(handles) > 2 else h1
        rx = math.hypot(h1[0] - h0[0], h1[1] - h0[1]) or 1.0
        ry = math.hypot(h2[0] - h0[0], h2[1] - h0[1]) or rx
        parts = ["%s %s%%" % (colour(s["color"], opacity), number(s.get("position", 0) * 100)) for s in stops]
        return "radial-gradient(%s %s at %s %s,%s)" % (px(rx), px(ry), px(h0[0]), px(h0[1]), ",".join(parts))
    if kind == "GRADIENT_ANGULAR":
        start = math.degrees(math.atan2(h1[0] - h0[0], -(h1[1] - h0[1])))
        parts = ["%s %s%%" % (colour(s["color"], opacity), number(s.get("position", 0) * 100)) for s in stops]
        return "conic-gradient(from %sdeg at %s %s,%s)" % (number(start % 360), px(h0[0]), px(h0[1]), ",".join(parts))
    return None


def first_colour(paints):
    """The first visible paint's colour, a gradient's first stop for a gradient."""
    for paint in reversed(visible_paints(paints)):
        if paint.get("type") == "SOLID":
            return colour(paint.get("color", {}), paint.get("opacity", 1))
        stops = paint.get("gradientStops") or []
        if stops:
            return colour(stops[0]["color"], paint.get("opacity", 1))
    return None


class Converter:
    """One frame's conversion. `plan()` lists the pictures it needs; `build()`
    writes the screen with whatever pictures it was handed."""

    def __init__(self, frame, screen, fit="fill", keep_background=None, pictures=None):
        if not isinstance(frame, dict) or frame.get("type") not in CONTAINER_TYPES:
            raise ConvertError("Pick a frame in Figma: the link points at a %s, and only a frame, "
                               "component or group becomes a screen."
                               % str((frame or {}).get("type", "nothing")).lower().replace("_", " "))
        if fit not in ("fill", "fixed"):
            raise ConvertError("`fit` is `fill` (the frame fills the game's window, each layer kept "
                               "to its Figma constraints) or `fixed` (the frame's own size, in the middle).")
        self.frame = frame
        self.screen = screen
        self.fit = fit
        self.keep_background = (screen != "hud") if keep_background is None else bool(keep_background)
        self.pictures = dict(pictures or {})
        self.notes = []
        self.fonts = {}
        # What the layers' names make the screen do, by layer: the actions
        # they send the game and when they show.
        self.asks = {}
        self.rules = []
        self.count = 0
        self.needs = []
        self._planned = False

    # ---- planning -------------------------------------------------------

    def plan(self):
        """The pictures the screen needs from Figma: a list of dicts with the
        layer's `node` id, its `name`, `how` (`render` draws the layer itself,
        `fill` fetches its image fill's own picture by `ref`) and its size."""
        self.needs = []
        self._walk_plan(self.frame, root=True)
        self._planned = True
        return list(self.needs)

    def _walk_plan(self, node, root=False):
        if not self._shown(node):
            return
        _, special, _ = layer_attributes(node.get("name", ""))
        image = self._image_fill(node)
        asset = special.get("asset") or self._mapped_asset(node)
        if root and not self.keep_background:
            image = None
        if image is not None and asset is None:
            (_, _, w, h), _, _ = box_of(node)
            if root or (node.get("children") and node.get("type") in CONTAINER_TYPES):
                if image.get("imageRef"):
                    self.needs.append({"node": node["id"], "name": node.get("name", ""),
                                       "how": "fill", "ref": image["imageRef"],
                                       "width": w, "height": h})
            else:
                self.needs.append({"node": node["id"], "name": node.get("name", ""),
                                   "how": "render", "ref": image.get("imageRef"),
                                   "width": w, "height": h})
                return
        if node.get("type") in VECTOR_TYPES and node.get("type") != "BOOLEAN_OPERATION":
            return
        if node.get("type") == "BOOLEAN_OPERATION":
            return
        for child in node.get("children") or []:
            self._walk_plan(child)

    def _shown(self, node):
        if node.get("type") in SKIPPED_TYPES:
            return False
        if node.get("visible", True) is False:
            attributes, _, _ = layer_attributes(node.get("name", ""))
            return any(k in SHOWS for k, _ in attributes)
        return True

    def _image_fill(self, node):
        for paint in visible_paints(node.get("fills")):
            if paint.get("type") == "IMAGE":
                return paint
        return None

    def _mapped_asset(self, node):
        return self.pictures.get(node.get("id")) or self.pictures.get(node.get("name", ""))

    # ---- building -------------------------------------------------------

    def build(self, images=None, drawn=()):
        """The screen's HTML. `images` maps a layer's node id to a data: link,
        for the pictures `plan` listed that were fetched and fit; `drawn` names
        the ones Figma drew whole, which already show the layer's corners,
        outline, shadows and see-through."""
        if not self._planned:
            self.plan()
        images = images or {}
        self.drawn = set(drawn)
        self.rules, self.count, self.notes, self.fonts, self.asks = [], 0, [], {}, {}
        # Only a build with no pictures is counted: they are fit, or dropped,
        # by what it leaves.
        self.held = None if images else 0
        body = []
        self._element(self.frame, None, body, images, root=True, depth=0)
        head = ["<style>",
                "*{box-sizing:border-box;margin:0;padding:0}"]
        head.extend(self.rules)
        head.append("</style>")
        return "\n".join(head + body) + "\n"

    def _holds(self, characters):
        """Counts what is about to be written, and stops once a screen can't
        hold it. A design writes some of its parts many times over, such as an
        outline for each of its paints, so a small one could otherwise fill the
        computer's memory before anybody saw how large its screen was."""
        if self.held is None:
            return
        self.held += characters
        if self.held > SCREEN_LIMIT:
            raise ConvertError("Frame %s makes a screen over the 128 KB a game screen holds. Link a smaller "
                               "frame, or split it into several screens."
                               % quoted(self.frame.get("name") or self.frame.get("id")))

    def _class(self, declarations, attributes=()):
        """A new rule's class name, followed by any classes the layer's name
        asks for (`[class=glass]`), so the element carries one `class`."""
        self.count += 1
        name = "f%d" % self.count
        rule = ".%s{%s}" % (name, ";".join(declarations))
        self._holds(len(rule))
        rule = fold(rule, ";")
        # Only one declaration longer than that, such as a gradient of many
        # colours, is broken inside.
        self.rules.extend(fold(line, ",", long=FINGERPRINT_LINE - 100) for line in rule.split("\n"))
        for key, value in attributes:
            if key == "class" and value:
                own = " ".join(re.sub(r"[^\w-]", "", word) for word in value.split())
                if own.strip():
                    name += " " + own.strip()
        return name

    def _note(self, node, words):
        line = "%s: %s" % (quoted(node.get("name") or node.get("id")), words)
        if line not in self.notes and len(self.notes) < 40:
            self.notes.append(line)

    def _element(self, node, parent, out, images, root=False, depth=0, flow=None):
        if not self._shown(node):
            return
        if depth > 64:
            self._note(node, "layers nested more than 64 deep were left out")
            return
        kind = node.get("type")
        if node.get("isMask"):
            self._note(node, "a mask layer was left out, and the layers it masked are drawn whole")
            return
        attributes, special, problems = layer_attributes(node.get("name", ""))
        for problem in problems:
            self._note(node, problem)
        asks = " ".join(key if value is None else "%s=%s" % (key, value)
                        for key, value in attributes if key.startswith("@") or key in SHOWS)
        if asks:
            layer = NAME_ATTRIBUTES.sub("", node.get("name", ""))
            said = plain(asks, SAID_NAME)
            # A layer deep inside others has a long id, and two of those can
            # start the same.
            whole_id = str(node.get("id"))
            kept_id = plain(whole_id)
            if kept_id != whole_id:
                kept_id += " " + marked(whole_id)
            self.asks[kept_id] = [plain(layer, 40), said] + ([] if said == asks else [marked(asks)])
        style = self._place(node, parent, root, flow)
        tag = special.get("tag", "div")
        asset = special.get("asset") or self._mapped_asset(node)
        image = self._image_fill(node)
        if root and not self.keep_background:
            image = None
        children = node.get("children") or []
        is_picture = image is not None and not root and not (children and kind in CONTAINER_TYPES)
        if kind == "TEXT" and not (asset or is_picture):
            self._text(node, style, attributes, tag, out, depth)
            return
        if kind in VECTOR_TYPES and not (asset or is_picture):
            self._vector(node, style, attributes, out, depth)
            return
        indent = " " * min(depth, 16)
        extra = self._attributes(node, attributes)
        if asset or is_picture:
            # The layer is a picture: the game's own asset, or what Figma drew.
            fit = FIT.get((image or {}).get("scaleMode", "FILL"), "cover")
            if asset:
                style.append("object-fit:%s" % fit)
                self._look(node, style)
                name = self._class(style, attributes)
                out.append('%s<img class="%s"%s src="asset:%s">' % (indent, name, extra, asset))
                return
            link = images.get(node["id"])
            if link:
                if node["id"] not in self.drawn:
                    style.append("object-fit:%s" % fit)
                    self._look(node, style)
                name = self._class(style, attributes)
                out.append('%s<img class="%s"%s src="%s">' % (indent, name, extra, link))
            else:
                self._note(node, "its picture didn't fit in the screen, so it is left out; add the picture "
                                 "to the game's assets and name it with [asset=<id>]")
                self._paint(node, style, with_images=False)
                name = self._class(style, attributes)
                out.append('%s<%s class="%s"%s></%s>' % (indent, tag, name, extra, tag))
            return
        self._paint(node, style, with_images=True, root=root)
        layout = node.get("layoutMode") if kind in FRAME_TYPES else None
        if layout in ("HORIZONTAL", "VERTICAL"):
            style.extend(self._flex(node, layout))
        if node.get("clipsContent") and kind in FRAME_TYPES:
            style.append("overflow:hidden")
        name = self._class(style, attributes)
        out.append('%s<%s class="%s"%s>' % (indent, tag, name, extra))
        if image is not None and not asset:
            link = images.get(node["id"])
            if link:
                fill_style = ["position:absolute", "left:0", "top:0", "width:100%", "height:100%",
                              "object-fit:%s" % FIT.get(image.get("scaleMode", "FILL"), "cover"),
                              "border-radius:inherit"]
                if image.get("opacity", 1) < 1:
                    fill_style.append("opacity:%s" % number(image["opacity"]))
                out.append('%s <img class="%s" src="%s">' % (indent, self._class(fill_style), link))
            else:
                self._note(node, "its picture fill didn't fit in the screen, so it is left out; "
                                 "add the picture to the game's assets and name it with [asset=<id>]")
        for child in children:
            self._element(child, node, out, images, depth=depth + 1,
                          flow=layout if layout in ("HORIZONTAL", "VERTICAL") else None)
        out.append("%s</%s>" % (indent, tag))

    def _attributes(self, node, attributes):
        parts = [' data-figma="%s"' % re.sub(r"[^A-Za-z0-9:;-]", "", str(node.get("id", "")))]
        for key, value in attributes:
            if key == "class":
                continue
            parts.append(" %s" % key if value is None else " %s=%s" % (key, quote_attribute(value)))
        return "".join(parts)

    # ---- placing --------------------------------------------------------

    def _place(self, node, parent, root, flow):
        (x, y, w, h), angle, flipped = box_of(node)
        style = []
        if root:
            if self.fit == "fill":
                style += ["position:absolute", "left:0", "top:0", "width:100%", "height:100%"]
            else:
                style += ["position:absolute", "left:calc(50%% - %s)" % px(w / 2),
                          "top:calc(50%% - %s)" % px(h / 2), "width:%s" % px(w), "height:%s" % px(h)]
            return style
        absolute = flow is None or node.get("layoutPositioning") == "ABSOLUTE"
        if not absolute:
            style.append("position:relative")
            style.extend(self._flow_size(node, flow, w, h))
            return style
        (px0, py0, pw, ph), _, _ = box_of(parent)
        left, top = x - px0, y - py0
        right, bottom = pw - left - w, ph - top - h
        constraints = node.get("constraints") or {}
        horizontal = constraints.get("horizontal", "LEFT")
        vertical = constraints.get("vertical", "TOP")
        if parent.get("type") == "GROUP" or angle or flipped:
            horizontal, vertical = "LEFT", "TOP"
        style.append("position:absolute")
        style.extend(self._axis("left", "right", "width", horizontal, left, right, w, pw))
        style.extend(self._axis("top", "bottom", "height", vertical, top, bottom, h, ph))
        if node.get("type") == "TEXT" and node.get("style", {}).get("textAutoResize") in (
                "HEIGHT", "WIDTH_AND_HEIGHT"):
            style = [s for s in style if not s.startswith("height:") and not s.startswith("bottom:")]
            if not any(s.startswith("top:") for s in style):
                style.append("top:%s" % px(top))
        transforms = []
        if angle:
            transforms.append("rotate(%sdeg)" % number(math.degrees(angle)))
        if flipped:
            transforms.append("scaleX(-1)")
        if transforms:
            style.append("transform:%s" % " ".join(transforms))
        return style

    @staticmethod
    def _axis(start, end, size, constraint, near, far, length, whole):
        if constraint in ("RIGHT", "BOTTOM"):
            return ["%s:%s" % (end, px(far)), "%s:%s" % (size, px(length))]
        if constraint in ("LEFT_RIGHT", "TOP_BOTTOM"):
            return ["%s:%s" % (start, px(near)), "%s:%s" % (end, px(far))]
        if constraint == "CENTER":
            return ["%s:calc(50%% + %s)" % (start, px(near - whole / 2)), "%s:%s" % (size, px(length))]
        if constraint == "SCALE" and whole > 0:
            return ["%s:%s%%" % (start, number(near / whole * 100)),
                    "%s:%s%%" % (size, number(length / whole * 100))]
        return ["%s:%s" % (start, px(near)), "%s:%s" % (size, px(length))]

    def _flow_size(self, node, flow, w, h):
        style = ["flex-shrink:0"]
        sizing_h = node.get("layoutSizingHorizontal")
        sizing_v = node.get("layoutSizingVertical")
        if sizing_h is None:
            sizing_h = "FILL" if (flow == "HORIZONTAL" and node.get("layoutGrow")) or (
                flow == "VERTICAL" and node.get("layoutAlign") == "STRETCH") else "FIXED"
        if sizing_v is None:
            sizing_v = "FILL" if (flow == "VERTICAL" and node.get("layoutGrow")) or (
                flow == "HORIZONTAL" and node.get("layoutAlign") == "STRETCH") else "FIXED"
        for axis, sizing, length in (("width", sizing_h, w), ("height", sizing_v, h)):
            along = (axis == "width") == (flow == "HORIZONTAL")
            if sizing == "FILL":
                style.append("flex-grow:1;flex-basis:0" if along else "align-self:stretch")
            elif sizing == "FIXED" or node.get("type") != "TEXT":
                if sizing != "HUG" or node.get("type") in VECTOR_TYPES:
                    style.append("%s:%s" % (axis, px(length)))
        return style

    def _flex(self, node, layout):
        style = ["display:flex", "flex-direction:%s" % ("row" if layout == "HORIZONTAL" else "column")]
        style.append("justify-content:%s" % JUSTIFY.get(node.get("primaryAxisAlignItems", "MIN"), "flex-start"))
        style.append("align-items:%s" % ALIGN.get(node.get("counterAxisAlignItems", "MIN"), "flex-start"))
        if node.get("layoutWrap") == "WRAP":
            style.append("flex-wrap:wrap")
        gap = node.get("itemSpacing", 0) or 0
        if node.get("primaryAxisAlignItems") != "SPACE_BETWEEN" and gap:
            if node.get("layoutWrap") == "WRAP" and node.get("counterAxisSpacing") is not None:
                cross = node.get("counterAxisSpacing") or 0
                style.append("gap:%s %s" % ((px(cross), px(gap)) if layout == "HORIZONTAL" else (px(gap), px(cross))))
            else:
                style.append("gap:%s" % px(gap))
        pads = [node.get("paddingTop", 0) or 0, node.get("paddingRight", 0) or 0,
                node.get("paddingBottom", 0) or 0, node.get("paddingLeft", 0) or 0]
        if any(pads):
            style.append("padding:%s" % " ".join(px(p) for p in pads))
        return style

    # ---- painting -------------------------------------------------------

    def _paint(self, node, style, with_images=True, root=False):
        (_, _, w, h), _, _ = box_of(node)
        if not root or self.keep_background:
            layers = []
            for paint in reversed(visible_paints(node.get("fills"))):
                kind = paint.get("type")
                if kind == "SOLID":
                    c = colour(paint.get("color", {}), paint.get("opacity", 1))
                    layers.append(("solid", c))
                elif kind and kind.startswith("GRADIENT_"):
                    g = gradient_css(paint, w, h)
                    if g:
                        layers.append(("gradient", g))
                elif kind == "IMAGE":
                    continue
                elif kind:
                    self._note(node, "its %s fill can't be drawn on a screen" % kind.lower())
            if len(layers) == 1 and layers[0][0] == "solid":
                style.append("background-color:%s" % layers[0][1])
            elif layers:
                style.append("background:%s" % ",".join(
                    "linear-gradient(%s,%s)" % (v, v) if k == "solid" else v for k, v in layers))
        self._look(node, style)

    def _look(self, node, style):
        """The layer's outline, corners, shadows and see-through."""
        self._stroke(node, style)
        radius = node.get("rectangleCornerRadii")
        if radius and len(radius) == 4 and any(radius):
            style.append("border-radius:%s" % " ".join(px(r) for r in radius))
        elif node.get("cornerRadius"):
            style.append("border-radius:%s" % px(node["cornerRadius"]))
        self._effects(node, style, text=False)
        self._opacity(node, style)

    def _stroke(self, node, style):
        strokes = visible_paints(node.get("strokes"))
        weight = node.get("strokeWeight") or 0
        if not strokes or not weight:
            return
        c = first_colour(strokes)
        if not c:
            return
        dashed = "dashed" if node.get("strokeDashes") else "solid"
        align = node.get("strokeAlign", "INSIDE")
        sides = node.get("individualStrokeWeights")
        if align == "OUTSIDE" and not sides:
            style.append("outline:%s %s %s" % (px(weight), dashed, c))
            return
        if align == "CENTER" and not sides:
            style.append("outline:%s %s %s" % (px(weight), dashed, c))
            style.append("outline-offset:%s" % px(-weight / 2))
            return
        if sides:
            for side in ("top", "right", "bottom", "left"):
                width = sides.get(side, 0) or 0
                if width:
                    style.append("border-%s:%s %s %s" % (side, px(width), dashed, c))
        else:
            style.append("border:%s %s %s" % (px(weight), dashed, c))

    def _effects(self, node, style, text=False, svg=False):
        shadows, filters, backdrop = [], [], []
        for effect in node.get("effects") or []:
            if effect.get("visible", True) is False:
                continue
            kind = effect.get("type")
            radius = effect.get("radius", 0) or 0
            offset = effect.get("offset") or {}
            c = colour(effect.get("color", {"r": 0, "g": 0, "b": 0, "a": 0.25}))
            if kind in ("DROP_SHADOW", "INNER_SHADOW"):
                ox, oy = px(offset.get("x", 0)), px(offset.get("y", 0))
                if svg:
                    if kind == "DROP_SHADOW":
                        filters.append("drop-shadow(%s %s %s %s)" % (ox, oy, px(radius / 2), c))
                elif text:
                    if kind == "DROP_SHADOW":
                        shadows.append("%s %s %s %s" % (ox, oy, px(radius), c))
                else:
                    spread = effect.get("spread", 0) or 0
                    shadows.append("%s%s %s %s %s %s" % ("inset " if kind == "INNER_SHADOW" else "",
                                                         ox, oy, px(radius), px(spread), c))
            elif kind == "LAYER_BLUR":
                filters.append("blur(%s)" % px(radius / 2))
            elif kind == "BACKGROUND_BLUR":
                backdrop.append("blur(%s)" % px(radius / 2))
        if shadows:
            style.append("%s:%s" % ("text-shadow" if text else "box-shadow", ",".join(shadows)))
        if filters:
            style.append("filter:%s" % " ".join(filters))
        if backdrop:
            style.append("backdrop-filter:%s" % " ".join(backdrop))

    def _opacity(self, node, style):
        opacity = node.get("opacity", 1)
        if opacity is not None and opacity < 0.999:
            style.append("opacity:%s" % number(max(0.0, opacity)))
        blend = BLEND.get(node.get("blendMode", ""))
        if blend:
            style.append("mix-blend-mode:%s" % blend)

    # ---- text -----------------------------------------------------------

    def _text_style(self, type_style, fills, base=None):
        decl = []
        family = type_style.get("fontFamily")
        if family and (base is None or family != base.get("fontFamily")):
            decl.append('font-family:"%s",sans-serif' % css_family(family))
        weight = type_style.get("fontWeight")
        if weight and (base is None or weight != base.get("fontWeight")):
            decl.append("font-weight:%s" % number(weight))
        italic = type_style.get("italic")
        if italic is not None and (base is None or italic != base.get("italic")):
            decl.append("font-style:%s" % ("italic" if italic else "normal"))
        size = type_style.get("fontSize")
        if size and (base is None or size != base.get("fontSize")):
            decl.append("font-size:%s" % px(size))
        unit = type_style.get("lineHeightUnit")
        line = type_style.get("lineHeightPx")
        if line and unit != "INTRINSIC_%" and (base is None or line != base.get("lineHeightPx")):
            decl.append("line-height:%s" % px(line))
        spacing = type_style.get("letterSpacing")
        if spacing and (base is None or spacing != base.get("letterSpacing")):
            decl.append("letter-spacing:%s" % px(spacing))
        case = type_style.get("textCase")
        if case and (base is None or case != base.get("textCase")):
            decl.append("text-transform:%s" % TEXT_CASE.get(case, "none"))
        decoration = type_style.get("textDecoration")
        if decoration and (base is None or decoration != base.get("textDecoration")):
            decl.append("text-decoration:%s" % {"UNDERLINE": "underline",
                                                "STRIKETHROUGH": "line-through"}.get(decoration, "none"))
        if fills is not None:
            c = first_colour(fills)
            if c:
                decl.append("color:%s" % c)
        if family:
            entry = self.fonts.setdefault(family, set())
            entry.add("%s%s" % (number(weight or 400), " italic" if italic else ""))
        return decl

    def _text(self, node, style, attributes, tag, out, depth):
        base = node.get("style") or {}
        style.extend(self._text_style(base, node.get("fills")))
        align = base.get("textAlignHorizontal")
        if align and align != "LEFT":
            style.append("text-align:%s" % TEXT_ALIGN.get(align, "left"))
        resize = base.get("textAutoResize")
        if resize == "WIDTH_AND_HEIGHT":
            style.append("white-space:nowrap")
        elif resize == "TRUNCATE" or base.get("textTruncation") == "ENDING":
            style += ["overflow:hidden", "text-overflow:ellipsis", "white-space:nowrap"]
        vertical = base.get("textAlignVertical", "TOP")
        if vertical in ("CENTER", "BOTTOM") and resize not in ("HEIGHT", "WIDTH_AND_HEIGHT"):
            style += ["display:flex", "flex-direction:column",
                      "justify-content:%s" % ("center" if vertical == "CENTER" else "flex-end")]
        self._effects(node, style, text=True)
        self._opacity(node, style)
        characters = node.get("characters", "") or ""
        if len(characters) > SCREEN_LIMIT:
            raise ConvertError("The text layer %s holds more words than a game screen can. Shorten it, or "
                               "link a smaller frame." % quoted(node.get("name")))
        pieces = self._runs(characters, node, base)
        self._holds(sum(len(html) for html, _ in pieces))
        if any(joins and "<" in part for part, joins in joining(characters)):
            self._note(node, "joining words with a `<` in them are shown as written; "
                             "turn the comparison round, `b > a`, to keep them")
        indent = " " * min(depth, 16)
        name = self._class(style, attributes)
        if vertical in ("CENTER", "BOTTOM") and resize not in ("HEIGHT", "WIDTH_AND_HEIGHT"):
            pieces = [("<span>", False)] + pieces + [("</span>", False)]
        line = '%s<%s class="%s"%s>' % (indent, tag, name, self._attributes(node, attributes))
        for html, breaks in pieces:
            line += fold(html, " ", len(line) - line.rfind("\n") - 1) if breaks else html
        out.append("%s</%s>" % (line, tag))

    def _runs(self, text, node, base):
        """The text's HTML in pieces, as `escaped_pieces` gives them."""
        overrides = node.get("characterStyleOverrides") or []
        table = node.get("styleOverrideTable") or {}
        runs, current, chunk, unit = [], None, [], 0
        for ch in text:
            style_id = overrides[unit] if unit < len(overrides) else 0
            unit += 2 if ord(ch) > 0xFFFF else 1
            if style_id != current and chunk:
                runs.append((current, "".join(chunk)))
                chunk = []
            current = style_id
            chunk.append(ch)
        if chunk:
            runs.append((current, "".join(chunk)))
        parts = []
        for style_id, chunk in runs:
            pieces = [(html.replace("\n", "<br>"), breaks) for html, breaks in escaped_pieces(chunk)]
            override = table.get(str(style_id)) if style_id else None
            if override:
                merged = dict(base)
                merged.update(override)
                decl = self._text_style(merged, override.get("fills"), base=base)
                if decl:
                    pieces = [('<span class="%s">' % self._class(decl), False)] + pieces + [("</span>", False)]
            parts.extend(pieces)
        return parts

    # ---- vectors --------------------------------------------------------

    def _vector(self, node, style, attributes, out, depth):
        (_, _, w, h), _, _ = box_of(node)
        fills = visible_paints(node.get("fills"))
        strokes = visible_paints(node.get("strokes"))
        margin = (node.get("strokeWeight") or 0) if strokes else 0
        margin = max(margin, 1.0) if margin else 0
        if margin:
            style = self._grow(style, margin)
        self._effects(node, style, svg=True)
        self._opacity(node, style)
        style.append("overflow:visible")
        name = self._class(style, attributes)
        indent = " " * min(depth, 16)
        view = "%s %s %s %s" % (number(-margin), number(-margin), number(w + 2 * margin), number(h + 2 * margin))
        lines = ['%s<svg class="%s"%s viewBox="%s" width="%s" height="%s">'
                 % (indent, name, self._attributes(node, attributes), view,
                    number(w + 2 * margin), number(h + 2 * margin))]
        defs = []
        geometry = node.get("fillGeometry") or []
        if not geometry and not node.get("strokeGeometry") and fills:
            self._note(node, "Figma gave no outline for this shape, so it is left out; "
                             "check the link's file can be read with geometry")
        self._paths(node, geometry, fills, w, h, defs, lines, indent, "f")
        self._paths(node, node.get("strokeGeometry") or [], strokes, w, h, defs, lines, indent, "s")
        if defs:
            lines.insert(1, "%s <defs>%s</defs>" % (indent, fold("".join(defs), ">")))
        lines.append("%s</svg>" % indent)
        out.extend(lines)

    @staticmethod
    def _grow(style, margin):
        grown = []
        for declaration in style:
            key, _, value = declaration.partition(":")
            if key in ("left", "top", "right", "bottom") and value.endswith("px") and "calc" not in value:
                grown.append("%s:%s" % (key, px(float(value[:-2]) - margin)))
            elif key in ("width", "height") and value.endswith("px"):
                grown.append("%s:%s" % (key, px(float(value[:-2]) + 2 * margin)))
            elif key in ("left", "top") and value.startswith("calc(50% + ") and value.endswith("px)"):
                grown.append("%s:calc(50%% + %s)" % (key, px(float(value[11:-3]) - margin)))
            else:
                grown.append(declaration)
        return grown

    def _paths(self, node, geometry, paints, w, h, defs, lines, indent, prefix):
        if not geometry or not paints:
            return
        outlines = []
        for path in geometry:
            d = path.get("path", "")
            if re.match(r"^[MmLlHhVvCcSsQqTtAaZz0-9eE.,+\-\s]*$", d):
                outlines.append((d, ' fill-rule="evenodd"' if path.get("windingRule") == "EVENODD" else ""))
            else:
                self._note(node, "a path with characters SVG doesn't use was left out")
        for paint in paints:
            fill = None
            kind = paint.get("type")
            if kind == "SOLID":
                c = paint.get("color", {})
                fill = colour(c, paint.get("opacity", 1))
            elif kind and kind.startswith("GRADIENT_"):
                fill = self._svg_gradient(node, paint, w, h, defs, prefix)
            if not fill:
                if kind not in ("IMAGE",):
                    self._note(node, "a %s paint on a shape can't be drawn, so it is left out"
                               % (kind or "missing").lower())
                continue
            for d, rule in outlines:
                self._holds(len(d))
                lines.append('%s <path fill="%s"%s d="%s"/>' % (indent, fill, rule, fold(d, " ")))

    def _svg_gradient(self, node, paint, w, h, defs, prefix):
        handles = paint.get("gradientHandlePositions") or []
        stops = paint.get("gradientStops") or []
        if len(handles) < 2 or not stops:
            return None
        gid = "g%s%s%d" % (re.sub(r"[^A-Za-z0-9]", "_", node.get("id", "")), prefix, len(defs))
        opacity = paint.get("opacity", 1)
        stop_lines = "".join('<stop offset="%s" stop-color="%s"/>' % (number(s.get("position", 0)),
                                                                  colour(s["color"], opacity)) for s in stops)
        h0 = (handles[0]["x"] * w, handles[0]["y"] * h)
        h1 = (handles[1]["x"] * w, handles[1]["y"] * h)
        if paint.get("type") == "GRADIENT_LINEAR":
            defs.append('<linearGradient id="%s" gradientUnits="userSpaceOnUse" x1="%s" y1="%s" x2="%s" y2="%s">%s'
                        '</linearGradient>' % (gid, number(h0[0]), number(h0[1]), number(h1[0]),
                                                number(h1[1]), stop_lines))
        else:
            r = math.hypot(h1[0] - h0[0], h1[1] - h0[1]) or 1.0
            defs.append('<radialGradient id="%s" gradientUnits="userSpaceOnUse" cx="%s" cy="%s" r="%s">%s'
                        '</radialGradient>' % (gid, number(h0[0]), number(h0[1]), number(r), stop_lines))
        self._holds(len(defs[-1]))
        return "url(#%s)" % gid


# The first line of a screen made from Figma. It doesn't name the file: a
# screen goes wherever the game does, and with a file's key anybody could try
# to open the design.
MARKER = "<!-- Made from Figma by Bridge for Figma. -->"


def whole(source):
    """A hash of the screen's whole source, which tells an update whether
    anything at all changed (the fingerprint reads only what the Studio's file
    reader shows, so it misses changes far along a picture's line)."""
    return "sha256:" + hashlib.sha256(source.encode("utf-8")).hexdigest()


def fingerprint(source):
    """A screen's fingerprint, read as the Studio's file reader shows it: each
    line up to FINGERPRINT_LINE characters, line endings and trailing blank
    lines ignored."""
    lines = source.replace("\r\n", "\n").split("\n")
    while lines and not lines[-1].strip():
        lines.pop()
    digest = hashlib.sha256()
    for line in lines:
        digest.update(line[:FINGERPRINT_LINE].encode("utf-8"))
        digest.update(b"\n")
    return "sha256:" + digest.hexdigest()
