"""Shared sound job, bundled identically so each bridge can run on its own."""

from dataclasses import dataclass, field
from hashlib import sha256
import json
import os
from pathlib import Path, PureWindowsPath, PurePosixPath
import re
import stat
import sys
import tempfile
import time

LIMIT = 1024 * 1024
INVALID = "Choose a supported event with its original WAV sounds and try again."
BAD_JOB = "Choose a sound or music asset and start this tool again from Studio."
CHANGED = "The project, event or target changed. Inspect the event and try again."
WAITING = ("A different level change is waiting in REVIEW.txt, so nothing changed. "
           "Approve that one, or delete the file yourself and ask for this one again.")
LEFT = "Studio closed or stopped following this watch. Start it again from Studio."
APPROVE_WITHIN = 15 * 60
# A proposal somebody may be reading is never swapped for a different one.
REVIEW_KEPT = 60 * 60
# Studio writes this file in an open job's folder again every hour.
OPEN_MARK = ".studio-open"
MARK_QUIET = 90 * 60


class Problem(Exception):
    """Only fixed messages are returned for failures."""


def check(ok, message=INVALID):
    if not ok:
        raise Problem(message)


def number(value, low=-1e6, high=1e6):
    check(type(value) in (int, float) and low <= value <= high)
    return value


def gain(db):
    return number(10 ** (number(db, -200, 200) / 20), 0, 4)


def identifier(value):
    check(isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]{1,64}", value), BAD_JOB)
    return value


def label(value, limit=128):
    check(isinstance(value, str) and value.isprintable() and 1 <= len(value) <= limit)
    return value


def key(name):
    result = re.sub(r"[^a-z0-9_]+", "_", label(name).lower()).strip("_")
    check(re.fullmatch(r"[a-z][a-z0-9_]{0,63}", result),
          "Use short parameter and marker names starting with a letter.")
    return result


def unique(pairs):
    obj = dict(pairs)
    check(len(obj) == len(pairs))
    return obj


def parse(raw):
    check(len(raw) <= LIMIT)
    value = json.loads(raw, object_pairs_hook=unique, parse_constant=lambda _: check(False))
    check(isinstance(value, dict))
    return value


def encoded(obj):
    raw = json.dumps(obj, sort_keys=True, allow_nan=False).encode()
    check(len(raw) <= LIMIT)
    return raw


class Bindings:
    def __init__(self, args):
        self.args = args
        self.names = {}
        self.sources = {}
        self.paths = {}
        self.dials = {}

    def sound(self, source):
        # A vendor path is only a name. Never open it or include its folders in the cue.
        stem = label(source.replace("\\", "/").split("/")[-1])
        check(stem.lower().endswith(".wav"), "Use original WAV sources with matching game assets.")
        stem = stem[:-4]
        check(self.paths.setdefault(stem, source) == source,
              "Use distinct WAV filenames for sources in different folders.")
        sound = self.args.get("sounds", {}).get(stem, stem)
        if not self.args.get("inspect"):
            check(re.fullmatch(r"[A-Za-z0-9_-]{1,64}", sound),
                  "Map each WAV filename without its extension to an existing sound ID.")
        self.sources[stem] = sound
        return sound

    def dial(self, name):
        dial = key(name)
        check(self.names.setdefault(dial, name) == name, "Give each parameter a distinct name.")
        source = self.args.get("parameters", {}).get(name, "speed" if dial == "speed" else "")
        check(self.args.get("inspect") or re.fullmatch(r"speed|[a-z][a-z0-9_]{0,63}\.[a-z][a-z0-9_]{0,63}", source),
              "Inspect the event and map each parameter to speed or a shared component.field.")
        self.dials[dial] = source
        check(len(self.dials) <= 8, "Use at most eight parameters.")
        return dial


def music(tempo, meter, start, markers):
    check(type(meter) is int and 1 <= meter <= 16)
    marks = {}
    for name, seconds in markers:
        tag = key(name)
        check(tag not in marks and len(marks) < 64, "Use up to 64 distinct music marker names.")
        marks[tag] = number(seconds, 0, 3600)
    return dict(tempo=number(tempo, 20, 400), beats_per_bar=meter,
                first_beat=number(start, 0, 3600), marks=marks)


def follow(layer, dial, prop, points, scale):
    curve = layer.setdefault("follow", {}).setdefault(dial, {})
    check(prop not in curve and 1 <= len(points) <= 16, "Use one curve with up to 16 points per property.")
    values = [[number(x), scale(number(y))] for x, y in points]
    check(all(a[0] < b[0] for a, b in zip(values, values[1:])))
    curve[prop] = values


@dataclass
class Reading:
    cue: dict
    event_id: str
    target: str
    level: float
    project: str = field(repr=False)
    target_name: str = "the first target"

    def __post_init__(self):
        # Project copies share object IDs. Use the editor's absolute project location
        # only as an identity. Do not open that file or put it in game data or reports.
        location = label(self.project, 4096)
        check(PurePosixPath(location).is_absolute() or PureWindowsPath(location).is_absolute(),
              "Save the project in the editor before using the bridge.")

    def identity(self):
        return (self.cue["imported"], self.event_id, self.target, sha256(self.project.encode()).hexdigest())

    def project_name(self):
        """Just the project's file name, for the person who approves an edit."""
        return self.project.replace("\\", "/").rstrip("/").split("/")[-1]


def local(path, folder=False):
    check(path.resolve() == path, BAD_JOB)
    info = path.lstat()
    check(not (getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT), BAD_JOB)
    check(stat.S_ISDIR(info.st_mode) if folder else stat.S_ISREG(info.st_mode) and info.st_nlink == 1, BAD_JOB)
    return path


def exact_directory(folder):
    # On a case-insensitive volume "Step" can open an existing "step" folder.
    # Check the stored spelling before using anybody's watch or approval files.
    with os.scandir(local(folder.parent, True)) as entries:
        for index, entry in enumerate(entries):
            check(index < 16384, "Too many work folders to check the name safely. Archive unused work first.")
            if entry.name == folder.name:
                return local(folder, True)
    raise Problem("The work folder name differs in case. Check the exact spelling of the game and sound IDs.")


def read(path):
    with local(path).open("rb") as file:
        data = file.read(LIMIT + 1)
    check(len(data) <= LIMIT)
    return data


def publish(path, data):
    local(path.parent, True)
    if os.path.lexists(path):
        local(path)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as file:
        temp = Path(file.name)
        try:
            file.write(data)
            file.close()
            temp.replace(path)
        finally:
            temp.unlink(missing_ok=True)


def inputs(folder, app):
    job = parse(read(folder / "job.json"))
    plugin = "cashel." + app + "-bridge"
    check(job["plugin"] == plugin and type(job["layout"]) is int and job["layout"] == 1, BAD_JOB)
    check(job["job"] == folder.name and job["way"] in ("open", "job"), BAD_JOB)
    watch = job["way"] == "open"
    action = "watch" if watch else "import"
    check(job["tool"] == action + "_" + app + "_event", BAD_JOB)
    game, entries, args = identifier(job["game"]), job["objects"], job["arguments"]
    check(isinstance(entries, list) and 1 <= len(entries) <= 16 and isinstance(args, dict), BAD_JOB)
    assets = []
    for entry in entries:
        asset = identifier(entry["asset"])
        check(not re.fullmatch(r"con|aux|nul|prn|com\d|lpt\d", asset, re.I), BAD_JOB)
        check(asset not in assets and entry["kind"] == "sound" and entry["link"] == game + "/" + asset, BAD_JOB)
        suffix = "wav" if assets else "cue"
        check(entry["file"] == f"out/{asset}.wav" and entry["back"] == f"back/{asset}.{suffix}", BAD_JOB)
        with local(folder / entry["file"]).open("rb") as wav:
            header = wav.read(12)
            check(header[:4] == b"RIFF" and header[8:] == b"WAVE", BAD_JOB)
        assets.append(asset)
    main = assets[0]
    check(len(main) <= 60, "Use a main sound ID no longer than 60 characters.")
    check("asset" not in args or (args["asset"] == main and "assets" not in args), BAD_JOB)
    check("assets" not in args or args["assets"] == assets, BAD_JOB)
    allowed = {"asset", "assets", "event", "sounds", "parameters"}
    check(args.keys() <= (allowed if watch else allowed | {"level_db", "inspect"}), BAD_JOB)
    for field, limit in (("sounds", 256), ("parameters", 8)):
        bindings = args.get(field, {})
        check(isinstance(bindings, dict) and len(bindings) <= limit, BAD_JOB)
        for name, value in bindings.items():
            label(name)
            label(value, 129)
    if "event" in args:
        label(args["event"], 256)
    check(type(args.get("inspect", False)) is bool, BAD_JOB)
    if "level_db" in args:
        number(args["level_db"], -80, 0)
        check("event" in args and not args.get("inspect"), "Give the exact event path to request a level edit.")
        # Normalize explicit and button selections to the same ordered list.
        args.pop("asset", None)
        args["assets"] = assets
    root = folder.parent.parent / "work" / plugin / game
    check(Path(job["work"]).resolve() == exact_directory(root), BAD_JOB)
    work = root / main
    work.mkdir(exist_ok=True)
    exact_directory(work)
    local(folder / "back", True)
    return args, main, work, watch


def approved(work, snapshot, args):
    """The artist moves a specific proposal to APPROVED.txt outside Studio."""
    path, event_id, target, project = snapshot.identity()
    details = dict(plugin=work.parent.parent.name, game=work.parent.name, project_sha256=project,
                   event=label(path, 256), event_id=label(event_id), target_id=label(target),
                   current_db=float(snapshot.level), requested_db=float(args["level_db"]),
                   assets=args["assets"], sounds=args.get("sounds", {}), parameters=args.get("parameters", {}))
    # A person reads this part. Every name is one printable line, so none can add a line of its own.
    words = (f"Change this level in the open project?\n\n"
             f"Project: {label(snapshot.project_name(), 256)}\n"
             f"Event: {label(path, 256)}\n"
             f"What changes: {label(snapshot.target_name, 256)}\n"
             f"Level now: {float(snapshot.level):g} dB\n"
             f"New level: {float(args['level_db']):g} dB\n\n"
             "To approve once, rename this file to APPROVED.txt and retry within 15 minutes.\n"
             "This edit can affect other uses of the target. Save separately in the editor.\n\n"
             "The rest is for the bridge, to check that nothing changed since.\n")
    proposal = words.encode() + encoded(details) + b"\n"
    approval = work / "APPROVED.txt"
    if os.path.lexists(approval):
        valid = 0 <= time.time() - local(approval).stat().st_mtime <= APPROVE_WITHIN and read(approval) == proposal
        approval.unlink()
        check(valid, "Nothing changed. Approval expired or the request changed. Check the project and request again.")
        return True
    review = work / "REVIEW.txt"
    if os.path.lexists(review):
        recent = time.time() - local(review).stat().st_mtime <= REVIEW_KEPT
        check(not recent or read(review) == proposal, WAITING)
    publish(review, proposal)
    return False


class StudioOpen:
    """Whether Studio still follows this job. A program's parent tells that on
    a Mac or Linux. On Windows it doesn't, so the file Studio writes again
    every hour does. The wait is counted while this computer is awake."""

    def __init__(self, folder):
        self.mark = folder / OPEN_MARK
        self.written = self.when()
        self.since = time.monotonic()

    def when(self):
        try:
            return self.mark.stat().st_mtime_ns
        except OSError:
            return None

    def quiet(self):
        written = self.when()
        if written != self.written:
            self.written, self.since = written, time.monotonic()
        return written is not None and time.monotonic() - self.since > MARK_QUIET


def snapshot(adapter, args, asset, path):
    bindings = Bindings(args)
    view = adapter.read_event(path, bindings)
    event = label(view.cue["imported"], 256)
    check(len(event.encode()) <= 256, "Use a shorter event path.")
    check(path is None or path == event, CHANGED)
    number(view.level, -200, 200)
    layers = view.cue["layers"]
    check(1 <= len(layers) <= 8 and all(1 <= len(group["sounds"]) <= 32 for group in layers),
          "Use one to eight layers and one to 32 sounds per layer.")
    for group in layers:
        number(group.get("volume", 1), 0, 4)
    view.cue["dials"] = bindings.dials
    check(args.get("inspect") or asset in bindings.sources.values(),
          "Choose a main sound used by the event, or map its WAV name to that asset.")
    target = "master" if event.startswith("event:/") else "first Play target"
    summary = f"{event}, {target} at {view.level:g} dB, {len(layers)} layers. "
    if args.get("inspect"):
        summary += "Parameters " + json.dumps(list(bindings.names.values())) + ". WAV names " + json.dumps(list(bindings.sources))
    return view, summary[:950]


def run(folder, app, adapter):
    args, asset, work, watch = inputs(folder, app)
    report = folder / "said.json"
    output = folder / "back" / (asset + ".cue")
    marker = work / "WATCHING.txt"
    token = f"Delete this file to stop watching the {app} event for {asset}.\n{folder.name}\n".encode()
    parent = os.getppid()
    end = time.monotonic() + 8 * 3600
    try:
        view, info = snapshot(adapter, args, asset, args.get("event"))
    except Exception as error:
        if watch and not os.path.lexists(marker):
            status = str(error) if isinstance(error, Problem) else adapter.FAILURE
            publish(work / "Status.txt", (status[:512] + "\n").encode())
        raise
    if args.get("inspect"):
        publish(report, encoded({"says": info}))
        return
    if "level_db" in args:
        level = args["level_db"]
        if not approved(work, view, args):
            publish(report, encoded({"says": f"Nothing changed. Review {work / 'REVIEW.txt'}. "
                                             "Only the artist may rename it to APPROVED.txt. "
                                             "Repeat this request within 15 minutes of the proposal."}))
            return
        try:
            adapter.edit(view, level)
            after, info = snapshot(adapter, args, asset, args["event"])
            check(after.identity() == view.identity() and abs(after.level - level) < 0.001)
        except Exception:
            raise Problem("The game update stopped. Check the live level in the editor before saving or retrying. "
                          "Approval has been used.") from None
        view = after
        info += "Changed the live project. Save separately in the editor."
    if watch:
        publish(marker, token)
        publish(work / "Status.txt", b"Watching this event, including unsaved changes.\n")
    elif os.path.lexists(marker):
        local(marker).unlink()
    status = "Watch ended. Import once to check the current event."
    try:
        previous = encoded(view.cue)
        publish(output, previous)
        publish(report, encoded({"says": info.strip()}))
        studio = StudioOpen(folder)
        while watch and time.monotonic() < end:
            time.sleep(3)
            if not folder.is_dir() or os.getppid() != parent or not marker.exists() or read(marker) != token:
                break
            check(not studio.quiet(), LEFT)
            later, _ = snapshot(adapter, args, asset, view.cue["imported"])
            check(later.identity() == view.identity(), CHANGED)
            data = encoded(later.cue)
            if data != previous and marker.exists() and read(marker) == token:
                publish(output, data)
                previous = data
    except Exception as error:
        status = str(error) if isinstance(error, Problem) else adapter.FAILURE
        raise
    finally:
        if watch and marker.exists() and read(marker) == token:
            marker.unlink()
            publish(work / "Status.txt", (status[:512] + "\n").encode())


def main(app, adapter):
    if len(sys.argv) != 2:
        sys.exit(BAD_JOB)
    folder = Path(sys.argv[1])
    if (not folder.is_absolute() or folder != folder.resolve() or folder.parent.name != "jobs"
            or not re.fullmatch("[0-9a-f]{24}", folder.name)
            or Path(os.environ.get("CASHEL_BRIDGE_JOB", "")) != folder):
        sys.exit(BAD_JOB)
    try:
        run(folder, app, adapter)
    except Exception as error:
        message = str(error) if isinstance(error, Problem) else adapter.FAILURE
        if folder.exists():
            publish(folder / "said.json", encoded({"problem": message}))
        raise SystemExit(1) from None
