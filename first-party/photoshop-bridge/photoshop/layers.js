// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Cashel. See NOTICE-cashel.photoshop-bridge.txt.
//
// Export layers of a picture's Photoshop file, the one Edit in Photoshop
// keeps, as separate sprites: each named layer, or layer group, fills one
// of the pictures the assistant made for it first. The driver has already
// loaded cashel_job.js.

var cashelLayers = (function () {
    // The layers and groups at the top of `doc`, by name, letter case aside.
    function named(doc, name) {
        var found = [];
        for (var i = 0; i < doc.layers.length; i += 1) {
            if (cashel.lower(doc.layers[i].name) === cashel.lower(name)) {
                found.push(doc.layers[i]);
            }
        }
        cashel.require(found.length > 0, "the Photoshop file has no top layer or group named \"" + name
                       + "\". Name one that sits at the top of the Layers panel, not inside a group.");
        cashel.require(found.length === 1, "the Photoshop file has " + found.length + " top layers named \"" + name
                       + "\". Rename them in Photoshop so each name is used once.");
        return found[0];
    }

    // Show only `layer` among the top layers of `doc`.
    function only(doc, layer) {
        for (var i = 0; i < doc.layers.length; i += 1) {
            doc.layers[i].visible = cashel.same(doc.layers[i], layer);
        }
    }

    function exportLayers(args) {
        var folder;
        try {
            folder = cashel.jobFolder(args[2]);
        } catch (lost) {
            return "problem";
        }
        var opened = null;
        var working = null;
        var before = cashel.activeNow();
        try {
            cashel.checkVersion();
            var job = cashel.readJob(folder, "export_layers", "many");
            var a = job.arguments;
            cashel.require(cashel.plain(a.asset), "Name the picture whose Photoshop file holds the layers, as asset.");
            var source = cashel.entryFor(job, a.asset);
            cashel.require(source !== null);
            var into = a.assets;
            cashel.require(into instanceof Array && into.length > 0,
                           "Name the pictures to fill, as assets: make each first as a copy of the picture.");
            var layers = cashel.texts(a, "layers", 255);
            cashel.require(layers.length === into.length, "Give one layer name for each picture in assets, in the same order.");
            var trim = cashel.flag(a, "trim", false);
            var targets = [];
            var taken = {};
            for (var i = 0; i < into.length; i += 1) {
                cashel.require(into[i] !== a.asset, "A layer can't fill the picture that holds the layers. Make a copy for it first.");
                cashel.require(!(cashel.plain(into[i]) && taken["a:" + into[i]]),
                               "Name each picture in assets once: each takes one layer.");
                taken["a:" + into[i]] = true;
                var entry = cashel.entryFor(job, into[i]);
                cashel.require(entry !== null);
                targets.push(entry);
            }
            var path = cashel.join(job.work, source.asset + ".psd");
            var note = cashel.join(job.work, source.asset + ".studio.json");
            var kept = null;
            try {
                kept = cashel.readJson(note, 4096).content;
            } catch (none) {
                kept = null;
            }
            cashel.require(cashel.exists(path) && source.content && kept === source.content,
                           "Studio has no Photoshop file for " + cashel.nameOf(source) + " that matches it. "
                           + "Open it with Edit in Photoshop, build the layers, save, then try again.");
            // A save Studio never took, such as one just before Photoshop quit,
            // would export layers that don't match the picture in Studio.
            var saved = cashel.modified(path);
            var noted = cashel.modified(note);
            cashel.require(saved === null || noted === null || saved <= noted,
                           "The Photoshop file for " + cashel.nameOf(source) + " has a save Studio has not received. "
                           + "Choose Edit in Photoshop on it once so the save is sent, then try again.");
            var lines = cashel.quietly(function () {
                var doc = cashel.openAt(path);
                if (doc === null) {
                    doc = app.open(cashel.file(path));
                    opened = doc;
                } else {
                    cashel.require(doc.saved, "Save " + cashel.nameOf(source)
                                   + " in Photoshop first, so the layers match what Studio has.");
                }
                // Work on a copy, so the person's file is never changed.
                working = doc.duplicate("Studio layers", false);
                var found = [];
                for (var n = 0; n < layers.length; n += 1) {
                    found.push(named(working, layers[n]));
                }
                var out = [];
                for (var m = 0; m < targets.length; m += 1) {
                    only(working, found[m]);
                    var written;
                    if (trim) {
                        var cut = working.duplicate("Studio sprite", true);
                        try {
                            cut.trim(TrimType.TRANSPARENT, true, true, true, true);
                            written = cashel.exportPng(cut, folder, targets[m]);
                        } finally {
                            cashel.close(cut);
                        }
                    } else {
                        written = cashel.exportPng(working, folder, targets[m]);
                    }
                    out.push(cashel.nameOf(targets[m]) + " from \"" + found[m].name + "\" ("
                             + written.width + " by " + written.height + " pixels)");
                }
                return out;
            });
            cashel.say(folder, "Exported " + lines.length + " layer" + (lines.length === 1 ? "" : "s") + ": "
                       + lines.join(", ") + ".");
            return "done";
        } catch (error) {
            cashel.say(folder, null, cashel.isProblem(error) ? error.message
                       : "Photoshop could not export these layers. Check the Photoshop file and your local work folder.");
            return "problem";
        } finally {
            if (working !== null) {
                cashel.close(working);
            }
            if (opened !== null) {
                cashel.close(opened);
            }
            cashel.makeActive(before);
        }
    }

    return { exportLayers: exportLayers };
}());

cashelLayers.exportLayers(cashelArguments);
