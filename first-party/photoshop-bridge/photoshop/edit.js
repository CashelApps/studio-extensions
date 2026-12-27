// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Cashel. See NOTICE-cashel.photoshop-bridge.txt.
//
// Open one Studio picture in Photoshop as a layered working file, and send
// each save of it back. The driver has already loaded cashel_job.js.
//
// Photoshop can't run a script and stay free for the person at the same
// time, so the watching is done by the driver outside Photoshop, which
// calls this script once for each step:
//
// - "open" opens the working file, or makes it from Studio's PNG, and
//   answers "open", its path and any message for the person, a line each;
// - "look" answers "open" or "closed", whether it is still open;
// - "send" writes a flat PNG of what the working file holds for Studio to
//   bring back, and answers "sent".
//
// A step that can't answers "problem" and a message on the next line. It
// never shows a message in Photoshop itself: an alert there would hold the
// driver's call until the person answered it, and macOS gives up on a call
// after two minutes. The driver shows the message instead.

var cashelEdit = (function () {
    var UNSENT = "Your last save had not reached Studio, so it has been sent now.";
    var PREVIOUS = "Your earlier Photoshop file doesn't match the picture Studio has now, so it is kept beside this one, with \"previous\" in its name.";
    var STALE = "This picture changed in Studio since its Photoshop file was opened. Save that file under another name "
        + "if you want to keep it, close it, then choose Edit in Photoshop again.";
    var FAILED = "Studio could not open this picture in Photoshop. Check the PNG and your local work folder.";
    var NOT_SENT = "Photoshop saved your work, but Studio could not receive the PNG. Save again to try again.";

    // One line of an answer.
    function line(message) {
        return String(message).replace(/\s+/g, " ");
    }

    function where(folder) {
        var job = cashel.readJob(folder, cashel.EDIT, "one");
        var entry = job.objects[0];
        return {
            job: job,
            entry: entry,
            path: cashel.join(job.work, entry.asset + ".psd"),
            note: cashel.join(job.work, entry.asset + ".studio.json")
        };
    }

    // The Photoshop file matches Studio's picture: it was made from it, or
    // Studio took its last save.
    function stillOurs(at) {
        if (!new File(at.path).exists || !at.entry.content) {
            return false;
        }
        try {
            return cashel.readJson(at.note, 4096).content === at.entry.content;
        } catch (none) {
            return false;
        }
    }

    // Whether the Photoshop file holds a save that never reached Studio.
    // Studio writes the note again each time it takes a save, so a working
    // file newer than the note was saved after that, such as just before
    // Photoshop quit.
    function unsent(at) {
        var saved = cashel.modified(at.path);
        var noted = cashel.modified(at.note);
        return saved !== null && noted !== null && saved > noted;
    }

    function psdOptions() {
        var options = new PhotoshopSaveOptions();
        options.layers = true;
        options.alphaChannels = true;
        options.embedColorProfile = true;
        return options;
    }

    // Start a fresh working file from Studio's PNG, keeping any older one.
    function bringIn(folder, at, told) {
        var previous = null;
        if (new File(at.path).exists) {
            previous = at.entry.asset + "-previous-" + at.job.job + ".psd";
            cashel.require(!cashel.exists(cashel.join(at.job.work, previous)));
            cashel.require(cashel.file(at.path).rename(previous), "Photoshop could not keep your previous file.");
            told.push(PREVIOUS);
        }
        var doc = null;
        try {
            doc = cashel.openPicture(folder, at.entry);
            doc.saveAs(cashel.file(at.path), psdOptions(), false, Extension.LOWERCASE);
            cashel.require(new File(at.path).exists, "Photoshop could not save the working file.");
        } catch (error) {
            // Nothing took the older file's place, so it goes back there.
            if (previous !== null && !new File(at.path).exists) {
                cashel.file(cashel.join(at.job.work, previous)).rename(at.entry.asset + ".psd");
            }
            throw error;
        }
        cashel.writeText(at.note, cashel.writeJson({ content: at.entry.content || null }));
        return doc;
    }

    // Write a flat PNG of what the working file holds now, not what the
    // window shows later.
    function sendSaved(folder, at) {
        var doc = cashel.openAt(at.path);
        if (doc !== null && doc.saved) {
            cashel.exportPng(doc, folder, at.entry);
            return;
        }
        // Unsaved changes since, or closed: open a copy of the saved file,
        // so the person's window is left as it is.
        var copyPath = cashel.join(folder, "sending.psd");
        var copy = cashel.file(copyPath);
        if (copy.exists) {
            copy.remove();
        }
        cashel.require(cashel.file(at.path).copy(copyPath), "Photoshop could not read the saved working file.");
        var saved = null;
        try {
            saved = app.open(cashel.file(copyPath));
            cashel.require(saved, "Photoshop could not read the saved working file.");
            cashel.exportPng(saved, folder, at.entry);
        } finally {
            if (saved !== null) {
                cashel.close(saved);
            }
            if (doc !== null && cashel.alive(doc)) {
                app.activeDocument = doc;
            }
            cashel.file(copyPath).remove();
        }
    }

    function open(folder) {
        var at = where(folder);
        return cashel.quietly(function () {
            var late = false;
            var told = [];
            var doc = cashel.openAt(at.path);
            if (doc !== null) {
                cashel.require(stillOurs(at), STALE);
                late = unsent(at);
            } else if (stillOurs(at)) {
                doc = app.open(cashel.file(at.path));
                cashel.require(doc, "Photoshop could not open the working file.");
                late = unsent(at);
            } else {
                doc = bringIn(folder, at, told);
            }
            app.activeDocument = doc;
            if (late) {
                try {
                    sendSaved(folder, at);
                    told.push(UNSENT);
                } catch (error) {
                    told.push(cashel.isProblem(error) ? error.message : NOT_SENT);
                }
            }
            return "open\n" + at.path + (told.length ? "\n" + line(told.join(" ")) : "");
        });
    }

    function step(args) {
        var folder;
        try {
            folder = cashel.jobFolder(args[2]);
        } catch (lost) {
            return "problem\n" + FAILED;
        }
        var which = args[3];
        try {
            cashel.checkVersion();
            if (which === "open") {
                return open(folder);
            }
            var at = where(folder);
            if (which === "look") {
                return cashel.openAt(at.path) !== null ? "open" : "closed";
            }
            cashel.require(which === "send");
            // The person may be painting in another picture by now.
            var front = cashel.activeNow();
            try {
                cashel.quietly(function () {
                    sendSaved(folder, at);
                });
            } finally {
                cashel.makeActive(front);
            }
            return "sent";
        } catch (error) {
            return "problem\n" + line(cashel.isProblem(error) ? error.message : (which === "send" ? NOT_SENT : FAILED));
        }
    }

    return { step: step };
}());

cashelEdit.step(cashelArguments);
