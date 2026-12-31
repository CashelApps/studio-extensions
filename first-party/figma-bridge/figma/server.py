"""Bridge for Figma's own program: an MCP server on standard input and output.

The Studio starts it beside itself after the person says yes, and calls its
tools by the ids of the plugin's free parts. While a tool runs, it calls the
Studio back on the same link (`tools/call`) to read the game's screens, keep
its links in the plugin's store and write each screen with `apply_game_edits`,
whose edits the Studio applies when the tool finishes as one change that one
Undo takes back.

Standard library only, for Python 3.9 and later.
"""

import base64
import copy
import hashlib
import json
import os
import re
import sys

# Python would otherwise write its cache into the plugin's own folder.
sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import convert  # noqa: E402
import figma_api  # noqa: E402

NAME = "Bridge for Figma"
VERSION = "1.0.1"
PROTOCOL = "2025-06-18"
SCREEN_ID = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
# Screens a link store holds, and the store keys it uses.
INDEX_KEY = "screens"
MOST_LINKS = 64
MOST_PICTURE_MAP = 32
# How many pages of one screen file a fingerprint reads at most.
MOST_PAGES = 64
# How many layers' actions and conditions a screen's link remembers.
MOST_ASKS = 64
# How much is said of a layer's name with what it asks for.
SAID_ASKS = 128
# How many screens an update says such changes of in full.
SAID_SCREENS = 8
# The most pictures one frame may ask Figma for.
MOST_PICTURES = 64
PICTURE_TYPES = {b"\x89PNG": "image/png", b"\xff\xd8\xff": "image/jpeg"}
TOOLS = ["screen_from_figma", "update_figma_screens", "figma_screen_links",
         "unlink_figma_screen", "figma_frames"]


class ToolError(Exception):
    """Why a tool couldn't do what it was asked, for the person."""


# ---- the link to the Studio ------------------------------------------------

class Link:
    """JSON-RPC over two streams: requests from the Studio, and the program's
    own calls back while one of them runs."""

    def __init__(self, reader=None, writer=None):
        self.reader = reader or sys.stdin.buffer
        self.writer = writer or sys.stdout.buffer
        self.next_id = 0

    def send(self, message):
        self.writer.write(json.dumps(message, separators=(",", ":")).encode("utf-8") + b"\n")
        self.writer.flush()

    def read(self):
        while True:
            line = self.reader.readline()
            if not line:
                return None
            line = line.strip()
            if not line:
                continue
            try:
                message = json.loads(line.decode("utf-8"))
            except (UnicodeDecodeError, ValueError):
                message = None
            if isinstance(message, dict):
                return message
            self.send({"jsonrpc": "2.0", "id": None,
                       "error": {"code": -32700, "message": "not a JSON-RPC message"}})

    def call(self, name, arguments):
        """Calls a Studio tool back and gives its answer, or raises ToolError
        with the Studio's words when it refused."""
        self.next_id += 1
        ask = "figma-%d" % self.next_id
        self.send({"jsonrpc": "2.0", "id": ask, "method": "tools/call",
                   "params": {"name": name, "arguments": arguments}})
        while True:
            message = self.read()
            if message is None:
                raise ToolError("The Studio closed the link while %s was being called." % name)
            if message.get("id") == ask and "method" not in message:
                break
            if message.get("method") == "ping" and message.get("id") is not None:
                self.send({"jsonrpc": "2.0", "id": message["id"], "result": {}})
            elif "method" in message and message.get("id") is not None:
                # The Studio sends one call at a time; anything else now is refused.
                self.send({"jsonrpc": "2.0", "id": message["id"],
                           "error": {"code": -32603, "message": "busy with another call"}})
        if "error" in message:
            raise ToolError("The Studio refused %s: %s" % (name, (message["error"] or {}).get("message", "")))
        result = message.get("result") or {}
        words = "\n".join(part.get("text", "") for part in result.get("content") or []
                          if part.get("type") == "text")
        if result.get("isError"):
            raise ToolError(words or ("The Studio refused %s." % name))
        if result.get("structuredContent") is not None:
            return result["structuredContent"]
        try:
            return json.loads(words)
        except ValueError:
            return {"text": words}


class Studio:
    """The Studio calls a run makes, in words this program uses."""

    def __init__(self, link):
        self.link = link
        self.sizes = {}

    def progress(self, done, words):
        try:
            self.link.call("show_progress", {"done": max(0.0, min(1.0, done)), "words": words[:80]})
        except ToolError:
            pass

    def screens(self):
        """The ids of the game's screens, keeping each one's size in bytes."""
        listed = self.link.call("list_files", {})
        found = []
        self.sizes = {}
        for entry in listed.get("files") or []:
            path = entry.get("path", "") if isinstance(entry, dict) else str(entry)
            if path.startswith("screens/") and path.endswith(".html"):
                found.append(path[len("screens/"):-len(".html")])
                self.sizes[found[-1]] = entry.get("bytes") if isinstance(entry, dict) else None
        return found

    def screen_lines(self, screen):
        """A screen's lines as the Studio's reader shows them."""
        lines, offset = [], 1
        for _ in range(MOST_PAGES):
            page = self.link.call("read_file", {"path": "screens/%s.html" % screen, "offset": offset})
            content = page.get("content", "")
            if content:
                lines.extend(content.split("\n"))
            following = page.get("next_offset")
            if not page.get("cut") or not following or following <= offset:
                return lines
            offset = following
        raise ToolError("Screen %s is too long to read whole." % screen)

    def changed_by_hand(self, screen, link):
        """Whether `screen` differs from what this program last wrote there.
        Its size, as `screens` last read it, tells for a change in the part of
        a picture's line the Studio's reader leaves out; its lines tell for
        everything else. With no record of what was written, it may well."""
        if not link.get("fingerprint"):
            return True
        size, written = self.sizes.get(screen), link.get("bytes")
        if size is not None and written is not None and size != written:
            return True
        return convert.fingerprint("\n".join(self.screen_lines(screen))) != link["fingerprint"]

    def links(self):
        names = self.link.call("read_store", {"key": INDEX_KEY})
        found = {}
        for screen in names if isinstance(names, list) else []:
            if isinstance(screen, str) and SCREEN_ID.match(screen):
                kept = self.link.call("read_store", {"key": store_key(screen)})
                if (isinstance(kept, dict) and figma_api.FILE_KEY.match(str(kept.get("file")))
                        and figma_api.NODE_ID.match(str(kept.get("node")))):
                    found[screen] = kept
        return found

    def keep_links(self, links, changed, removed=()):
        for screen in removed:
            self.link.call("write_store", {"key": store_key(screen), "value": None})
        for screen in changed:
            self.link.call("write_store", {"key": store_key(screen), "value": links[screen]})
        self.link.call("write_store", {"key": INDEX_KEY, "value": sorted(links) or None})

    def write_screens(self, sources):
        edits = [{"edit": "replace_screen", "screen": screen, "source": source}
                 for screen, source in sorted(sources.items())]
        checked = self.link.call("check_edits", {"reason": "Screens from Figma", "edits": edits})
        if isinstance(checked, dict) and checked.get("would_apply") is False:
            raise ToolError("The Studio wouldn't take the screen: %s" % "; ".join(
                str(n) for n in (checked.get("notes") or [])[:4]))
        self.link.call("apply_game_edits", {"edits": edits})
        return (checked.get("notes") or []) if isinstance(checked, dict) else []


def store_key(screen):
    key = "link:" + screen
    if len(key) <= 64:
        return key
    return "link#" + hashlib.sha256(screen.encode("utf-8")).hexdigest()[:40]


# ---- pictures ---------------------------------------------------------------

def picture_type(body):
    for magic, kind in PICTURE_TYPES.items():
        if body.startswith(magic):
            return kind
    if body[:4] == b"RIFF" and body[8:12] == b"WEBP":
        return "image/webp"
    return None


def data_link(body):
    kind = picture_type(body)
    if not kind:
        return None
    return "data:%s;base64,%s" % (kind, base64.b64encode(body).decode("ascii"))


def fetch_one(figma, url):
    """One picture Figma handed out as a data link, or None when it can't be
    had or isn't a PNG, JPEG or WebP; a missing picture never stops a screen."""
    try:
        got = figma.download(url)
    except figma_api.FigmaError:
        return None
    return data_link(got[0]) if got else None


def fetch_pictures(figma, key, needs, budget, version=None):
    """Data links for the pictures `needs` lists, smallest first, within
    `budget` bytes: each image fill's own picture, then Figma's drawing of
    the layers whose own picture didn't fit. Gives a dict: `links`, `drawn`
    (the layers whose link is Figma's drawing of them), `left` (names left
    out for room) and `missing` (names Figma couldn't hand out). A picture
    Figma can't give, even one refused for its rate limit, never stops the
    screen."""
    got = {"links": {}, "drawn": set(), "left": [], "missing": []}
    if not needs:
        return got
    if len(needs) > MOST_PICTURES:
        raise ToolError("That frame has %d pictures, and one screen takes at most %d from Figma. Link a smaller "
                        "frame, or name the pictures with [asset=<id>] in Figma." % (len(needs), MOST_PICTURES))
    fills = {}
    if any(n["how"] == "fill" or n.get("ref") for n in needs):
        try:
            fills = figma.image_fills(key)
        except figma_api.FigmaError:
            fills = {}
    # Each picture's size, and its link when it could fit at all: a picture
    # used by many layers is fetched once, and one too big isn't kept.
    candidates, drawn, by_ref = {}, set(), {}
    for need in needs:
        ref = need.get("ref")
        if ref and fills.get(ref):
            if ref not in by_ref:
                link = fetch_one(figma, fills[ref])
                by_ref[ref] = (len(link), link if len(link) <= budget else None) if link else None
            if by_ref[ref]:
                candidates[need["node"]] = by_ref[ref]
    # Layers with no picture of their own yet, or one too big: Figma draws
    # them at their own size, in one call.
    redraw = [n for n in needs if n["how"] == "render" and
              (n["node"] not in candidates or candidates[n["node"]][0] > budget // max(1, len(needs)))]
    if redraw:
        try:
            rendered = figma.render(key, [n["node"] for n in redraw], scale=1, form="png", version=version)
        except figma_api.FigmaError:
            rendered = {}
        for need in redraw:
            url = rendered.get(need["node"])
            if not url:
                continue
            link = fetch_one(figma, url)
            if link and (need["node"] not in candidates or len(link) < candidates[need["node"]][0]):
                candidates[need["node"]] = (len(link), link if len(link) <= budget else None)
                drawn.add(need["node"])
    sizes = {node: size + 64 for node, (size, _) in candidates.items()}
    spent = 0
    names = {n["node"]: convert.plain(n["name"]) for n in needs}
    for node in sorted(candidates, key=lambda n: sizes[n]):
        if spent + sizes[node] <= budget and candidates[node][1]:
            got["links"][node] = candidates[node][1]
            if node in drawn:
                got["drawn"].add(node)
            spent += sizes[node]
        else:
            got["left"].append(names.get(node) or node)
    for need in needs:
        if need["node"] not in candidates:
            got["missing"].append(names[need["node"]] or need["node"])
    return got


# ---- making a screen ----------------------------------------------------------

def frame_of(data, node):
    entry = (data.get("nodes") or {}).get(node)
    if not entry or not entry.get("document"):
        raise ToolError("Figma has no frame %s in that file, or it was deleted. Copy the frame's link again." % node)
    return entry["document"]


def make_screen(figma, studio, key, node, frame, screen, options, version=None):
    """The screen's source and what to say about it."""
    pictures = options.get("pictures") or {}
    converter = convert.Converter(frame, screen, fit=options.get("fit") or "fill",
                                  keep_background=options.get("keep_background"), pictures=pictures)
    needs = converter.plan()
    bare = converter.build({})
    head = convert.MARKER + "\n"
    budget = convert.SCREEN_LIMIT - convert.SCREEN_MARGIN - len(head.encode("utf-8")) - len(bare.encode("utf-8"))
    if budget < 0:
        raise ToolError("Frame %s makes a screen of %d KB, over the 128 KB a game screen holds. Link a "
                        "smaller frame, or split it into several screens." % (
                            convert.quoted(frame.get("name") or node), len(bare) // 1024))
    got = {"links": {}, "drawn": set(), "left": [], "missing": []}
    if needs:
        studio.progress(0.5, "Fetching pictures from Figma")
        got = fetch_pictures(figma, key, needs, budget, version=version)
    images, drawn, left = got["links"], got["drawn"], got["left"]
    source = head + converter.build(images, drawn)
    while len(source.encode("utf-8")) > convert.SCREEN_LIMIT and images:
        # Rounding put it over: drop the biggest picture and try again.
        biggest = max(images, key=lambda n: len(images[n]))
        left.append(next((convert.plain(n["name"]) for n in needs if n["node"] == biggest), "") or biggest)
        del images[biggest]
        source = head + converter.build(images, drawn)
    fonts = [{"family": convert.plain(family), "styles": sorted(styles)}
             for family, styles in sorted(converter.fonts.items())]
    return source, {"pictures": len(images), "left_out": left, "missing": got["missing"],
                    "fonts": fonts, "notes": list(converter.notes), **kept_asks(converter.asks)}


def kept_asks(asks):
    """What a screen's layers send the game or when they show, as its link
    keeps it: the first ones in words, and a mark of all the rest, so that an
    update can tell when any of them changed."""
    layers = list(asks.items())
    # A layer's name doesn't count: only what it asks for.
    rest = json.dumps([[layer, ask[1:]] for layer, ask in layers[MOST_ASKS:]]).encode("utf-8", "replace")
    return {"asks": dict(layers[:MOST_ASKS]), "more_asks": max(0, len(layers) - MOST_ASKS),
            "rest_of_asks": hashlib.sha256(rest).hexdigest()[:16]}


def options_of(arguments, kept=None):
    kept = dict((kept or {}).get("options") or {})
    for key in ("fit", "keep_background", "pictures"):
        if key in arguments and arguments[key] not in (None, ""):
            kept[key] = arguments[key]
    if kept.get("fit") not in (None, "fill", "fixed"):
        raise ToolError("`fit` is `fill` or `fixed`.")
    pictures = kept.get("pictures") or {}
    if not isinstance(pictures, dict) or len(pictures) > MOST_PICTURE_MAP or not all(
            isinstance(k, str) and isinstance(v, str) and convert.ASSET_ID.match(v) and len(k) <= 128
            for k, v in pictures.items()):
        raise ToolError("`pictures` maps up to %d layer names or ids to the ids of the game's picture "
                        "assets, such as {\"Logo\": \"logo\"}." % MOST_PICTURE_MAP)
    if "keep_background" in kept and not isinstance(kept["keep_background"], bool):
        raise ToolError("`keep_background` is true or false.")
    return kept


def font_words(fonts):
    if not fonts:
        return ""
    names = ", ".join("%s (%s)" % (convert.quoted(f["family"]), ", ".join(f["styles"])) for f in fonts[:8])
    return (" It uses the fonts %s: add any the game doesn't have yet with add_game_font, or name "
            "them in screens/theme.css." % names)


def said_names(names, most=convert.SAID_NAME):
    return ", ".join(convert.quoted(name, most) for name in names[:8])


def words_for(made):
    words = ""
    if made["pictures"]:
        words += " %d picture%s inside it." % (made["pictures"], "" if made["pictures"] == 1 else "s")
    if made["left_out"]:
        words += (" Left out for room: %s. Add them to the game's assets and name each with "
                  "`pictures`, or [asset=<id>] in the layer's name." % said_names(made["left_out"]))
    if made.get("missing"):
        words += (" Figma couldn't hand out the pictures of %s, so they are left out: make the screen "
                  "again later, or add them to the game's assets and name each with `pictures`."
                  % said_names(made["missing"]))
    return words + font_words(made["fonts"])


def asks_words(screen, before, now):
    """What an update changed in the actions a screen sends or when its layers
    show, which anybody who can edit the design can change. `before` is the
    screen's link as it was, and one from before these were kept has nothing
    to compare with."""
    old, new = before.get("asks"), now["asks"]
    if not isinstance(old, dict):
        return []
    said = []
    for word, asks, other in (("new", new, old), ("gone", old, new)):
        changed = ["%s: %s" % tuple(asks[layer][:2]) for layer in asks
                   if asks[layer][1] != other.get(layer, ["", ""])[1]]
        if changed:
            said.append("%s %s%s" % (word, said_names(changed, SAID_ASKS), more_words(len(changed) - 8)))
    # Words too long to say are kept short, with a mark of the whole of them.
    longer = ["%s: %s" % tuple(new[layer][:2]) for layer in new
              if new[layer][1] == old.get(layer, ["", ""])[1]
              and len(new[layer]) > 2 and len(old[layer]) > 2 and new[layer][2] != old[layer][2]]
    if longer:
        said.append("changed further on than is shown here %s%s" % (said_names(longer, SAID_ASKS), more_words(len(longer) - 8)))
    if before.get("rest_of_asks") not in (None, now["rest_of_asks"]):
        said.append("also changed in layers past the first %d, which are too many to list" % MOST_ASKS)
    return ["%s: %s" % (screen, "; ".join(said))] if said else []


def more_words(count):
    return " and %d more" % count if count > 0 else ""


def sends_words(made):
    """What a new screen's layers send the game or when they show."""
    asks = ["%s: %s" % tuple(ask[:2]) for ask in made["asks"].values()]
    if not asks:
        return ""
    return (" Its layers' names say what they send the game or when they show: %s%s."
            % (said_names(asks, SAID_ASKS), more_words(len(asks) - 8 + made["more_asks"])))


CHANGED_HERE = ("Screen %s has been changed in the Studio since it came from Figma. Say `replace: true` to write "
                "over those changes with the frame.")
CHANGED_SKIP = ("it was changed in the Studio since it came from Figma; say replace_my_changes to write over "
                "those changes")
GONE = "it was taken out of the game; unlink it with unlink_figma_screen"


def screen_from_figma(studio, figma, arguments):
    key, node = figma_api.parse_link(arguments.get("link", ""), arguments.get("node"))
    if node is None:
        raise ToolError("That link names a file but no frame. In Figma, select the frame, right-click and "
                        "choose Copy/Paste as, Copy link to selection, or list the file's frames with figma_frames.")
    studio.progress(0.1, "Reading the frame from Figma")
    data = figma.nodes(key, [node])
    frame = frame_of(data, node)
    screen = (arguments.get("screen") or "").strip() or convert.slug(frame.get("name", ""))
    if not SCREEN_ID.match(screen) or screen == "theme":
        raise ToolError("`%s` can't be a screen's id: use letters, digits, - and _, up to 64, and not `theme`."
                        % screen[:70])
    links = studio.links()
    kept = links.get(screen)
    existing = screen in studio.screens()
    replace = bool(arguments.get("replace"))
    if existing and not replace:
        if not kept or kept.get("file") != key or kept.get("node") != node:
            raise ToolError("The game already has a screen called %s that wasn't made from this frame. Give "
                            "another `screen` id, or `replace: true` to write over it." % screen)
        if studio.changed_by_hand(screen, kept):
            raise ToolError(CHANGED_HERE % screen)
    if len(links) >= MOST_LINKS and screen not in links:
        raise ToolError("This plugin keeps at most %d links. Unlink one first." % MOST_LINKS)
    options = options_of(arguments, kept)
    source, made = make_screen(figma, studio, key, node, frame, screen, options)
    studio.progress(0.9, "Writing screen %s" % screen)
    # Asking Figma takes a while, and somebody may have worked on the screen
    # meanwhile.
    if not replace and screen in studio.screens():
        if not existing:
            raise ToolError("The game got a screen called %s while Figma was being asked, so nothing was written. "
                            "Give another `screen` id, or `replace: true` to write over it." % screen)
        if studio.changed_by_hand(screen, kept):
            raise ToolError(CHANGED_HERE % screen)
    notes = studio.write_screens({screen: source})
    links[screen] = {"file": key, "node": node, "name": convert.plain(frame.get("name")),
                     "version": data.get("version"), "modified": data.get("lastModified"),
                     "fingerprint": convert.fingerprint(source), "whole": convert.whole(source),
                     "bytes": len(source.encode("utf-8")), "asks": made["asks"],
                     "rest_of_asks": made["rest_of_asks"], "options": options}
    studio.keep_links(links, [screen])
    says = "%s screen %s from Figma frame %s." % ("Updated" if existing else "Made", screen,
                                                  convert.quoted(frame.get("name") or node))
    return {"screen": screen, "frame": convert.plain(frame.get("name")), "figma": figma_api.figma_link(key, node),
            "bytes": len(source.encode("utf-8")), "says": says + sends_words(made) + words_for(made),
            "pictures": made["pictures"], "left_out": made["left_out"], "missing": made["missing"],
            "fonts": made["fonts"],
            "notes": made["notes"] + [str(n) for n in notes][:10], "figma_calls": len(figma.calls)}


def chosen(arguments, links):
    wanted = arguments.get("screens")
    one = (arguments.get("screen") or "").strip() if isinstance(arguments.get("screen"), str) else ""
    if wanted in (None, []) and not one:
        return sorted(links)
    if wanted in (None, []):
        wanted = [one]
    if not isinstance(wanted, list) or not all(isinstance(s, str) for s in wanted):
        raise ToolError("`screens` is a list of screen ids.")
    unknown = [s for s in wanted if s not in links]
    if unknown:
        raise ToolError("%s %s made from Figma: link a screen first with screen_from_figma. Linked: %s." % (
            ", ".join(unknown), "wasn't" if len(unknown) == 1 else "weren't",
            ", ".join(sorted(links)) or "none"))
    return list(dict.fromkeys(wanted))


def update_figma_screens(studio, figma, arguments):
    links = studio.links()
    if not links:
        raise ToolError("No screen of this game was made from Figma yet. Make one with screen_from_figma.")
    screens = chosen(arguments, links)
    before = copy.deepcopy(links)
    mine = bool(arguments.get("replace_my_changes"))
    present = set(studio.screens())
    report = {"updated": [], "unchanged": [], "skipped": []}
    sources, notes, fonts, left, missing, asks = {}, [], {}, [], [], []
    by_file, hand_changed = {}, set()
    for screen in screens:
        if screen not in present:
            report["skipped"].append({"screen": screen, "why": GONE})
            continue
        if studio.changed_by_hand(screen, links[screen]):
            if not mine:
                report["skipped"].append({"screen": screen, "why": CHANGED_SKIP})
                continue
            hand_changed.add(screen)
        by_file.setdefault(links[screen]["file"], []).append(screen)
    done = 0
    for key, group in sorted(by_file.items()):
        studio.progress(0.1 + 0.7 * done / max(1, len(screens)), "Asking Figma what changed")
        info = figma.meta(key)
        version = info.get("version")
        if version and all(links[s].get("version") == version and s not in hand_changed for s in group):
            report["unchanged"].extend(group)
            done += len(group)
            continue
        nodes = sorted({links[s]["node"] for s in group})
        data = figma.nodes(key, nodes)
        for screen in group:
            done += 1
            try:
                frame = frame_of(data, links[screen]["node"])
                source, made = make_screen(figma, studio, key, links[screen]["node"], frame, screen,
                                           options_of({}, links[screen]))
            except (ToolError, convert.ConvertError) as why:
                report["skipped"].append({"screen": screen, "why": str(why)})
                continue
            print_, all_of_it = convert.fingerprint(source), convert.whole(source)
            links[screen].update({"version": data.get("version") or version,
                                  "modified": data.get("lastModified"),
                                  "name": convert.plain(frame.get("name"))})
            same = (all_of_it == links[screen]["whole"] if links[screen].get("whole")
                    else print_ == links[screen].get("fingerprint"))
            if same and screen not in hand_changed:
                links[screen]["whole"] = all_of_it
                report["unchanged"].append(screen)
                continue
            links[screen]["fingerprint"] = print_
            links[screen]["whole"] = all_of_it
            links[screen]["bytes"] = len(source.encode("utf-8"))
            links[screen]["asks"] = made["asks"]
            links[screen]["rest_of_asks"] = made["rest_of_asks"]
            sources[screen] = (source, made)
    # Asking Figma takes a while, and somebody may have worked on a screen
    # meanwhile: what they did there stays.
    present = set(studio.screens()) if sources else set()
    for screen in sorted(sources):
        if screen in present and (mine or not studio.changed_by_hand(screen, before[screen])):
            made = sources[screen][1]
            report["updated"].append(screen)
            notes.extend("%s: %s" % (screen, n) for n in made["notes"][:10])
            left.extend("%s: %s" % (screen, convert.quoted(n)) for n in made["left_out"][:8])
            missing.extend("%s: %s" % (screen, convert.quoted(n)) for n in made["missing"][:8])
            asks.extend((screen, words) for words in asks_words(screen, before[screen], made))
            for font in made["fonts"]:
                fonts.setdefault(font["family"], set()).update(font["styles"])
            continue
        del sources[screen]
        links[screen] = copy.deepcopy(before[screen])
        report["skipped"].append({"screen": screen, "why": CHANGED_SKIP if screen in present else GONE})
    sources = {screen: source for screen, (source, _) in sources.items()}
    if sources:
        studio.progress(0.9, "Writing %d screen%s" % (len(sources), "" if len(sources) == 1 else "s"))
        notes.extend(str(n) for n in studio.write_screens(sources)[:10])
    # Only links that changed are written, so an update that found nothing
    # new leaves no change behind for Undo.
    touched = [s for s in screens if links[s] != before[s]]
    if touched:
        studio.keep_links(links, touched)
    font_list = [{"family": f, "styles": sorted(s)} for f, s in sorted(fonts.items())]
    parts = []
    if report["updated"]:
        parts.append("Updated %s from Figma, as one change Undo takes back." % ", ".join(report["updated"]))
    if report["unchanged"]:
        parts.append("%s %s the same as in Figma." % (", ".join(report["unchanged"]),
                                                       "is" if len(report["unchanged"]) == 1 else "are"))
    for skipped in report["skipped"]:
        parts.append("Left %s as it is: %s." % (skipped["screen"], skipped["why"].rstrip(".")))
    if asks:
        parts.append("The design changed what its layers send the game or when they show. %s."
                     % ". ".join(words for _, words in asks[:SAID_SCREENS]))
        more = [screen for screen, _ in asks[SAID_SCREENS:]]
        if more:
            parts.append("It changed the same in %d more: %s%s." % (
                len(more), ", ".join(more[:MOST_ASKS]), more_words(len(more) - MOST_ASKS)))
    if left:
        parts.append("Pictures left out for room: %s." % ", ".join(left[:8]))
    if missing:
        parts.append("Pictures Figma couldn't hand out, left out: %s." % ", ".join(missing[:8]))
    says = " ".join(parts) + font_words(font_list)
    report.update({"says": says, "fonts": font_list, "notes": notes[:20], "figma_calls": len(figma.calls)})
    if not report["updated"] and report["skipped"] and not report["unchanged"]:
        raise ToolError(says)
    return report


def figma_screen_links(studio, figma, arguments):
    links = studio.links()
    rows = []
    for screen in sorted(links):
        link = links[screen]
        rows.append({"screen": screen, "frame": convert.plain(link.get("name")),
                     "figma": figma_api.figma_link(link["file"], link["node"]),
                     "options": link.get("options") or {}})
    if arguments.get("check") and rows:
        present = set(studio.screens())
        versions = {}
        for key in sorted({links[r["screen"]]["file"] for r in rows}):
            versions[key] = figma.meta(key).get("version")
        for row in rows:
            link = links[row["screen"]]
            if row["screen"] not in present:
                row["state"] = "taken out of the game"
                continue
            changed_here = studio.changed_by_hand(row["screen"], link)
            changed_there = versions.get(link["file"]) not in (None, link.get("version"))
            row["changed_in_studio"] = changed_here
            row["figma_file_changed"] = changed_there
    says = ("%d screen%s made from Figma: %s." % (len(rows), "" if len(rows) == 1 else "s",
                                                   ", ".join(r["screen"] for r in rows))
            if rows else "No screen of this game was made from Figma yet.")
    return {"links": rows, "says": says, "figma_calls": len(figma.calls)}


def unlink_figma_screen(studio, figma, arguments):
    screen = (arguments.get("screen") or "").strip()
    links = studio.links()
    if screen not in links:
        raise ToolError("%s wasn't made from Figma. Linked: %s." % (screen or "That screen", ", ".join(sorted(links)) or "none"))
    del links[screen]
    studio.keep_links(links, [], removed=[screen])
    return {"screen": screen, "says": "Screen %s stays in the game but no longer follows Figma." % screen}


def figma_frames(studio, figma, arguments):
    key, _ = figma_api.parse_link(arguments.get("link", ""))
    data = figma.frames(key)
    pages = []
    for page in ((data.get("document") or {}).get("children") or [])[:50]:
        frames = [{"name": convert.plain(child.get("name")), "node": child.get("id"),
                   "figma": figma_api.figma_link(key, child.get("id")), "type": child.get("type", "").lower()}
                  for child in (page.get("children") or [])
                  if child.get("type") in convert.CONTAINER_TYPES][:200]
        pages.append({"page": convert.plain(page.get("name")), "frames": frames})
    count = sum(len(p["frames"]) for p in pages)
    return {"file": convert.plain(data.get("name")), "pages": pages, "figma_calls": len(figma.calls),
            "says": "%s has %d frame%s on %d page%s." % (
                convert.quoted(data.get("name") or "The file"), count, "" if count == 1 else "s",
                len(pages), "" if len(pages) == 1 else "s")}


HANDLERS = {"screen_from_figma": screen_from_figma, "update_figma_screens": update_figma_screens,
            "figma_screen_links": figma_screen_links, "unlink_figma_screen": unlink_figma_screen,
            "figma_frames": figma_frames}


# ---- serving ------------------------------------------------------------------

def tool_list():
    tools = []
    folder = os.path.dirname(HERE)
    try:
        with open(os.path.join(folder, "cashel-plugin.json"), encoding="utf-8") as handle:
            parts = json.load(handle).get("studio_parts") or []
    except (OSError, ValueError):
        parts = []
    for part in parts:
        if part.get("runs") != "free":
            continue
        schema = {"type": "object"}
        if part.get("input"):
            try:
                with open(os.path.join(folder, part["input"]), encoding="utf-8") as handle:
                    schema = json.load(handle)
            except (OSError, ValueError):
                pass
        tools.append({"name": part["id"], "description": part.get("description", ""), "inputSchema": schema})
    return tools


def run_tool(link, name, arguments, figma=None):
    handler = HANDLERS.get(name)
    if handler is None:
        raise ToolError("%s has no tool called %s." % (NAME, name))
    if not isinstance(arguments, dict):
        raise ToolError("%s takes its input as an object." % name)
    figma = figma or figma_api.Figma()
    try:
        return handler(Studio(link), figma, arguments)
    except figma_api.FigmaError as why:
        raise ToolError(figma.redact(why))
    except convert.ConvertError as why:
        raise ToolError(str(why))


def serve(link=None, figma_factory=None):
    link = link or Link()
    while True:
        message = link.read()
        if message is None:
            return
        method = message.get("method")
        ident = message.get("id")
        if method is None or ident is None:
            continue  # a notification, or an answer nobody waits for
        if method == "initialize":
            asked = (message.get("params") or {}).get("protocolVersion") or PROTOCOL
            link.send({"jsonrpc": "2.0", "id": ident, "result": {
                "protocolVersion": asked if re.match(r"^\d{4}-\d{2}-\d{2}$", str(asked)) else PROTOCOL,
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "cashel-figma-bridge", "version": VERSION}}})
        elif method == "ping":
            link.send({"jsonrpc": "2.0", "id": ident, "result": {}})
        elif method == "tools/list":
            link.send({"jsonrpc": "2.0", "id": ident, "result": {"tools": tool_list()}})
        elif method == "tools/call":
            params = message.get("params") or {}
            figma = figma_factory() if figma_factory else figma_api.Figma()
            try:
                answer = run_tool(link, params.get("name"), params.get("arguments") or {}, figma)
                result = {"content": [{"type": "text", "text": json.dumps(answer)}],
                          "structuredContent": answer, "isError": False}
            except ToolError as why:
                result = {"content": [{"type": "text", "text": figma.redact(why)}], "isError": True}
            except Exception as why:  # noqa: BLE001 - the person reads every failure
                result = {"content": [{"type": "text", "text": "%s failed: %s" % (
                    NAME, figma.redact("%s: %s" % (type(why).__name__, why))[:400])}], "isError": True}
            link.send({"jsonrpc": "2.0", "id": ident, "result": result})
        else:
            link.send({"jsonrpc": "2.0", "id": ident,
                       "error": {"code": -32601, "message": "no such method"}})


if __name__ == "__main__":
    serve()
