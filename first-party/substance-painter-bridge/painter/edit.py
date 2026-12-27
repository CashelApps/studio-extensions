# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-painter-bridge.txt.
"""Paint a Studio model in Painter. Each save of its project brings the maps back.

One Painter project is kept per model in the plugin's work folder. It is
opened again while it still fits the model; a model whose shape changed
in Studio gets a new project, and the old one is kept beside it.
"""

import os
import sys

# Keep the plugin folder unchanged when Painter imports the helpers.
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_glb as glb  # noqa: E402
import cashel_job as job  # noqa: E402
import cashel_painter as painting  # noqa: E402

# A new project's first save is the plugin's own, not the person's: the
# maps Painter would export then are blank, and must not reach the game. It
# is the first save Painter reports; this long after it, a save that was
# never reported can't be taken for the person's.
SETTLE = 60.0
SIZE = 2048


class Session:
    def __init__(self, sp, folder, handoff):
        self.sp, self.folder, self.handoff = sp, folder, handoff
        self.entry = handoff["objects"][0]
        self.work = handoff["work"]
        self.path = job.checked(os.path.join(self.work, self.entry["asset"] + ".spp"))
        self.ours = False
        self.watching = False

    def start(self):
        mesh = os.path.join(self.folder, self.entry["file"])
        shape = glb.shape(job.read_bytes(mesh))
        if os.path.isfile(self.path) and job.fits(self.work, self.entry, shape):
            self.sp.project.open(self.path)
            painting.when_ready(self.sp, self.watch)
            return
        if job.keep_previous(self.path, self.handoff["job"]):
            painting.tell(self.sp, "The model's shape changed in Studio, so it has a new Painter "
                                   "project. Your previous project is beside it in the work folder.")
        painting.create(self.sp, mesh, SIZE)
        painting.when_ready(self.sp, lambda: self.first_save(shape))

    def first_save(self, shape):
        try:
            self.ours = True
            self.watch()
            self.sp.project.save_as(self.path, self.sp.project.ProjectSaveMode.Full)
            job.require(job.same_file(self.sp.project.file_path(), self.path),
                        "Painter could not save the working project.")
            job.keep_notes(self.work, self.entry, shape)
        except Exception as error:
            self.problem(error)
            return
        finally:
            painting.later(SETTLE, self.settled)

    def settled(self):
        self.ours = False

    def watch(self):
        if self.watching:
            return
        self.watching = True
        # A strong link keeps this session alive while Painter is open.
        self.sp.event.DISPATCHER.connect_strong(self.sp.event.ProjectSaved, self.saved)

    def saved(self, _event):
        if self.ours:
            self.ours = False
            return
        try:
            if not job.same_file(self.sp.project.file_path(), self.path):
                painting.tell(self.sp, "This copy is separate. Save the original linked Painter "
                                       "project to update Studio.")
                return
            _, count = painting.bring_back(self.sp, self.folder, self.entry)
            painting.tell(self.sp, f"Sent {job.name_of(self.entry)} to Studio with the maps of "
                                   f"{count} material{'s' if count != 1 else ''}.")
        except Exception as error:
            self.problem(error, "Painter saved your work, but Studio could not receive the model. "
                                "Check the link and save again.")

    def problem(self, error, otherwise="Studio could not open this model in Painter. "
                                       "Check the GLB and your local work folder."):
        painting.tell(self.sp, str(error) if isinstance(error, (job.Problem, glb.GlbProblem))
                      else otherwise)


def main():
    sp = None
    try:
        sp = painting.painter()
        folder = job.job_folder()
        handoff = job.read_job(folder, job.EDIT)
        session = Session(sp, folder, handoff)
        main.session = session  # Painter keeps the script's module; keep this too.
        session.start()
    except Exception as error:
        message = (str(error) if isinstance(error, (job.Problem, glb.GlbProblem))
                   else "Studio could not open this model in Painter. Check the GLB and your local work folder.")
        # Shown in Painter's window, even when its modules didn't load.
        painting.tell(sp, message)


main()
