# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.gimp-bridge.txt.
"""Open one Studio picture in GIMP and send each save of its working file back.

GIMP runs this script as a batch command when it starts. The script opens
the picture in a window, then keeps looking for saves until that window's
picture is closed. Ctrl+S saves the working XCF file; the script then writes
a flat PNG of what was saved for Studio to bring back.
"""

import os
import shutil
import sys
import time

# Keep the plugin folder unchanged when GIMP's Python imports the helper.
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_job as job  # noqa: E402

SEPARATE = "This copy is separate. Save the original working file with Ctrl+S to update Studio."
NOT_SENT = "GIMP saved your work, but Studio could not receive the PNG. Save again to retry."
UNSENT = "Your last save had not reached Studio, so it has been sent now."


def tell(Gimp, message):
    """Show a message in GIMP. A save error must leave the artist's own file alone."""
    print(message)
    try:
        Gimp.message(message)
    except Exception:
        # GIMP may be closing while a final save arrives.
        pass


def still_ours(path, work, entry):
    return os.path.isfile(path) and bool(entry.get("content")) and (
        entry["content"] == job.kept_content(work, entry["asset"]))


def bring_in(Gimp, Gio, folder, handoff, entry, path):
    """Start a fresh working file from Studio's PNG, keeping any older one."""
    image = Gimp.file_load(Gimp.RunMode.NONINTERACTIVE,
                           Gio.File.new_for_path(os.path.join(folder, entry["file"])))
    job.require(image is not None, "GIMP could not open the PNG.")
    # A Studio edit replaces the kept file. Keep the artist's layers before
    # making its replacement.
    if os.path.lexists(path):
        previous = path[:-4] + "-previous-" + handoff["job"] + ".xcf"
        job.require(os.path.isfile(path) and not os.path.lexists(previous))
        os.rename(path, previous)
        tell(Gimp, "The picture changed in Studio. Your previous GIMP file is beside this one.")
    working = Gio.File.new_for_path(path)
    Gimp.file_save(Gimp.RunMode.NONINTERACTIVE, image, working, None)
    job.require(os.path.isfile(path), "GIMP could not save the working file.")
    # Ctrl+S now saves this file without asking where.
    image.set_file(working)
    image.clean_all()
    job.write_json(os.path.join(handoff["work"], entry["asset"] + ".studio.json"),
                   {"content": entry.get("content")})
    return image


class Watched:
    """One file whose finished saves are looked for."""

    def __init__(self, path):
        self.path = path
        self.sent = job.stamp(path)
        self.last = self.sent

    def saved(self, closing=False):
        """True once a new save has stayed the same for two looks.

        When the window has closed, GIMP has finished every save it made.
        """
        now = job.stamp(self.path)
        ready = now is not None and now != self.sent and (closing or now == self.last)
        self.last = now
        if ready:
            self.sent = now
        return ready


def send_saved(Gimp, Gio, folder, entry, path):
    """Export what the working file holds now, not what the window shows later."""
    saved = Gimp.file_load(Gimp.RunMode.NONINTERACTIVE, Gio.File.new_for_path(path))
    job.require(saved is not None, "GIMP could not read the saved working file.")
    try:
        saved.undo_disable()
        job.export_png(Gimp, Gio, saved, folder, entry)
    finally:
        saved.delete()


def unsent(path, work, entry):
    """Whether the working file holds a save that never reached Studio.

    Studio rewrites the kept note each time it takes a save, so a working
    file newer than the note was saved after that, such as just before
    GIMP quit.
    """
    try:
        note = os.stat(os.path.join(work, entry["asset"] + ".studio.json"))
        return os.stat(path).st_mtime_ns > note.st_mtime_ns
    except OSError:
        return False


def send_unsent(Gimp, Gio, folder, entry, path):
    try:
        send_saved(Gimp, Gio, folder, entry, path)
    except job.Problem as error:
        tell(Gimp, str(error))
    except Exception:
        tell(Gimp, NOT_SENT)
    else:
        tell(Gimp, UNSENT)


def send_overwritten(folder, entry):
    """File > Overwrite writes Studio's PNG in the job folder. Pass it on whole."""
    source = os.path.join(folder, entry["file"])
    job.check_png(source)
    copy = os.path.join(folder, "copying-" + entry["asset"] + ".png")
    try:
        shutil.copyfile(source, copy)
        job.check_png(copy)
        job.publish(copy, job.checked(os.path.join(folder, entry["back"])))
    finally:
        if os.path.exists(copy):
            os.unlink(copy)


def same_file(image, path):
    working = image.get_file()
    where = working.get_path() if working is not None else None
    return bool(where) and os.path.normcase(os.path.realpath(where)) == os.path.normcase(path)


def alive(image):
    try:
        return bool(image.is_valid())
    except Exception:
        return False


def watch(Gimp, Gio, image, folder, entry, path):
    """Look for saves until the picture's window closes or GIMP quits."""
    working = Watched(path)
    overwritten = Watched(os.path.join(folder, entry["file"]))
    separate = False
    while True:
        closing = not alive(image)
        try:
            if working.saved(closing):
                send_saved(Gimp, Gio, folder, entry, path)
            if overwritten.saved(closing):
                send_overwritten(folder, entry)
            if closing:
                return
            ours = same_file(image, path)
            if not ours and not separate:
                tell(Gimp, SEPARATE)
            separate = not ours
        except job.Problem as error:
            tell(Gimp, str(error))
        except Exception:
            if not alive(image):
                return
            tell(Gimp, NOT_SENT)
        if closing:
            return
        time.sleep(job.LOOK)


def main(Gimp, Gio):
    folder = job.job_folder()
    handoff = job.read_job(folder, job.EDIT)
    entry = handoff["objects"][0]
    path = job.checked(os.path.join(handoff["work"], entry["asset"] + ".xcf"))
    late = False
    if still_ours(path, handoff["work"], entry):
        image = Gimp.file_load(Gimp.RunMode.NONINTERACTIVE, Gio.File.new_for_path(path))
        job.require(image is not None, "GIMP could not open the working file.")
        late = unsent(path, handoff["work"], entry)
    else:
        image = bring_in(Gimp, Gio, folder, handoff, entry, path)
    Gimp.Display.new(image)
    Gimp.displays_flush()
    if late:
        send_unsent(Gimp, Gio, folder, entry, path)
    watch(Gimp, Gio, image, folder, entry, path)


if __name__ == "__main__":
    Gimp, Gio, _ = job.gimp()
    try:
        main(Gimp, Gio)
    except Exception as error:
        tell(Gimp, str(error) if isinstance(error, job.Problem)
             else "Studio could not open this picture. Check the PNG and your local work folder.")
