// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Cashel. See NOTICE-cashel.photoshop-bridge.txt.
//
// Play one of the person's own Photoshop actions on a picture, or a set,
// in the background. The driver has already loaded cashel_job.js.

var cashelAction = (function () {
    // Documents open now, so any the action opens can be closed after. Each
    // is told apart by its id, never by the object Photoshop hands out.
    function openDocuments() {
        var list = [];
        for (var i = 0; i < app.documents.length; i += 1) {
            list.push(app.documents[i]);
        }
        return list;
    }

    function among(list, doc) {
        for (var i = 0; i < list.length; i += 1) {
            if (cashel.same(list[i], doc)) {
                return true;
            }
        }
        return false;
    }

    // The person's own open documents, of `list`, with changes that aren't
    // saved. An action can step to any open document or close one, with
    // Photoshop's questions off, so what isn't saved could be lost.
    function unsaved(list, doc) {
        var names = [];
        for (var i = 0; i < list.length; i += 1) {
            if (!cashel.same(list[i], doc) && cashel.alive(list[i]) && list[i].saved === false) {
                names.push("\"" + String(list[i].name).replace(/[\x00-\x1f\x7f"]/g, " ").substr(0, 80) + "\"");
            }
        }
        return names.slice(0, 5).join(", ") + (names.length > 5 ? " and " + (names.length - 5) + " more" : "");
    }

    function play(doc, args) {
        var action = cashel.text(args, "action", 255);
        var set = cashel.given(args, "set") ? cashel.text(args, "set", 255) : "Default Actions";
        var before = cashel.sizeOf(doc);
        var open = openDocuments();
        var waiting = unsaved(open, doc);
        cashel.require(!waiting, "Changes in " + waiting + " aren't saved in Photoshop, and an action can change or "
                       + "close any open picture. Save or close it there, then play the action again.");
        app.activeDocument = doc;
        var failed = "";
        try {
            app.doAction(action, set);
        } catch (error) {
            failed = "Photoshop could not play the action \"" + action + "\" in the set \"" + set
                     + "\". Check both names in Photoshop's Actions panel, and that the action needs no picture "
                     + "it can't find.";
        }
        // Close any document the action opened, such as a duplicate: only the
        // picture Studio sent comes back.
        var extra = 0;
        var now = openDocuments();
        for (var i = 0; i < now.length; i += 1) {
            if (!cashel.same(now[i], doc) && !among(open, now[i])) {
                cashel.close(now[i]);
                extra += 1;
            }
        }
        if (!failed && !cashel.alive(doc)) {
            failed = "the action \"" + action + "\" closed the picture, so nothing came back.";
        }
        // Said before anything else is played: the next look at what isn't
        // saved couldn't tell that the action did it.
        var changed = unsaved(open, doc);
        if (changed) {
            failed = (failed || "the action \"" + action + "\" didn't keep to its own picture, so nothing came back.")
                     + " It changed " + changed + ", open in Photoshop. Undo that there before you save, then close "
                     + "what you have open or pick another action.";
        }
        cashel.require(!failed, failed);
        var after = cashel.sizeOf(doc);
        var words = "played \"" + action + "\" from \"" + set + "\"";
        if (after.width !== before.width || after.height !== before.height) {
            words += ", " + before.width + " by " + before.height + " pixels to " + after.width + " by " + after.height;
        }
        if (extra) {
            words += ", and closed " + extra + " other picture" + (extra === 1 ? "" : "s") + " it opened";
        }
        words += ".";
        var gone = 0;
        for (var j = 0; j < open.length; j += 1) {
            if (!cashel.alive(open[j])) {
                gone += 1;
            }
        }
        if (gone) {
            words += " The action also closed " + gone + " picture" + (gone === 1 ? "" : "s") + " you had open.";
        }
        return { says: words, changed: true };
    }

    return { play: play };
}());

cashel.run(cashelArguments, "run_action", "many", cashelAction.play,
           "Photoshop could not play this action. Check the PNG and your local work folder.");
