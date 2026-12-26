// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Cashel. See NOTICE-cashel.photoshop-bridge.txt.
//
// Read Studio hand-offs and publish complete PNGs in the assigned folder.
//
// Photoshop runs this file inside its own ExtendScript engine, which the
// plugin's driver (drive.js) asks it to through Photoshop's "do javascript"
// command. It was written from scratch for Photoshop's public scripting
// interface (the Photoshop JavaScript Reference) and copies no code from
// Adobe or from any Photoshop connector. ExtendScript is an old JavaScript
// (ECMAScript 3), with no JSON, Array.indexOf or String.trim, so this file
// uses none of them.

var cashel = (function () {
    var PLUGIN = "cashel.photoshop-bridge";
    var EDIT = "edit_in_photoshop";
    var INVALID = "The picture hand-off is incomplete. Start the tool again from Studio.";
    // The largest picture Studio takes: each side and in all.
    var MOST_SIDE = 32767;
    var MOST_PIXELS = 67108864;
    // The oldest Photoshop the scripts were written for: Photoshop 2021.
    var LEAST_VERSION = 22;
    // A background job starts no more pictures once this many seconds have
    // passed since the driver began, or since the script began when the
    // driver gave no start, so it finishes inside the bridge's own five
    // minutes. A picture already started is not cut short.
    var MOST_SECONDS = 240;
    // The most pictures one call may change.
    var MOST_PICTURES = 32;

    function Problem(message) {
        this.message = message;
    }

    function require(condition, message) {
        if (!condition) {
            throw new Problem(message || INVALID);
        }
    }

    function isProblem(error) {
        return error instanceof Problem;
    }

    // ---------------------------------------------------------------- JSON
    // A small reader and writer, since ExtendScript has no JSON object. The
    // reader never evaluates the text it is given.

    function parseJson(text) {
        var at = 0;
        function fail() {
            throw new Problem(INVALID);
        }
        function space() {
            while (at < text.length) {
                var c = text.charAt(at);
                if (c === " " || c === "\t" || c === "\n" || c === "\r") {
                    at += 1;
                } else {
                    break;
                }
            }
        }
        function word(name, value) {
            if (text.substr(at, name.length) !== name) {
                fail();
            }
            at += name.length;
            return value;
        }
        function string() {
            var out = "";
            at += 1;
            while (at < text.length) {
                var c = text.charAt(at);
                if (c === "\"") {
                    at += 1;
                    return out;
                }
                if (c === "\\") {
                    var e = text.charAt(at + 1);
                    at += 2;
                    if (e === "u") {
                        var hex = text.substr(at, 4);
                        if (!/^[0-9a-fA-F]{4}$/.test(hex)) {
                            fail();
                        }
                        out += String.fromCharCode(parseInt(hex, 16));
                        at += 4;
                    } else if (e === "n") {
                        out += "\n";
                    } else if (e === "t") {
                        out += "\t";
                    } else if (e === "r") {
                        out += "\r";
                    } else if (e === "b") {
                        out += "\b";
                    } else if (e === "f") {
                        out += "\f";
                    } else if (e === "\"" || e === "\\" || e === "/") {
                        out += e;
                    } else {
                        fail();
                    }
                } else if (c.charCodeAt(0) < 32) {
                    fail();
                } else {
                    out += c;
                    at += 1;
                }
            }
            return fail();
        }
        function number() {
            var match = /^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+\-]?[0-9]+)?/.exec(text.substr(at));
            if (!match) {
                fail();
            }
            at += match[0].length;
            return parseFloat(match[0]);
        }
        function value(depth) {
            if (depth > 32) {
                fail();
            }
            space();
            var c = text.charAt(at);
            if (c === "{") {
                var object = {};
                at += 1;
                space();
                if (text.charAt(at) === "}") {
                    at += 1;
                    return object;
                }
                while (true) {
                    space();
                    if (text.charAt(at) !== "\"") {
                        fail();
                    }
                    var key = string();
                    space();
                    if (text.charAt(at) !== ":") {
                        fail();
                    }
                    at += 1;
                    // Keys are kept apart from the object's own methods.
                    object["k:" + key] = value(depth + 1);
                    space();
                    if (text.charAt(at) === ",") {
                        at += 1;
                    } else if (text.charAt(at) === "}") {
                        at += 1;
                        return unprefixed(object);
                    } else {
                        fail();
                    }
                }
            }
            if (c === "[") {
                var list = [];
                at += 1;
                space();
                if (text.charAt(at) === "]") {
                    at += 1;
                    return list;
                }
                while (true) {
                    list.push(value(depth + 1));
                    space();
                    if (text.charAt(at) === ",") {
                        at += 1;
                    } else if (text.charAt(at) === "]") {
                        at += 1;
                        return list;
                    } else {
                        fail();
                    }
                }
            }
            if (c === "\"") {
                return string();
            }
            if (c === "t") {
                return word("true", true);
            }
            if (c === "f") {
                return word("false", false);
            }
            if (c === "n") {
                return word("null", null);
            }
            return number();
        }
        var result = value(0);
        space();
        if (at !== text.length) {
            fail();
        }
        return result;
    }

    // A parsed object, its keys back as written. Keys that would reach an
    // object's own machinery are dropped.
    function unprefixed(object) {
        var out = {};
        for (var name in object) {
            if (own(object, name)) {
                var key = name.substr(2);
                if (key !== "__proto__" && key !== "constructor" && key !== "prototype") {
                    out[key] = object[name];
                }
            }
        }
        return out;
    }

    // Whether `key` is the object's own, even when a key of the job's is
    // named "hasOwnProperty".
    function own(object, key) {
        return Object.prototype.hasOwnProperty.call(object, key);
    }

    function has(object, key) {
        return object !== null && typeof object === "object" && own(object, key);
    }

    function quote(text) {
        var out = "\"";
        for (var i = 0; i < text.length; i += 1) {
            var c = text.charAt(i);
            var code = text.charCodeAt(i);
            if (c === "\"" || c === "\\") {
                out += "\\" + c;
            } else if (code < 32 || code > 126) {
                // Plain ASCII only, so the file reads the same however it is
                // decoded and starts with no byte-order mark.
                out += "\\u" + ("0000" + code.toString(16)).slice(-4);
            } else {
                out += c;
            }
        }
        return out + "\"";
    }

    function writeJson(value) {
        if (value === null) {
            return "null";
        }
        if (typeof value === "string") {
            return quote(value);
        }
        if (typeof value === "number") {
            return isFinite(value) ? String(value) : "null";
        }
        if (typeof value === "boolean") {
            return value ? "true" : "false";
        }
        if (value instanceof Array) {
            var items = [];
            for (var i = 0; i < value.length; i += 1) {
                items.push(writeJson(value[i]));
            }
            return "[" + items.join(",") + "]";
        }
        var parts = [];
        for (var key in value) {
            if (own(value, key)) {
                parts.push(quote(key) + ":" + writeJson(value[key]));
            }
        }
        return "{" + parts.join(",") + "}";
    }

    // --------------------------------------------------------------- files

    function join(folder, name) {
        return folder + "/" + name;
    }

    function base(path) {
        return path.replace(/\/+$/, "").replace(/^.*\//, "");
    }

    function parent(path) {
        return path.replace(/\/+$/, "").replace(/\/[^\/]*$/, "");
    }

    // A file the scripts read or write: never an alias or link, which could
    // lead out of Studio's folders.
    function file(path) {
        var f = new File(path);
        require(!f.alias, INVALID);
        return f;
    }

    function exists(path) {
        return new File(path).exists || new Folder(path).exists;
    }

    // `Folder(path)` without `new` gives a File when the path is a file.
    function isFolder(path) {
        var f = Folder(path);
        return f instanceof Folder && f.exists && !f.alias;
    }

    function readText(path, limit) {
        var f = file(path);
        require(f.exists && f.length <= limit);
        f.encoding = "UTF-8";
        require(f.open("r"));
        try {
            return f.read();
        } finally {
            f.close();
        }
    }

    function readJson(path, limit) {
        var value = parseJson(readText(path, limit));
        require(value !== null && typeof value === "object" && !(value instanceof Array));
        return value;
    }

    // Write a file whole, then move it into place, so Studio never reads
    // half of one.
    function writeText(path, text) {
        // A name with a dot before its ending, which no asset's file has.
        var saving = join(parent(path), "part." + base(path));
        var f = file(saving);
        // The scripts write only ASCII (see quote), so no encoding can add a
        // byte-order mark, which Studio's reader refuses.
        f.encoding = "BINARY";
        f.lineFeed = "Unix";
        require(f.open("w"), "Photoshop could not write to Studio's job folder.");
        try {
            f.write(text);
        } finally {
            f.close();
        }
        publish(saving, path);
    }

    // Move a finished file into place over any older one, in its folder.
    function publish(from, to) {
        var target = file(to);
        if (target.exists) {
            require(target.remove(), "Photoshop could not replace a file in Studio's job folder.");
        }
        require(file(from).rename(base(to)), "Photoshop could not finish a file in Studio's job folder.");
    }

    function stamp(path) {
        var f = new File(path);
        if (!f.exists) {
            return null;
        }
        return f.length + ":" + f.modified.getTime();
    }

    function modified(path) {
        var f = new File(path);
        return f.exists ? f.modified.getTime() : null;
    }

    // ----------------------------------------------------------------- PNG

    // A whole PNG within Studio's size limits. Returns its width and height.
    function checkPng(path) {
        var message = "The PNG is incomplete or damaged.";
        var f = file(path);
        require(f.exists && f.length > 45, message);
        f.encoding = "BINARY";
        require(f.open("r"), message);
        var header;
        try {
            header = f.read(33);
        } finally {
            f.close();
        }
        function byte(n) {
            return header.charCodeAt(n) & 255;
        }
        function word(n) {
            return ((byte(n) * 256 + byte(n + 1)) * 256 + byte(n + 2)) * 256 + byte(n + 3);
        }
        var signature = [137, 80, 78, 71, 13, 10, 26, 10];
        require(header.length === 33, message);
        for (var i = 0; i < 8; i += 1) {
            require(byte(i) === signature[i], message);
        }
        require(header.substr(12, 4) === "IHDR" && word(8) === 13, message);
        var width = word(16);
        var height = word(20);
        require(width > 0 && height > 0 && width <= MOST_SIDE && height <= MOST_SIDE
                && width * height <= MOST_PIXELS,
                "The picture is too big for Studio: keep each side to 32,767 pixels and the whole to 67,108,864.");
        return { width: width, height: height };
    }

    // ----------------------------------------------------------------- job

    function plain(value) {
        return typeof value === "string" && /^[A-Za-z0-9_\-]{1,64}$/.test(value)
            && !/^(con|aux|nul|prn|com[0-9]|lpt[0-9])$/i.test(value);
    }

    // The job folder Studio named. It reaches Photoshop as an argument of
    // the driver's call, never pasted into code Photoshop runs.
    function jobFolder(path) {
        require(typeof path === "string" && path.charAt(0) === "/");
        require(isFolder(path), "Photoshop cannot reach Studio's job folder.");
        require(base(parent(path)) === "jobs" && /^[a-f0-9]{24}$/.test(base(path)));
        return path;
    }

    // Read and check job.json. `kinds` is how many pictures the tool takes:
    // "one" or "many".
    function readJob(folder, tool, kinds) {
        var job = readJson(join(folder, "job.json"), 2 * 1024 * 1024);
        require(job.layout === 1 && job.plugin === PLUGIN && job.job === base(folder) && job.tool === tool);
        require(job.way === (tool === EDIT ? "open" : "job"));
        require(plain(job.game) && job.arguments !== null && typeof job.arguments === "object"
                && !(job.arguments instanceof Array));
        var entries = job.objects;
        require(entries instanceof Array && entries.length > 0,
                "Choose a picture and start this tool again.");
        require(kinds === "many" || entries.length === 1, "Choose exactly one picture and start this tool again.");
        require(entries.length <= MOST_PICTURES, "Choose at most 32 pictures for one call.");
        var root = parent(parent(folder));
        var work = join(join(join(root, "work"), PLUGIN), job.game);
        require(typeof job.work === "string" && new Folder(job.work).fsName === new Folder(work).fsName
                && isFolder(work));
        job.work = work;
        require(isFolder(join(folder, "back")));
        var seen = {};
        for (var i = 0; i < entries.length; i += 1) {
            var entry = entries[i];
            require(entry !== null && typeof entry === "object" && entry.kind === "image",
                    "This tool works only on pictures.");
            require(plain(entry.asset) && !has(seen, entry.asset));
            seen[entry.asset] = true;
            require(entry.link === job.game + "/" + entry.asset);
            require(entry.file === "out/" + entry.asset + ".png" && entry.back === "back/" + entry.asset + ".png");
            require(typeof entry.name === "string");
            require(!has(entry, "content") || entry.content === null || typeof entry.content === "string");
            checkPng(join(folder, entry.file));
        }
        return job;
    }

    function say(folder, says, problem) {
        var said = problem ? { problem: problem } : { says: says };
        writeText(join(folder, "said.json"), writeJson(said));
    }

    function nameOf(entry) {
        var name = entry.name.replace(/\s+/g, " ").replace(/^ | $/g, "").substr(0, 100);
        return name || entry.asset;
    }

    // The entry for `asset` among the job's pictures.
    function entryFor(job, asset) {
        for (var i = 0; i < job.objects.length; i += 1) {
            if (job.objects[i].asset === asset) {
                return job.objects[i];
            }
        }
        return null;
    }

    // ----------------------------------------------------------- arguments

    function given(args, key) {
        return has(args, key) && args[key] !== null;
    }

    function number(args, key, fallback, least, most) {
        var value = given(args, key) ? args[key] : fallback;
        require(typeof value === "number" && isFinite(value) && value >= least && value <= most,
                "Choose a number from " + least + " to " + most + " for " + key + ".");
        return value;
    }

    function whole(args, key, fallback, least, most) {
        var value = given(args, key) ? args[key] : fallback;
        require(typeof value === "number" && Math.floor(value) === value && value >= least && value <= most,
                "Choose a whole number from " + least + " to " + most + " for " + key + ".");
        return value;
    }

    function choice(args, key, fallback, options) {
        var value = given(args, key) ? args[key] : fallback;
        for (var i = 0; i < options.length; i += 1) {
            if (value === options[i]) {
                return value;
            }
        }
        throw new Problem("Choose " + key + " from: " + options.join(", ") + ".");
    }

    function flag(args, key, fallback) {
        var value = given(args, key) ? args[key] : fallback;
        require(typeof value === "boolean", "Choose true or false for " + key + ".");
        return value;
    }

    function text(args, key, most) {
        var value = args[key];
        require(typeof value === "string" && value.replace(/\s/g, "").length > 0 && value.length <= most,
                "Give " + key + " as a name of 1 to " + most + " characters.");
        return value;
    }

    function texts(args, key, most) {
        var value = args[key];
        require(value instanceof Array && value.length > 0, "Give " + key + " as a list of names.");
        var out = [];
        for (var i = 0; i < value.length; i += 1) {
            require(typeof value[i] === "string" && value[i].replace(/\s/g, "").length > 0
                    && value[i].length <= most,
                    "Give each of " + key + " as a name of 1 to " + most + " characters.");
            out.push(value[i]);
        }
        return out;
    }

    function lower(value) {
        return value.replace(/^\s+|\s+$/g, "").toLowerCase();
    }

    // ----------------------------------------------------------- Photoshop

    function checkVersion() {
        require(parseInt(app.version, 10) >= LEAST_VERSION,
                "This bridge needs Photoshop 2021 or newer, and this Photoshop is " + app.version + ".");
    }

    // Run `work` with Photoshop's settings the scripts rely on: no dialogs
    // and sizes in pixels. The person's own settings are put back after.
    function quietly(work) {
        var dialogs = app.displayDialogs;
        var units = app.preferences.rulerUnits;
        app.displayDialogs = DialogModes.NO;
        app.preferences.rulerUnits = Units.PIXELS;
        try {
            return work();
        } finally {
            app.preferences.rulerUnits = units;
            app.displayDialogs = dialogs;
        }
    }

    function px(value) {
        return Math.round(value.as("px"));
    }

    function sizeOf(doc) {
        return { width: px(doc.width), height: px(doc.height) };
    }

    // The open document whose file is `path`, or null.
    function openAt(path) {
        var want = new File(path).fsName;
        for (var i = 0; i < app.documents.length; i += 1) {
            var doc = app.documents[i];
            try {
                if (doc.fullName.fsName === want) {
                    return doc;
                }
            } catch (unsaved) {
                // A document never saved has no file.
            }
        }
        return null;
    }

    function close(doc) {
        try {
            doc.close(SaveOptions.DONOTSAVECHANGES);
        } catch (gone) {
            // Already closed.
        }
    }

    function alive(doc) {
        try {
            return doc.name !== undefined;
        } catch (gone) {
            return false;
        }
    }

    // A flat, 8-bit RGB copy of what `doc` shows, saved as `entry`'s PNG in
    // the job's back folder. The person's document is never changed: the
    // copy is closed after. Returns the size written.
    function exportPng(doc, folder, entry) {
        var target = join(folder, entry.back);
        var saving = join(parent(target), "part." + base(target));
        var copy = doc.duplicate("Studio copy", true);
        var size;
        try {
            if (copy.mode !== DocumentMode.RGB) {
                copy.changeMode(ChangeMode.RGB);
            }
            if (copy.bitsPerChannel !== BitsPerChannelType.EIGHT) {
                copy.bitsPerChannel = BitsPerChannelType.EIGHT;
            }
            size = sizeOf(copy);
            require(size.width <= MOST_SIDE && size.height <= MOST_SIDE && size.width * size.height <= MOST_PIXELS,
                    size.width + " by " + size.height + " pixels is too big for Studio. "
                    + "Keep each side to 32,767 pixels and the whole to 67,108,864.");
            var options = new PNGSaveOptions();
            options.compression = 6;
            options.interlaced = false;
            copy.saveAs(file(saving), options, true, Extension.LOWERCASE);
        } finally {
            close(copy);
            app.activeDocument = doc;
        }
        var written = checkPng(saving);
        require(written.width === size.width && written.height === size.height,
                "Photoshop did not finish writing the PNG.");
        publish(saving, target);
        return size;
    }

    // Open `entry`'s PNG from the job folder. A picture opens as one layer,
    // turned from a background into a plain layer so see-through parts stay.
    function openPicture(folder, entry) {
        var doc = app.open(file(join(folder, entry.file)));
        require(doc, "Photoshop could not open the PNG.");
        if (doc.mode !== DocumentMode.RGB) {
            doc.changeMode(ChangeMode.RGB);
        }
        var layer = doc.layers[0];
        if (doc.layers.length === 1 && layer.isBackgroundLayer) {
            layer.isBackgroundLayer = false;
        }
        return doc;
    }

    // When a background job must start no more pictures: MOST_SECONDS after
    // the driver began (`args[4]`, its clock in milliseconds), or after now.
    function deadline(args) {
        var now = new Date().getTime();
        var began = Number(args[4]);
        // A start more than ten minutes ago, or later than now, is not this
        // job's: the bridge stops any job after at most ten minutes.
        if (!(began >= now - 600000 && began <= now + 1000)) {
            began = now;
        }
        return began + MOST_SECONDS * 1000;
    }

    // The person's active document, to make active again after a job.
    function activeNow() {
        try {
            return app.documents.length > 0 ? app.activeDocument : null;
        } catch (none) {
            return null;
        }
    }

    function makeActive(doc) {
        if (doc !== null && alive(doc)) {
            try {
                app.activeDocument = doc;
            } catch (gone) {
                // Closed meanwhile.
            }
        }
    }

    // Whether two of Photoshop's documents or layers are the same one.
    // Photoshop may hand out a new object for the same document each time,
    // so they are told apart by id.
    function same(a, b) {
        try {
            return a.id === b.id;
        } catch (gone) {
            return false;
        }
    }

    // Run one background job on each of its pictures and say what happened.
    //
    // `change(doc, args, entry, job)` changes the open picture and returns
    // `{ says: words, changed: boolean }`. Each picture's PNG is written to
    // the back folder as it is done; when the job then says a problem,
    // Studio takes none of them, so a problem with one changes none.
    function run(args, tool, kinds, change, failed) {
        var folder;
        try {
            folder = jobFolder(args[2]);
        } catch (lost) {
            // Without a job folder there is nowhere to say anything.
            return "problem";
        }
        var until = deadline(args);
        var opened = [];
        var before = activeNow();
        try {
            checkVersion();
            var job = readJob(folder, tool, kinds);
            var lines = quietly(function () {
                var out = [];
                for (var i = 0; i < job.objects.length; i += 1) {
                    require(new Date().getTime() < until,
                            "the job ran out of time after " + i + " of " + job.objects.length
                            + " pictures. Try fewer at once.");
                    var entry = job.objects[i];
                    var doc = openPicture(folder, entry);
                    opened.push(doc);
                    var result = change(doc, job.arguments, entry, job);
                    if (result.changed) {
                        require(alive(doc), "the picture was closed while the tool worked on it.");
                        exportPng(doc, folder, entry);
                    }
                    close(doc);
                    out.push(nameOf(entry) + ": " + result.says);
                }
                return out;
            });
            makeActive(before);
            say(folder, lines.join(" "));
            return "done";
        } catch (error) {
            for (var n = 0; n < opened.length; n += 1) {
                close(opened[n]);
            }
            makeActive(before);
            say(folder, null, isProblem(error) ? error.message : failed);
            return "problem";
        }
    }

    return {
        PLUGIN: PLUGIN,
        EDIT: EDIT,
        MOST_SIDE: MOST_SIDE,
        MOST_PIXELS: MOST_PIXELS,
        MOST_SECONDS: MOST_SECONDS,
        Problem: Problem,
        require: require,
        isProblem: isProblem,
        parseJson: parseJson,
        writeJson: writeJson,
        join: join,
        base: base,
        parent: parent,
        file: file,
        exists: exists,
        readJson: readJson,
        writeText: writeText,
        publish: publish,
        stamp: stamp,
        modified: modified,
        checkPng: checkPng,
        plain: plain,
        jobFolder: jobFolder,
        readJob: readJob,
        say: say,
        nameOf: nameOf,
        entryFor: entryFor,
        given: given,
        number: number,
        whole: whole,
        choice: choice,
        flag: flag,
        text: text,
        texts: texts,
        lower: lower,
        checkVersion: checkVersion,
        quietly: quietly,
        px: px,
        sizeOf: sizeOf,
        openAt: openAt,
        close: close,
        alive: alive,
        exportPng: exportPng,
        activeNow: activeNow,
        makeActive: makeActive,
        same: same,
        openPicture: openPicture,
        run: run
    };
}());
