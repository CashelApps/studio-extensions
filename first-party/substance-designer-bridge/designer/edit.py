# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-designer-bridge.txt.
"""Change a Studio model's material in Designer. Each save brings the maps back.

One Designer package is kept per model in the plugin's work folder. A
material doesn't depend on the model's shape, so the same package is opened
again whatever changed in Studio.
"""

import os
import sys

# Keep the plugin folder unchanged when Designer imports the helpers.
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_designer as designing  # noqa: E402
import cashel_job as job  # noqa: E402

# How often to look for a save when Designer has no save callback.
LOOK = 1.5
OPENING = "Studio could not open this model in Designer. Check the GLB and your local work folder."
SENDING = ("Designer saved your work, but Studio could not receive the model. "
           "Check the link and save again.")


class Session:
    def __init__(self, app, folder, handoff):
        self.app, self.folder, self.handoff = app, folder, handoff
        self.entry = handoff["objects"][0]
        arguments = handoff["arguments"]
        self.directx = job.choice(arguments, "normal_format", "directx", ("directx", "opengl")) == "directx"
        self.wanted = job.words(arguments, "material", 64)
        self.path = job.checked(os.path.join(handoff["work"], self.entry["asset"] + ".sbs"))
        self.package = None
        self.stamp = None
        self.sending = False
        self.again = False

    def start(self):
        job.require(not job.open_elsewhere(self.handoff["work"], self.entry, self.handoff["job"]),
                    job.STILL_OPEN)
        job.say_open(self.handoff["work"], self.entry, self.handoff["job"])
        try:
            self.open()
        except Exception:
            self.closed()
            raise
        designing.at_quit(self.closed)
        self.beat()

    def open(self):
        if os.path.isfile(self.path):
            self.package = designing.load(self.app, self.path)
        else:
            self.package = designing.starter(self.app, self.path)
        graph = designing.graph_of(self.package, self.wanted)
        self.app.getUIMgr().openResourceInEditor(graph)
        self.stamp = self.now()
        register = getattr(self.app, "registerAfterFileSavedCallback", None)
        if register is not None:
            # Keep the answer: Designer drops a callback whose handle is lost.
            self.handle = register(self.saved_file)
        else:
            designing.later(LOOK, self.look)
        designing.tell(f"Change the material and save to send {job.name_of(self.entry)} to Studio.")

    def beat(self):
        """Every few seconds, say that the material is open here.

        Another window, or Change the sliders, then leaves its file alone.
        """
        try:
            if designing.saved_at(self.app, self.path) is not None:
                job.say_open(self.handoff["work"], self.entry, self.handoff["job"])
            else:
                self.closed()
        except Exception:
            # A note that can't be written must never get in the way of the work.
            pass
        designing.later(job.BEAT, self.beat)

    def alive(self):
        """Between two slow steps of a save: `beat` waits until it is sent."""
        if designing.saved_at(self.app, self.path) is not None:
            designing.still_open(self.handoff["work"], self.entry, self.handoff["job"])

    def closed(self):
        job.say_closed(self.handoff["work"], self.entry, self.handoff["job"])

    def now(self):
        try:
            info = os.stat(self.path)
            return info.st_mtime_ns, info.st_size
        except OSError:
            return None

    def look(self):
        stamp = self.now()
        if stamp is not None and stamp != self.stamp:
            self.stamp = stamp
            self.send()
        designing.later(LOOK, self.look)

    def saved_file(self, *details):
        # Designer calls this for every package saved, with (filePath, succeed).
        if any(d is False for d in details):
            return
        path = next((d for d in details if isinstance(d, str)), None)
        if path is not None and not job.same_file(path, self.path):
            # Another package the person has open; it is none of Studio's business.
            return
        self.stamp = self.now()
        designing.later(0, self.send)

    def send(self):
        if self.sending:
            # Computing the maps can let another save in. Send that one next.
            self.again = True
            return
        self.sending = True
        try:
            self.package = designing.saved_at(self.app, self.path) or self.package
            graph = designing.graph_of(self.package, self.wanted)
            count = designing.bring_back(graph, self.folder, self.entry, self.directx, None, self.alive)
            designing.tell(f"Handed {job.name_of(self.entry)} to Studio with the material on "
                           f"{count} part{'s' if count != 1 else ''}. Studio says so if it can't take it.")
        except Exception as error:
            designing.tell(designing.shown(error, SENDING))
        finally:
            self.sending = False
            if self.again:
                self.again = False
                designing.later(0, self.send)


def main():
    try:
        app = designing.designer()
        folder = job.job_folder()
        handoff = job.read_job(folder, job.EDIT)
        session = Session(app, folder, handoff)
        main.session = session  # Designer keeps the script's module; keep this too.
        session.start()
    except Exception as error:
        designing.tell(designing.shown(error, OPENING))


# Designer runs a startup script before its window is ready; start from its loop.
designing.later(0, main)
