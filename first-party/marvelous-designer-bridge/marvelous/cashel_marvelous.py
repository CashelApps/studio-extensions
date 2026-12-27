# Copyright (c) 2026 Cashel. See NOTICE-cashel.marvelous-designer-bridge.txt.
"""What each press of Run does in Marvelous Designer, for every tool of the bridge.

Written from scratch by Cashel against Marvelous Designer's public Python
API. Marvelous Designer has no command line that runs a script and no
hidden mode, so Studio opens it with this plugin's script and the person
presses Run in its Python Editor (or picks the script in the Plug-in
Manager). Nothing here moves the mouse or reads the screen: every step
is one of Marvelous Designer's own script functions.

The first press of a job brings the character in, as an avatar, or puts
back the project kept from last time. A later press of
dress_in_marvelous sends the clothes to Studio; drape_clothes and
set_fabric do their job and send in the same press.
"""

import glob
import os
import re
import shutil

import cashel_fit as fit
import cashel_glb as glb
import cashel_job as job
import cashel_obj as obj
from cashel_job import Problem, require

DRESS, DRAPE, FABRIC = job.TOOLS
OLDEST = 2025
OLDEST_WORDS = "This bridge needs Marvelous Designer 2025 or newer."
QUALITY = {"normal": 0, "stable": 1, "accurate": 2, "fast": 3}
FABRIC_FOLDERS = (
    "~/Documents/Marvelous Designer*/Assets/Fabric",
    "~/Documents/Marvelous Designer*/*/Assets/Fabric",
    "~/Documents/md/Assets/Fabric",
)
ALREADY_CLOTHES = ("There are already clothes in this window, and bringing the character in would replace them. "
                   "Save them if you want them, start a new project in Marvelous Designer, then run the script again.")
MOST_WORDS = 1200
SOMETHING_WENT_WRONG = ("Marvelous Designer stopped while doing this, so nothing was sent to Studio. "
                        "Check the character and its clothes, then run the script again.")


class Paths:
    def __init__(self, folder, work, asset, job_id):
        self.work = work
        self.asset = asset
        self.project = job.checked(os.path.join(work, asset + ".zprj"))
        self.previous = os.path.join(work, asset + "-previous-" + job_id + ".zprj")
        # Clothes on their way to Studio wait here, so they outlast a send that stops halfway.
        self.unsent = os.path.join(work, asset + "-unsent-" + job_id + ".zprj")
        # In the job's own folder, because each window of Marvelous Designer has a job of its own.
        self.session = os.path.join(folder, "session.json")
        self.body = os.path.join(work, asset + ".body.obj")
        self.export = os.path.join(work, asset + "-export")


def new_enough(md):
    major = md.utility_api.GetMajorVersion()
    require(type(major) is int and major >= OLDEST, OLDEST_WORDS)


def session(paths):
    """What this window noted: {"job": ..., "opened": whether it opened a kept project, "project": when that was written}."""
    try:
        return job.read_json(paths.session, 4096)
    except (OSError, ValueError, Problem):
        return {}


def still_ours(paths, work, entry):
    """Whether the kept project is of the character Studio has now."""
    # Without a content mark from Studio the note can only say the project
    # was made for this asset; Studio sends one for every model it has.
    return (os.path.isfile(paths.project) and os.path.isfile(os.path.join(work, entry["asset"] + ".studio.json"))
            and entry.get("content") == job.kept_content(work, entry["asset"]))


def open_project(md, paths):
    option = md.ApiTypes.ImportZPRJOption()
    option.bAppend = False
    option.bLoadGarment = True
    option.bLoadAvatar = True
    require(md.import_api.ImportZprj(paths.project, option),
            "Marvelous Designer couldn't open the kept project. Close it and dress the character again from Studio.")


def save_project(md, paths):
    """Save what is open beside the kept project, which stays as it was."""
    if os.path.lexists(paths.unsent):
        os.remove(job.checked(paths.unsent))
    result = md.export_api.ExportZPrj(paths.unsent, False)
    require(result and os.path.isfile(paths.unsent) and not os.path.islink(paths.unsent),
            "Marvelous Designer couldn't save the project in the work folder.")


def stamp(path):
    """The time a file was written, or None. As text, so a note keeps it whole."""
    try:
        return str(os.stat(path).st_mtime_ns)
    except OSError:
        return None


def keep_project(paths):
    """Put the saved project in the kept one's place, with a copy of the one this session opened.

    A project that another window kept since this one last looked is set
    aside too. Returns words about that one, if there is one.
    """
    noted = session(paths)
    words = ""
    if os.path.isfile(paths.project):
        now = stamp(paths.project)
        if noted.get("project") not in (None, now):
            other = "%s-%s.zprj" % (paths.previous[:-5], now)
            os.replace(job.checked(paths.project), job.checked(other))
            words = (" Another window kept a clothes project for this character meanwhile. It is beside this one, "
                     "with -previous- in its name.")
        elif noted.get("opened") and not os.path.lexists(paths.previous):
            copying = paths.previous + ".copying"
            if os.path.lexists(copying):
                os.remove(job.checked(copying))
            shutil.copyfile(paths.project, copying)
            os.replace(copying, paths.previous)
    os.replace(paths.unsent, paths.project)
    if noted:
        job.write_json(paths.session, dict(noted, project=stamp(paths.project)))
    return words


def left_unsent(paths):
    """Words about clothes an earlier session saved but never sent, if there are any."""
    ours = os.path.basename(paths.unsent)
    start = paths.asset + "-unsent-"
    found = [name for name in os.listdir(paths.work)
             if name != ours and re.fullmatch(re.escape(start) + r"[a-f0-9]{24}\.zprj", name)]
    return (" Clothes from an earlier session that never reached Studio are in the game's work folder, "
            "with -unsent- in the name.") if found else ""


def bring_in(md, folder, handoff, entry, paths):
    """A fresh project with the character as an avatar, which clothes drape over."""
    model = glb.load(os.path.join(folder, entry["file"]))
    body = glb.body(model)
    if os.path.lexists(paths.project):
        require(os.path.isfile(paths.project) and not os.path.lexists(paths.previous))
        os.rename(paths.project, paths.previous)
        kept = (" Your earlier clothes project doesn't match the character Studio has now, so it is kept beside "
                "this one with -previous- in its name.")
    else:
        kept = ""
    md.utility_api.NewProject()
    obj.write_body(paths.body, body.points, body.triangles)
    option = md.ApiTypes.ImportExportOption()
    option.ImportObjectType = 0
    option.scale = 1.0
    option.bAutoTranslate = False
    option.axisX, option.axisY, option.axisZ = 0, 1, 2
    option.bInvertX = option.bInvertY = option.bInvertZ = False
    require(md.import_api.ImportOBJ(paths.body, option),
            "Marvelous Designer couldn't bring the character in. Check the model opens in Studio, then try again.")
    save_project(md, paths)
    keep_project(paths)
    job.write_json(os.path.join(handoff["work"], entry["asset"] + ".studio.json"), {"content": entry.get("content")})
    return kept


def start(md, folder, handoff, entry, paths, need_clothes):
    """Bring the character in once per job. Returns words for the person, or None if already in."""
    if session(paths).get("job") == handoff["job"]:
        return None
    kept = still_ours(paths, handoff["work"], entry)
    require(kept or not need_clothes,
            "Dress the character in Marvelous Designer first: choose Dress in Marvelous Designer in Studio.")
    # Both ways of starting replace what is open, so clothes nobody saved stop them.
    require(not md.pattern_api.GetPatternCount() > 0, ALREADY_CLOTHES)
    unsent = left_unsent(paths)
    if kept:
        open_project(md, paths)
        words = "Your kept project is open again."
    else:
        words = "The character is in Marvelous Designer as an avatar." + bring_in(md, folder, handoff, entry, paths)
    job.write_json(paths.session, {"job": handoff["job"], "opened": kept, "project": stamp(paths.project)})
    return words + unsent


def export(md, paths, garment):
    option = md.ApiTypes.ImportExportOption()
    option.bExportGarment = garment
    option.bExportAvatar = not garment
    option.bSingleObject = False
    option.weldType = 2
    option.bThin = True
    option.scale = 1.0
    option.axisX, option.axisY, option.axisZ = 0, 1, 2
    option.bInvertX = option.bInvertY = option.bInvertZ = False
    option.bSaveInZip = False
    name = "clothes.obj" if garment else "body.obj"
    files = md.export_api.ExportOBJ(os.path.join(paths.export, name), option)
    found = [f for f in (files or []) if isinstance(f, str) and f.lower().endswith(".obj")]
    require(found and os.path.isfile(found[0]),
            "Marvelous Designer couldn't export the clothes. Try sending again.")
    path = os.path.realpath(found[0])
    require(os.path.dirname(path) == os.path.realpath(paths.export),
            "Marvelous Designer exported the clothes somewhere else. Try sending again.")
    return path


def send(md, folder, entry, paths):
    """Export the clothes, fit them to the character's bones and hand the character back."""
    require(md.pattern_api.GetPatternCount() > 0,
            "There are no clothes to send. Make or open a garment in Marvelous Designer, then run the script again.")
    # Saved before the long part, so clothes made since the last send outlast
    # a crash in it. The kept project changes only once the clothes fit.
    save_project(md, paths)
    if os.path.lexists(paths.export):
        shutil.rmtree(job.checked(paths.export))
    os.mkdir(paths.export)
    try:
        clothes = obj.read_clothes(export(md, paths, True))
        exported_body = obj.read_points(export(md, paths, False))
        model = glb.load(os.path.join(folder, entry["file"]))
        body = glb.body(model)
        place = fit.placing(body.points, exported_body)
        garments = fit.fit(body, clothes, place)
        glb.undress(model)
        glb.dress(model, garments, body.skin)
        data = glb.save_bytes(model)
    finally:
        shutil.rmtree(paths.export, ignore_errors=True)
    # The project is kept first, so a send Studio takes always has its
    # project for the next drape or fabric job.
    other = keep_project(paths)
    job.write_bytes(os.path.join(folder, entry["back"]), data)
    triangles = sum(len(g["triangles"]) for g in garments)
    pieces = len(garments)
    return ("Sent %d piece%s of clothing (%s triangles) to Studio, fitted to the character's bones. "
            "Check in Studio that they arrived. Each send is one change you can undo there."
            % (pieces, "" if pieces == 1 else "s", format(triangles, ","))) + other


def drape(md, arguments):
    job.known(arguments, ("steps", "quality"))
    steps = job.number(arguments, "steps", 200, 1, 3000)
    quality = job.choice(arguments, "quality", "accurate", tuple(QUALITY))
    require(md.pattern_api.GetPatternCount() > 0,
            "There are no clothes to drape. Make or open a garment in Marvelous Designer first.")
    md.utility_api.SetSimulationQuality(QUALITY[quality], 1 if quality == "fast" else 0)
    require(md.utility_api.Simulate(int(steps)) is not False, "Marvelous Designer couldn't drape the clothes.")
    return "Draped the clothes for %d steps at %s quality." % (steps, quality)


def colour_of(text):
    require(isinstance(text, str) and re.fullmatch(r"#?[0-9A-Fa-f]{6}", text),
            "Give the colour as six hex digits, such as #3a5f8c.")
    text = text.lstrip("#")
    return tuple(int(text[n:n + 2], 16) / 255.0 for n in (0, 2, 4))


def fabric_files(home):
    found = []
    for folder in FABRIC_FOLDERS:
        for place in sorted(glob.glob(os.path.join(home, folder[2:]))):
            if os.path.isdir(place) and not os.path.islink(place):
                found += sorted(glob.glob(os.path.join(place, "**", "*.zfab"), recursive=True))
    return [path for path in found if os.path.isfile(path) and not os.path.islink(path)]


def find_fabric(word, home):
    require(isinstance(word, str) and re.fullmatch(r"[A-Za-z0-9 _()-]{1,40}", word),
            "Name the fabric with a word from Marvelous Designer's library, such as denim or silk.")
    files = fabric_files(home)
    require(files, "Marvelous Designer's fabric library wasn't found in your Documents folder. "
                   "Download its library assets, or choose a colour only.")
    names = [os.path.splitext(os.path.basename(path))[0] for path in files]
    matches = sorted((len(name), name.lower(), name, path) for name, path in zip(names, files)
                     if word.lower() in name.lower())
    if not matches:
        some = ", ".join(name[:60] for name in sorted(set(names))[:8])
        raise Problem("No fabric in the library is called %s. Some that are: %s." % (word, some))
    return matches[0][3], matches[0][2]


def pieces_named(md, wanted):
    count = md.pattern_api.GetPatternCount()
    require(count > 0, "There are no clothes to change. Make or open a garment in Marvelous Designer first.")
    names = [str(md.pattern_api.GetPatternPieceName(n)) for n in range(count)]
    if not wanted:
        return list(range(count))
    require(isinstance(wanted, list) and all(isinstance(w, str) for w in wanted) and len(wanted) <= 200,
            "Name the pattern pieces in a list, such as [\"Sleeve_L\", \"Sleeve_R\"].")
    out = []
    for word in wanted:
        hits = [n for n, name in enumerate(names) if name.lower() == word.lower()]
        if not hits:
            raise Problem("There is no pattern piece called %s. The pieces are: %s." % (
                word[:40], ", ".join(name[:40] for name in names[:20])))
        out += [n for n in hits if n not in out]
    return out


def own_fabrics(md, pieces, paths):
    """The fabrics to colour for pieces, copied first where pieces left out share them.

    Pieces of one garment usually share a fabric, so colouring a sleeve's
    fabric would colour the whole shirt. A shared fabric is saved and added
    again as a copy that only the named pieces wear.
    """
    count = md.pattern_api.GetPatternCount()
    wearing = {}
    for piece in range(count):
        wearing.setdefault(md.fabric_api.GetFabricIndexForPattern(piece), []).append(piece)
    out = []
    for index in sorted({md.fabric_api.GetFabricIndexForPattern(piece) for piece in pieces}):
        if all(piece in pieces for piece in wearing.get(index, [])):
            out.append(index)
            continue
        copy = os.path.join(paths.work, "%s.fabric-copy.zfab" % paths.asset)
        if os.path.lexists(copy):
            os.remove(job.checked(copy))
        try:
            saved = md.fabric_api.ExportFabric(copy, index)
            require(saved and os.path.isfile(copy), "Marvelous Designer couldn't copy the fabric to colour only those pieces.")
            added = md.fabric_api.AddFabric(copy)
        finally:
            if os.path.isfile(copy):
                os.remove(copy)
        require(type(added) is int and added >= 0, "Marvelous Designer couldn't copy the fabric to colour only those pieces.")
        for piece in pieces:
            if piece in wearing.get(index, []):
                require(md.fabric_api.AssignFabricToPattern(added, piece, 1) is not False,
                        "Marvelous Designer couldn't put the fabric on a pattern piece.")
        out.append(added)
    return out


def set_fabric(md, arguments, home, paths):
    job.known(arguments, ("fabric", "colour", "pieces", "steps"))
    require("fabric" in arguments or "colour" in arguments, "Give a fabric, a colour or both.")
    steps = job.number(arguments, "steps", 60, 0, 3000)
    pieces = pieces_named(md, arguments.get("pieces"))
    colour = colour_of(arguments["colour"]) if "colour" in arguments else None
    if "fabric" in arguments:
        path, name = find_fabric(arguments["fabric"], home)
        index = md.fabric_api.AddFabric(path)
        require(type(index) is int and index >= 0, "Marvelous Designer couldn't add the fabric.")
        fabrics = [index]
        for piece in pieces:
            require(md.fabric_api.AssignFabricToPattern(index, piece, 1) is not False,
                    "Marvelous Designer couldn't put the fabric on a pattern piece.")
        words = "Put %s on %d pattern piece%s" % (name, len(pieces), "" if len(pieces) == 1 else "s")
    else:
        fabrics = own_fabrics(md, pieces, paths)
        words = "Coloured the fabric of %d pattern piece%s" % (len(pieces), "" if len(pieces) == 1 else "s")
    if colour is not None:
        for index in fabrics:
            for face in (0, 1, 2):
                md.fabric_api.SetFabricPBRMaterialBaseColor(index, face, colour[0], colour[1], colour[2], 1.0)
        words += " in #%s" % arguments["colour"].lstrip("#").lower()
    if steps:
        require(md.utility_api.Simulate(int(steps)) is not False, "Marvelous Designer couldn't settle the clothes.")
    return words + "."


def run(md, environ=None, home=None):
    """One press of Run. Returns the words shown to the person."""
    folder = job.job_folder(environ)
    handoff = job.read_job(folder)
    entry = handoff["objects"][0]
    paths = Paths(folder, handoff["work"], entry["asset"], handoff["job"])
    new_enough(md)
    tool = handoff["tool"]
    arguments = handoff["arguments"]
    home = home or os.path.expanduser("~")
    if tool == DRESS:
        job.known(arguments, ())
        words = start(md, folder, handoff, entry, paths, need_clothes=False)
        if words is not None:
            return words + " Make or drape the clothes, then run the script again to send them to Studio."
        return send(md, folder, entry, paths)
    started = start(md, folder, handoff, entry, paths, need_clothes=True)
    did = drape(md, arguments) if tool == DRAPE else set_fabric(md, arguments, home, paths)
    sent = send(md, folder, entry, paths)
    return " ".join(part for part in (started, did, sent) if part)


def tell_studio(environ, words, failed):
    """Leave the line in the job's said.json too, where Studio reads what a job said."""
    try:
        folder = job.job_folder(environ)
        job.write_json(os.path.join(folder, "said.json"), {"problem": words} if failed else {"says": words})
    except (OSError, Problem):
        pass


def shown(words):
    """The words as one plain line. Marvelous Designer's message box may read
    tags in a piece's or fabric's name as formatting, so they never reach it."""
    return " ".join(re.sub(r"[<>&\x00-\x1f\x7f]", " ", words).split())[:MOST_WORDS]


def press(md, environ=None, home=None):
    """Run, and tell the person what happened in Marvelous Designer's own message box."""
    failed = True
    try:
        words = run(md, environ, home)
        failed = False
    except Problem as problem:
        words = str(problem)
    except Exception:
        words = SOMETHING_WENT_WRONG
        import traceback
        traceback.print_exc()
    words = shown(words)
    print("Cashel: " + words)
    tell_studio(environ, words, failed)
    try:
        md.utility_api.DisplayMessageBox(words)
    except Exception:
        pass
    return words
