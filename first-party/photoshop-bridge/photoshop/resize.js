// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Cashel. See NOTICE-cashel.photoshop-bridge.txt.
//
// Resize one picture, or a set, in Photoshop in the background and report
// each measured size. The driver has already loaded cashel_job.js.

var cashelResize = (function () {
    var METHODS = ["automatic", "bicubic", "smoother", "sharper", "bilinear", "nearest", "preserve_details"];

    // The new size from a percent, or from a width, a height or both. With
    // neither, as from the button, the picture is made half its size.
    function target(width, height, args) {
        var sides = cashel.given(args, "width") || cashel.given(args, "height");
        var percent = cashel.given(args, "percent") ? cashel.number(args, "percent", 50, 1, 1000) : 50;
        // A percent left at its default of 50 counts as not given, so a size wins.
        cashel.require(!(sides && percent !== 50),
                       "Give a percent, or a width, a height or both, but not a percent and a size.");
        if (!sides) {
            return [Math.max(1, Math.round(width * percent / 100)), Math.max(1, Math.round(height * percent / 100))];
        }
        var keep = cashel.flag(args, "keep_shape", true);
        var newWidth = cashel.given(args, "width") ? cashel.whole(args, "width", 0, 1, cashel.MOST_SIDE) : 0;
        var newHeight = cashel.given(args, "height") ? cashel.whole(args, "height", 0, 1, cashel.MOST_SIDE) : 0;
        if (!keep) {
            cashel.require(newWidth && newHeight, "Give both a width and a height, or keep the shape.");
            return [newWidth, newHeight];
        }
        // Fit inside the size given, keeping the picture's shape.
        var scale = Infinity;
        if (newWidth) {
            scale = Math.min(scale, newWidth / width);
        }
        if (newHeight) {
            scale = Math.min(scale, newHeight / height);
        }
        return [Math.max(1, Math.round(width * scale)), Math.max(1, Math.round(height * scale))];
    }

    function resample(method) {
        if (method === "bicubic") {
            return ResampleMethod.BICUBIC;
        }
        if (method === "smoother") {
            return ResampleMethod.BICUBICSMOOTHER;
        }
        if (method === "sharper") {
            return ResampleMethod.BICUBICSHARPER;
        }
        if (method === "bilinear") {
            return ResampleMethod.BILINEAR;
        }
        if (method === "nearest") {
            return ResampleMethod.NEARESTNEIGHBOR;
        }
        if (method === "preserve_details") {
            return ResampleMethod.PRESERVEDETAILS;
        }
        return ResampleMethod.BICUBICAUTOMATIC;
    }

    function resize(doc, args) {
        var size = cashel.sizeOf(doc);
        var method = cashel.choice(args, "method", "automatic", METHODS);
        var next = target(size.width, size.height, args);
        cashel.require(next[0] <= cashel.MOST_SIDE && next[1] <= cashel.MOST_SIDE
                       && next[0] * next[1] <= cashel.MOST_PIXELS,
                       next[0] + " by " + next[1] + " pixels is too big for Studio. "
                       + "Keep each side to 32,767 pixels and the whole to 67,108,864.");
        if (next[0] === size.width && next[1] === size.height) {
            return { says: "already " + size.width + " by " + size.height + " pixels. No change.", changed: false };
        }
        doc.resizeImage(new UnitValue(next[0], "px"), new UnitValue(next[1], "px"), doc.resolution, resample(method));
        var now = cashel.sizeOf(doc);
        cashel.require(now.width === next[0] && now.height === next[1], "Photoshop did not finish resizing the picture.");
        return { says: size.width + " by " + size.height + " pixels to " + now.width + " by " + now.height + ".", changed: true };
    }

    return { target: target, resize: resize };
}());

cashel.run(cashelArguments, "resize_pictures", "many", cashelResize.resize,
           "Photoshop could not resize this picture. Check the PNG and your local work folder.");
