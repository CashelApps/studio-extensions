# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.substance-painter-bridge.txt.
"""Texture a Studio model in Painter in one go, then bring its maps back.

Painter opens with a new project on the model, bakes the maps that smart
materials read (ambient occlusion, curvature and the rest), lays one
smart material or one plain fill on every texture set, exports, and
closes. The project is kept, so Paint in Substance Painter carries on from it.
"""

import os
import sys

# Keep the plugin folder unchanged when Painter imports the helpers.
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_glb as glb  # noqa: E402
import cashel_job as job  # noqa: E402
import cashel_painter as painting  # noqa: E402

TOOL = "texture_model"
SIZES = (256, 512, 1024, 2048, 4096)
# The maps Painter's smart materials read, by the names of its MeshMapUsage.
BAKED = ("AO", "Curvature", "WorldSpaceNormal", "Position", "Thickness")
FAILED = "Painter could not texture this model. Check the GLB and try again."
# How long a smart material is looked for while Painter reads its shelves.
LOOKING, LOOK_EVERY = 30, 2


class Run:
    def __init__(self, sp, folder, handoff):
        self.sp, self.folder, self.handoff = sp, folder, handoff
        self.entry = handoff["objects"][0]
        self.work = handoff["work"]
        arguments = handoff["arguments"]
        self.colour = job.colour(arguments, "base_colour", "#9A9A9A")
        self.roughness = job.number(arguments, "roughness", 0.5, 0, 1)
        self.metallic = job.number(arguments, "metallic", 0, 0, 1)
        self.smart = job.words(arguments, "smart_material")
        self.bake = job.switch(arguments, "bake", True)
        self.size = job.choice(arguments, "size", 2048, SIZES)
        self.waiting = []
        self.material = None
        self.looked = 0

    def start(self):
        self.check_closed()
        mesh = os.path.join(self.folder, self.entry["file"])
        self.shape = glb.shape(job.read_bytes(mesh))
        # A name several materials hold is said before anything is baked;
        # one not found yet is looked for again once the maps are baked.
        self.material = self.find_smart() if self.smart else None
        painting.create(self.sp, mesh, self.size)
        painting.when_ready(self.sp, lambda: self.step(self.bake_next))

    def check_closed(self):
        """The person may have this model's project open: never swap it under them."""
        job.require(not job.open_elsewhere(self.work, self.entry, self.handoff["job"]), job.STILL_OPEN)

    def step(self, then, *values):
        """Run the next step from Painter's loop, and end the job on any problem."""
        try:
            then(*values)
        except Exception as error:
            self.finish(problem=str(error) if isinstance(error, (job.Problem, glb.GlbProblem)) else FAILED)

    def find_smart(self):
        """The smart material whose name the assistant gave, from Painter's shelf.

        None while nothing matches, which may only mean that Painter is
        still reading its shelves as it starts: `look` asks again.
        """
        wanted = self.smart.casefold()
        usage = getattr(self.sp.resource.Usage, "SMART_MATERIAL", None)
        near = []
        for item in self.sp.resource.search(f"u:smartmaterial {self.smart}"):
            try:
                if usage is not None and usage not in list(item.usages()):
                    continue
            except (RuntimeError, ValueError):
                continue
            name = str(item.gui_name())
            if name.casefold() == wanted:
                return item.identifier()
            if wanted in name.casefold():
                near.append(item)
        names = sorted({str(item.gui_name()) for item in near})
        if not near:
            return None
        job.require(len(near) == 1, f"More than one of Painter's smart materials holds {self.smart}: "
                                    + ", ".join(names[:12]) + (", and more" if len(names) > 12 else "")
                                    + ". Give one of these names in full.")
        return near[0].identifier()

    def bake_next(self):
        if not self.bake:
            self.paint()
            return
        if not self.waiting:
            self.waiting = painting.texture_sets(self.sp)
            job.require(self.waiting, "The Painter project has no texture sets.")
            self.baking = list(self.waiting)
        if not self.baking:
            self.paint()
            return
        texture_set = self.baking.pop(0)
        parameters = self.sp.baking.BakingParameters.from_texture_set(texture_set)
        usages = self.sp.textureset.MeshMapUsage
        parameters.set_enabled_bakers([getattr(usages, name) for name in BAKED if hasattr(usages, name)])
        painting.once(self.sp, self.sp.event.BakingProcessEnded,
                      lambda event: self.step(self.baked, event))
        self.sp.baking.bake_async(texture_set)

    def baked(self, event):
        status = getattr(event, "status", None)
        status = getattr(status, "name", str(status))
        job.require(status in ("Success", "Succeeded", "Completed"),
                    "Painter could not bake the model's maps. Try again with bake set to false.")
        painting.later(0, lambda: self.step(self.bake_next))

    def look(self):
        """Find the smart material, asking again for up to LOOKING seconds."""
        self.material = self.find_smart()
        if self.material is not None:
            self.paint()
            return
        self.looked += 1
        job.require(self.looked * LOOK_EVERY < LOOKING,
                    f"Painter has no smart material whose name holds {self.smart}. "
                    "Give the name as Painter's shelf shows it.")
        painting.later(LOOK_EVERY, lambda: self.step(self.look))

    def paint(self):
        if self.smart and self.material is None:
            self.look()
            return
        channels = self.sp.textureset.ChannelType
        Color = self.sp.colormanagement.Color
        for texture_set in painting.texture_sets(self.sp):
            stack = texture_set.get_stack()
            position = self.sp.layerstack.InsertPosition.from_textureset_stack(stack)
            if self.material is not None:
                layer = self.sp.layerstack.insert_smart_material(position, self.material)
                layer.set_name(self.smart)
                continue
            layer = self.sp.layerstack.insert_fill(position)
            layer.set_name("Studio fill")
            wanted = {channels.BaseColor: Color(*self.colour),
                      channels.Roughness: Color(self.roughness, self.roughness, self.roughness),
                      channels.Metallic: Color(self.metallic, self.metallic, self.metallic)}
            present = {kind: value for kind, value in wanted.items() if stack.has_channel(kind)}
            job.require(channels.BaseColor in present,
                        "The Painter project has no Base Color channel to fill.")
            layer.active_channels = set(present)
            for kind, value in present.items():
                layer.set_source(kind, value)
        painting.later(0, lambda: self.step(self.export))

    def export(self):
        data, count = painting.export_maps(self.sp, self.folder, self.entry)
        path = job.checked(os.path.join(self.work, self.entry["asset"] + ".spp"))
        self.check_closed()
        kept = job.keep_previous(path, self.handoff["job"])
        try:
            self.sp.project.save_as(path, self.sp.project.ProjectSaveMode.Full)
            job.require(job.same_file(self.sp.project.file_path(), path),
                        "Painter could not save the working project.")
        except Exception:
            if kept:
                job.put_back(path, self.handoff["job"])
            raise
        job.keep_notes(self.work, self.entry, self.shape)
        # Published last, so a job that fails before here brings nothing back.
        painting.publish_glb(self.folder, self.entry, data)
        what = f"the smart material {self.smart}" if self.material is not None else "a plain fill"
        words = (f"{job.name_of(self.entry)}: textured with {what} at {self.size} pixels on "
                 f"{count} material{'s' if count != 1 else ''}"
                 f"{', with its maps baked' if self.bake else ''}. Paint in Substance Painter carries on from here.")
        if kept:
            words += " The previous Painter project is kept beside it."
        self.finish(says=words)

    def finish(self, says=None, problem=None):
        try:
            job.say(self.folder, says=says, problem=problem)
        finally:
            painting.quit_painter(self.sp)


def main():
    folder, sp = None, None
    try:
        folder = job.job_folder()
        sp = painting.painter()
        handoff = job.read_job(folder, TOOL)
        run = Run(sp, folder, handoff)
        main.run = run  # Keep the run alive between Painter's events.
        run.start()
    except Exception as error:
        message = str(error) if isinstance(error, (job.Problem, glb.GlbProblem)) else FAILED
        try:
            if folder is not None:
                job.say(folder, problem=message)
        finally:
            # Quits through Qt when Painter's modules didn't load. Run by
            # hand, outside a job of Studio's, this is the person's own Painter.
            if folder is not None:
                painting.quit_painter(sp)


main()
