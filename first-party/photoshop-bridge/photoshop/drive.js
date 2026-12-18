// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Cashel. See NOTICE-cashel.photoshop-bridge.txt.
//
// The driver: macOS's own osascript runs this file as JavaScript for
// Automation, and it hands each job to Photoshop through Photoshop's own
// "do javascript" scripting command. It never clicks or types in
// Photoshop's window.
//
// Studio starts it as `osascript -l JavaScript drive.js <tool script>`,
// with the job folder in CASHEL_BRIDGE_JOB. The paths reach Photoshop as
// the command's arguments, never pasted into the code it runs, so a
// folder's name can't change what that code does.
//
// - A background job ("job" in job.json) asks Photoshop to run the tool
//   script once, which writes said.json and the pictures it made. Studio
//   starts Photoshop for it if it isn't running, and quits it after only
//   when the job started it and no document is open.
// - Edit in Photoshop ("open") asks Photoshop to open the working file,
//   then watches it from here, outside Photoshop, so Photoshop stays free:
//   each settled save is sent to Studio, until the file's window closes or
//   Photoshop quits. Studio counts the app as open while this runs.

ObjC.import("Foundation");
ObjC.import("stdlib");

var PHOTOSHOP = "com.adobe.Photoshop";
// Loads the shared helper and then the tool script, both named by the
// command's arguments. The tool script's last value is the answer.
var LOADER = "var cashelArguments = arguments; $.evalFile(new File(cashelArguments[0])); $.evalFile(new File(cashelArguments[1]));";
// How often the working file is looked at, in seconds, and how often
// Photoshop is asked whether its window is still open.
var LOOK = 0.5;
var ASK_EVERY = 2;
// How long Photoshop may take to start and answer, in seconds.
var START_SECONDS = 150;
// macOS's error numbers this driver tells apart.
var NOT_ALLOWED = -1743;
var TIMED_OUT = -1712;

var NOT_INSTALLED = "Studio could not find Adobe Photoshop on this Mac. Install Photoshop 2021 or newer under your own Adobe plan, then try again.";
var NOT_PERMITTED = "macOS did not let Studio control Photoshop. Open System Settings > Privacy & Security > Automation, allow Cashel Studio to control Adobe Photoshop, then try again.";
var NOT_STARTED = "Photoshop did not start or answer in time. Open Photoshop, wait until it is ready, then try again.";
var INVALID = "The picture hand-off is incomplete. Start the tool again from Studio.";
var STOPPED = "Photoshop stopped before it finished this job.";

function env(name) {
    var value = $.getenv(name);
    return typeof value === "string" ? value : "";
}

function fileText(path) {
    var text = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
    return text.isNil() ? null : ObjC.unwrap(text);
}

function writeFile(path, text) {
    var string = $.NSString.alloc.initWithUTF8String(text);
    string.writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null);
}

function exists(path) {
    return $.NSFileManager.defaultManager.fileExistsAtPath(path);
}

// A file's size and change time, or "" when it isn't there.
function stamp(path) {
    var attributes = $.NSFileManager.defaultManager.attributesOfItemAtPathError(path, null);
    if (attributes.isNil()) {
        return "";
    }
    var size = ObjC.unwrap(attributes.objectForKey("NSFileSize"));
    var changed = attributes.objectForKey("NSFileModificationDate").timeIntervalSince1970;
    return size + ":" + changed;
}

function installed() {
    return !$.NSWorkspace.sharedWorkspace.URLForApplicationWithBundleIdentifier(PHOTOSHOP).isNil();
}

function running() {
    return $.NSRunningApplication.runningApplicationsWithBundleIdentifier(PHOTOSHOP).count > 0;
}

function said(folder, problem) {
    writeFile(folder + "/said.json", JSON.stringify({ problem: problem }));
}

// A plain message on screen, for when Photoshop can't show it.
function show(message) {
    var me = Application.currentApplication();
    me.includeStandardAdditions = true;
    try {
        me.displayAlert("Cashel Studio", { message: message, as: "warning" });
    } catch (dismissed) {
        // Nothing more to do.
    }
}

function number(error) {
    return error && typeof error.errorNumber === "number" ? error.errorNumber : 0;
}

// Runs `code` in Photoshop with `args`, and returns its answer as text.
function ask(photoshop, code, args) {
    return String(photoshop.doJavascript(code, { withArguments: args, showDebugger: "never" }));
}

// Waits until Photoshop answers, starting it if it isn't running.
function ready(photoshop) {
    var started = Date.now();
    while (true) {
        try {
            ask(photoshop, "app.version", []);
            return null;
        } catch (error) {
            if (number(error) === NOT_ALLOWED) {
                return NOT_PERMITTED;
            }
            if ((Date.now() - started) / 1000 > START_SECONDS) {
                return NOT_STARTED;
            }
            delay(1);
        }
    }
}

// One step of the tool script. A step that outlasts macOS's wait for an
// answer goes on in Photoshop: for a background job, its said.json says
// when it has finished.
function step(photoshop, paths, which) {
    return ask(photoshop, LOADER, [paths.helper, paths.script, paths.job, which]);
}

function job(photoshop, paths, started) {
    try {
        step(photoshop, paths, "job");
    } catch (error) {
        if (number(error) === TIMED_OUT) {
            // Studio stops this driver at the bridge's own time limit.
            while (!exists(paths.job + "/said.json") && running()) {
                delay(1);
            }
        }
        if (!exists(paths.job + "/said.json")) {
            said(paths.job, number(error) === NOT_ALLOWED ? NOT_PERMITTED : STOPPED);
        }
    }
    if (started) {
        // Quit only a Photoshop this job started, and only with nothing open:
        // the person's work is never closed.
        try {
            if (ask(photoshop, "String(app.documents.length)", []) === "0") {
                photoshop.quit();
            }
        } catch (busy) {
            // Left open.
        }
    }
}

function edit(photoshop, paths) {
    var answer;
    try {
        answer = step(photoshop, paths, "open");
    } catch (error) {
        show(number(error) === NOT_ALLOWED ? NOT_PERMITTED : NOT_STARTED);
        return;
    }
    var lines = answer.split("\n");
    if (lines[0] !== "open" || lines.length !== 2 || lines[1].charAt(0) !== "/") {
        // The tool script has said why in Photoshop.
        return;
    }
    var path = lines[1];
    var sent = stamp(path);
    var last = sent;
    var looks = 0;
    while (true) {
        delay(LOOK);
        if (!running()) {
            // A save Photoshop made as it quit is sent by the next Edit in
            // Photoshop on this picture.
            return;
        }
        var now = stamp(path);
        looks += 1;
        var open = true;
        if (now !== last || looks * LOOK >= ASK_EVERY) {
            looks = 0;
            try {
                open = step(photoshop, paths, "look") !== "closed";
            } catch (busy) {
                // Photoshop is busy, such as with a dialog: ask again later.
                open = true;
            }
        }
        // A save is sent once the file has stayed the same for two looks, or
        // at once when its window has closed and nothing can change it.
        var settled = now !== "" && now !== sent && (!open || now === last);
        last = now;
        if (settled) {
            try {
                if (step(photoshop, paths, "send") === "sent") {
                    sent = now;
                }
            } catch (busy) {
                // Tried again at the next look.
            }
        }
        if (!open) {
            return;
        }
    }
}

function run(argv) {
    var folder = env("CASHEL_BRIDGE_JOB");
    var script = argv.length === 1 ? argv[0] : "";
    if (folder.charAt(0) !== "/" || script.charAt(0) !== "/" || !/\.js$/.test(script)) {
        show(INVALID);
        return;
    }
    var way = "";
    try {
        way = JSON.parse(fileText(folder + "/job.json")).way;
    } catch (unreadable) {
        way = "";
    }
    if (way !== "job" && way !== "open") {
        show(INVALID);
        return;
    }
    var paths = {
        helper: script.replace(/[^\/]*$/, "") + "cashel_job.js",
        script: script,
        job: folder
    };
    var tell = way === "job" ? function (problem) { said(folder, problem); } : show;
    if (!installed()) {
        tell(NOT_INSTALLED);
        return;
    }
    var started = !running();
    var photoshop = Application(PHOTOSHOP);
    var problem = ready(photoshop);
    if (problem) {
        tell(problem);
        return;
    }
    if (way === "job") {
        job(photoshop, paths, started);
    } else {
        edit(photoshop, paths);
    }
}
