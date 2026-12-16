# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Cashel. See NOTICE-cashel.gimp-bridge.txt.
"""Run one of GIMP's filters on one picture in a hidden GIMP."""

import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import cashel_job as job  # noqa: E402

# Each filter's amount: the least, the most, the usual one and whether it is
# a whole number. None for a filter that takes no amount.
AMOUNTS = {
    "blur": (0.5, 100, 2, False),
    "sharpen": (0.1, 10, 0.5, False),
    "pixelate": (2, 256, 4, True),
    "brightness": (-100, 100, 20, False),
    "contrast": (-100, 100, 20, False),
    "saturation": (-100, 100, 30, False),
    "hue": (-180, 180, 30, False),
    "colorize": (0, 360, 200, False),
    "posterize": (2, 64, 8, True),
    "grayscale": None,
    "invert": None,
    "auto_levels": None,
}
DONE = {
    "blur": "blurred by {amount:g} pixels",
    "sharpen": "sharpened by {amount:g}",
    "pixelate": "made into {amount:g}-pixel blocks",
    "brightness": "brightness changed by {amount:g}",
    "contrast": "contrast changed by {amount:g}",
    "saturation": "saturation changed by {amount:g}",
    "hue": "hue turned by {amount:g} degrees",
    "colorize": "tinted with hue {amount:g}",
    "posterize": "cut to {amount:g} levels for each colour",
    "grayscale": "made grey",
    "invert": "colours inverted",
    "auto_levels": "levels stretched",
}


def amount_of(name, arguments):
    limits = AMOUNTS[name]
    if limits is None:
        job.require(not job.given(arguments, "amount"), f"The {name} filter takes no amount. Leave it out.")
        return 0
    least, most, usual, whole = limits
    if whole:
        return job.whole(arguments, "amount", usual, least, most)
    return job.number(arguments, "amount", usual, least, most)


def gegl(Gimp, layer, operation, title, settings):
    """Apply a GEGL operation to the layer for good, as one filter."""
    effect = Gimp.DrawableFilter.new(layer, operation, title)
    config = effect.get_config()
    for key, value in settings.items():
        config.set_property(key, value)
    effect.update()
    layer.merge_filter(effect)


def apply(Gimp, layer, name, amount):
    if name == "blur":
        gegl(Gimp, layer, "gegl:gaussian-blur", "Blur",
             {"std-dev-x": float(amount), "std-dev-y": float(amount)})
    elif name == "sharpen":
        gegl(Gimp, layer, "gegl:unsharp-mask", "Sharpen", {"std-dev": 3.0, "scale": float(amount)})
    elif name == "pixelate":
        gegl(Gimp, layer, "gegl:pixelize", "Pixelate", {"size-x": int(amount), "size-y": int(amount)})
    elif name == "brightness":
        layer.brightness_contrast(amount / 100, 0.0)
    elif name == "contrast":
        layer.brightness_contrast(0.0, amount / 100)
    elif name == "saturation":
        layer.hue_saturation(Gimp.HueRange.ALL, 0.0, 0.0, float(amount), 0.0)
    elif name == "hue":
        layer.hue_saturation(Gimp.HueRange.ALL, float(amount), 0.0, 0.0, 0.0)
    elif name == "colorize":
        layer.colorize_hsl(float(amount), 50.0, 0.0)
    elif name == "posterize":
        layer.posterize(int(amount))
    elif name == "grayscale":
        layer.desaturate(Gimp.DesaturateMode.LUMINANCE)
    elif name == "invert":
        layer.invert(False)
    elif name == "auto_levels":
        layer.levels_stretch()


def run_filter(Gimp, _Gegl, image, arguments):
    name = arguments.get("filter")
    job.require(name in AMOUNTS, "Choose a filter from: " + ", ".join(AMOUNTS) + ".")
    amount = amount_of(name, arguments)
    job.as_rgb(Gimp, image)
    apply(Gimp, job.only_layer(image), name, amount)
    return DONE[name].format(amount=amount) + ".", True


if __name__ == "__main__":
    job.run(globals().get("CASHEL_JOB"), "filter_picture", run_filter,
            "GIMP could not run this filter. Check the PNG and your local work folder.")
