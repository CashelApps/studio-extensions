// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Cashel. See NOTICE-cashel.photoshop-bridge.txt.
//
// Make a picture tile without seams, in Photoshop in the background. The
// driver has already loaded cashel_job.js.
//
// It works one direction at a time. A copy of the picture is wrapped round
// by half its width (Filter > Other > Offset), so the copy's left and right
// edges are the middle of the picture, which already joins up, and its seam
// is in its own middle. A soft band down the middle of the copy is cleared,
// so the untouched picture shows there and the copy shows at the edges. The
// result tiles across. The same is then done from top to bottom on that
// result, which keeps it tiling across, since every step is the same at
// every height.

var cashelTile = (function () {
    // How wide the blend may be at most, as a part of the side: the soft
    // band must clear the copy's seam fully and leave its edges untouched.
    var MOST_PART = 0.2;
    // The narrowest band, in pixels on each side of the seam, which still
    // clears the seam fully with the softest edge.
    var LEAST_BAND = 3;
    // The smallest side that keeps the soft band off the picture's edges.
    var LEAST_SIDE = 16;

    // How far the band reaches on each side of the copy's seam.
    function band(side, blend) {
        return Math.max(LEAST_BAND, Math.round(side * MOST_PART * blend / 100));
    }

    // How soft the band's edges are: a quarter of its reach, so the middle
    // half of the band stays fully cleared over the seam.
    function softness(width) {
        return Math.max(1, Math.floor(width / 4));
    }

    // One direction: `across` true wraps left to right.
    function pass(doc, layer, across, blend) {
        var size = cashel.sizeOf(doc);
        var side = across ? size.width : size.height;
        var half = Math.floor(side / 2);
        var width = band(side, blend);
        var feather = softness(width);
        var copy = layer.duplicate();
        copy.applyOffset(across ? half : 0, across ? 0 : half, OffsetUndefinedAreas.WRAPAROUND);
        // The band runs the full length of the picture and past it, so the
        // feather fades only across the band, never at its ends. Photoshop
        // fades a selection where it meets the canvas edge, so the canvas is
        // made larger for the clear and cut back after.
        var room = feather * 4;
        var grown = across ? [size.width, size.height + room * 2] : [size.width + room * 2, size.height];
        doc.resizeCanvas(new UnitValue(grown[0], "px"), new UnitValue(grown[1], "px"), AnchorPosition.MIDDLECENTER);
        var from = half - width;
        var to = half + width;
        var region = across
            ? [[from, 0], [to, 0], [to, grown[1]], [from, grown[1]]]
            : [[0, from], [grown[0], from], [grown[0], to], [0, to]];
        doc.activeLayer = copy;
        doc.selection.select(region);
        doc.selection.feather(feather);
        doc.selection.clear();
        doc.selection.deselect();
        doc.resizeCanvas(new UnitValue(size.width, "px"), new UnitValue(size.height, "px"), AnchorPosition.MIDDLECENTER);
        return copy.merge();
    }

    function tile(doc, args) {
        var blend = cashel.number(args, "blend", 75, 10, 100);
        var direction = cashel.choice(args, "direction", "both", ["both", "across", "down"]);
        var size = cashel.sizeOf(doc);
        cashel.require(size.width >= LEAST_SIDE && size.height >= LEAST_SIDE,
                       "the picture must be at least " + LEAST_SIDE + " by " + LEAST_SIDE + " pixels to tile.");
        var layer = doc.layers[0];
        if (direction !== "down") {
            layer = pass(doc, layer, true, blend);
        }
        if (direction !== "across") {
            layer = pass(doc, layer, false, blend);
        }
        var now = cashel.sizeOf(doc);
        cashel.require(now.width === size.width && now.height === size.height,
                       "Photoshop did not keep the picture's size while tiling it.");
        var words = direction === "both" ? "now tiles across and down" : (direction === "across" ? "now tiles across" : "now tiles down");
        return { says: words + ", blended over " + blend + "% of the widest band.", changed: true };
    }

    return { band: band, softness: softness, tile: tile };
}());

cashel.run(cashelArguments, "make_tileable", "many", cashelTile.tile,
           "Photoshop could not make this picture tile. Check the PNG and your local work folder.");
