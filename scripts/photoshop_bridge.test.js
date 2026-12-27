// Tests for the Bridge for Photoshop's scripts, run with `node --test`
// (scripts/test_photoshop_bridge.py runs them with the other checks).
//
// Photoshop's scripts run against a stand-in for Photoshop's ExtendScript
// engine (photoshop_standin.js), and the macOS driver against a stand-in
// for JavaScript for Automation that hands its "do javascript" calls to the
// Photoshop stand-in. Neither proves Photoshop's own behaviour: that is the
// engine's Mac job on a real Photoshop.
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const { standin, encodePng, decodePng } = require("./photoshop_standin.js");

const PLUGIN = path.join(__dirname, "..", "first-party", "photoshop-bridge");
const SCRIPTS = path.join(PLUGIN, "photoshop");
const HELPER = path.join(SCRIPTS, "cashel_job.js");
const ID = "cashel.photoshop-bridge";
const JOB_ID = "0123456789abcdef01234567";

const RED = [255, 0, 0, 255];
const BLUE = [0, 0, 255, 255];
const CLEAR = [0, 0, 0, 0];

function fill(width, height, colour) {
    const px = new Float64Array(width * height * 4);
    for (let i = 0; i < width * height; i += 1) {
        px.set(typeof colour === "function" ? colour(i % width, Math.floor(i / width)) : colour, i * 4);
    }
    return px;
}

// A Studio home with one job folder, as the Studio's bridge runner writes it.
class Home {
    constructor() {
        this.root = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "photoshop-bridge-")));
        this.work = path.join(this.root, "work", ID, "game1");
        fs.mkdirSync(this.work, { recursive: true });
        this.count = 0;
        this.ps = standin(this.root, this.options || {});
    }

    restart(options) {
        this.ps = standin(this.root, options || {});
        return this.ps;
    }

    // Writes a job: `pictures` maps asset ids to [width, height, pixels, content].
    job(tool, pictures, args = {}, change = null) {
        this.count += 1;
        const id = JOB_ID.slice(0, 20) + String(this.count).padStart(4, "0");
        const folder = path.join(this.root, "jobs", id);
        fs.mkdirSync(path.join(folder, "out"), { recursive: true });
        fs.mkdirSync(path.join(folder, "back"), { recursive: true });
        const objects = [];
        for (const [asset, [width, height, px, content]] of Object.entries(pictures)) {
            fs.writeFileSync(path.join(folder, "out", asset + ".png"), encodePng(width, height, px));
            objects.push({
                link: "game1/" + asset,
                asset,
                name: asset.replace(/_/g, " "),
                kind: "image",
                file: "out/" + asset + ".png",
                back: "back/" + asset + ".png",
                content: content === undefined ? "c-" + asset : content,
            });
        }
        const handed = {
            layout: 1,
            job: id,
            plugin: ID,
            tool,
            game: "game1",
            app: { name: "Photoshop", version: null },
            way: tool === "edit_in_photoshop" ? "open" : "job",
            arguments: args,
            objects,
            work: this.work,
        };
        if (change) {
            change(handed);
        }
        fs.writeFileSync(path.join(folder, "job.json"), JSON.stringify(handed));
        return folder;
    }

    run(script, folder, step = "job") {
        return this.ps.step(HELPER, path.join(SCRIPTS, script), folder, step);
    }

    said(folder) {
        return JSON.parse(fs.readFileSync(path.join(folder, "said.json"), "utf8"));
    }

    back(folder, asset) {
        const file = path.join(folder, "back", asset + ".png");
        return fs.existsSync(file) ? decodePng(fs.readFileSync(file)) : null;
    }

    cleanUp() {
        fs.rmSync(this.root, { recursive: true, force: true });
    }
}

function home(t) {
    const h = new Home();
    t.after(() => h.cleanUp());
    return h;
}

function pixel(picture, x, y) {
    const at = (y * picture.width + x) * 4;
    return Array.from(picture.rgba.slice(at, at + 4)).map(Math.round);
}

// ------------------------------------------------------------ the helper

test("the JSON reader reads what it should and refuses what it should not", (t) => {
    const h = home(t);
    h.ps.evaluate(fs.readFileSync(HELPER, "utf8"));
    const read = (text) => h.ps.evaluate("cashel.parseJson(" + JSON.stringify(text) + ")");
    const value = read('{"a": [1, -2.5e2, true, false, null], "b": "x\\u00e9\\n\\"", "c": {}}');
    assert.equal(value.a[1], -250);
    assert.equal(value.b, "x\u00e9\n\"");
    assert.equal(value.a[4], null);
    assert.equal(h.ps.evaluate("cashel.parseJson('{\"__proto__\": {\"x\": 1}, \"y\": 2}').x"), undefined);
    assert.equal(h.ps.evaluate("cashel.parseJson('{\"hasOwnProperty\": 1}').hasOwnProperty"), 1);
    for (const bad of ['{"a": 1,}', "[1 2]", "{'a': 1}", '"\u0001"', "01", '{"a": 1} x', "NaN", "", "[".repeat(40) + "]".repeat(40)]) {
        assert.throws(() => read(bad), (error) => error.message === "The picture hand-off is incomplete. Start the tool again from Studio.", bad);
    }
    const round = h.ps.evaluate("cashel.writeJson({ says: 'a \"b\" \\\\ \\u2028 \\n', n: [1, null, true] })");
    assert.deepEqual(JSON.parse(round), { says: "a \"b\" \\ \u2028 \n", n: [1, null, true] });
    // Only ASCII is written, so no encoding can add a byte-order mark.
    assert.equal(h.ps.evaluate("cashel.writeJson({ says: 'Caf\u00e9 \u2713' })"), '{"says":"Caf\\u00e9 \\u2713"}');
    assert.equal(h.ps.evaluate("cashel.writeJson(cashel.parseJson('{\"hasOwnProperty\": 1, \"b\": 2}'))"), '{"hasOwnProperty":1,"b":2}');
    // ExtendScript has no JSON object, and neither has the stand-in.
    assert.equal(h.ps.evaluate("typeof JSON"), "undefined");
});

test("the scripts use only what ExtendScript has", () => {
    for (const name of fs.readdirSync(SCRIPTS).filter((n) => n.endsWith(".js") && n !== "drive.js")) {
        const original = fs.readFileSync(path.join(SCRIPTS, name), "utf8");
        const source = original.replace(/^\s*\/\/.*$/gm, "");
        for (const newer of [/\bJSON\./, /\blet\s/, /\bconst\s/, /=>/, /\.(forEach|map|filter|some|every|reduce|includes)\(/, /\.trim\(\)/, /`/, /\bclass\s/]) {
            assert.doesNotMatch(source, newer, name);
        }
        new vm.Script(original, { filename: name });
    }
    new vm.Script(fs.readFileSync(path.join(SCRIPTS, "drive.js"), "utf8"), { filename: "drive.js" });
});

test("the adapter, manifest and inputs fit the bridge kit", () => {
    const adapter = JSON.parse(fs.readFileSync(path.join(SCRIPTS, "bridge.json"), "utf8"));
    const keys = ["app", "find", "version", "least", "job", "open", "script", "sends", "brings", "get", "seconds"];
    assert.deepEqual(Object.keys(adapter).filter((k) => !keys.includes(k)), []);
    assert.deepEqual(adapter.find, { macos: ["/usr/bin/osascript"] });
    for (const way of ["job", "open"]) {
        assert.ok(adapter[way].includes("${script}"));
        for (const arg of adapter[way]) {
            const rest = arg.replace("${script}", "").replace("${plugin}", "").replace("${job}", "");
            assert.ok(!rest.includes("${") && !rest.includes(".."), arg);
        }
        assert.ok(fs.existsSync(path.join(PLUGIN, adapter[way][2].replace("${plugin}/", ""))));
    }
    assert.equal(adapter.script, "js");
    assert.ok(adapter.seconds <= 600 && adapter.seconds > 240);
    const manifest = JSON.parse(fs.readFileSync(path.join(PLUGIN, "cashel-plugin.json"), "utf8"));
    const tools = manifest.studio_parts.filter((part) => part.kind === "tool");
    assert.deepEqual(tools.map((tool) => tool.id).sort(),
                     ["edit_in_photoshop", "export_layers", "make_tileable", "resize_pictures", "run_action"]);
    for (const tool of tools) {
        assert.equal(tool.runs, "bridge");
        assert.ok(fs.existsSync(path.join(PLUGIN, tool.script)), tool.script);
        const input = JSON.parse(fs.readFileSync(path.join(PLUGIN, tool.input), "utf8"));
        assert.equal(input.additionalProperties, false);
        assert.ok(input.properties.asset, tool.id);
        const source = fs.readFileSync(path.join(PLUGIN, tool.script), "utf8");
        if (tool.id !== "edit_in_photoshop") {
            assert.match(source, new RegExp("\"" + tool.id + "\""), tool.id);
        }
    }
    assert.equal(tools.find((tool) => tool.id === "edit_in_photoshop").app, "open");
});

// ---------------------------------------------------------------- resize

test("Make smaller halves the picture and says both sizes", (t) => {
    const h = home(t);
    const folder = h.job("resize_pictures", { hero: [8, 6, fill(8, 6, RED)] });
    h.ps.app.displayDialogs = "ALL";
    assert.equal(h.run("resize.js", folder), "done");
    assert.deepEqual(h.said(folder), { says: "hero: 8 by 6 pixels to 4 by 3." });
    const back = h.back(folder, "hero");
    assert.equal(back.width, 4);
    assert.equal(back.height, 3);
    assert.deepEqual(pixel(back, 1, 1), RED);
    assert.equal(h.ps.log.resampled, "BICUBICAUTOMATIC");
    // The person's own settings are put back, and nothing is left open.
    assert.equal(h.ps.app.displayDialogs, "ALL");
    assert.equal(h.ps.app.preferences.rulerUnits, "INCHES");
    assert.equal(h.ps.documents.length, 0);
    assert.deepEqual(fs.readdirSync(path.join(folder, "back")), ["hero.png"]);
});

test("resizing a set keeps pixel art crisp and fits sizes", (t) => {
    const h = home(t);
    const checker = fill(2, 2, (x, y) => ((x + y) % 2 ? RED : BLUE));
    let folder = h.job("resize_pictures", { a: [2, 2, checker], b: [2, 2, checker] }, { assets: ["a", "b"], percent: 200, method: "nearest" });
    assert.equal(h.run("resize.js", folder), "done");
    assert.equal(h.said(folder).says, "a: 2 by 2 pixels to 4 by 4. b: 2 by 2 pixels to 4 by 4.");
    for (const asset of ["a", "b"]) {
        const back = h.back(folder, asset);
        assert.deepEqual([pixel(back, 0, 0), pixel(back, 1, 1), pixel(back, 2, 0), pixel(back, 3, 3)], [BLUE, BLUE, RED, BLUE]);
    }
    assert.equal(h.ps.log.resampled, "NEARESTNEIGHBOR");

    folder = h.job("resize_pictures", { wide: [40, 20, fill(40, 20, RED)] }, { width: 20, height: 20 });
    assert.equal(h.run("resize.js", folder), "done");
    assert.deepEqual([h.back(folder, "wide").width, h.back(folder, "wide").height], [20, 10]);

    folder = h.job("resize_pictures", { wide: [40, 20, fill(40, 20, RED)] }, { width: 10, height: 30, keep_shape: false, method: "preserve_details" });
    assert.equal(h.run("resize.js", folder), "done");
    assert.deepEqual([h.back(folder, "wide").width, h.back(folder, "wide").height], [10, 30]);
    assert.equal(h.ps.log.resampled, "PRESERVEDETAILS");
});

test("a size already right changes nothing, and wrong settings change nothing", (t) => {
    const h = home(t);
    let folder = h.job("resize_pictures", { hero: [4, 4, fill(4, 4, RED)] }, { percent: 100 });
    assert.equal(h.run("resize.js", folder), "done");
    assert.deepEqual(h.said(folder), { says: "hero: already 4 by 4 pixels. No change." });
    assert.equal(h.back(folder, "hero"), null);
    const refusals = [
        [{ percent: 60, width: 10 }, "Give a percent, or a width, a height or both, but not a percent and a size."],
        [{ width: 10, keep_shape: false }, "Give both a width and a height, or keep the shape."],
        [{ percent: 0 }, "Choose a number from 1 to 1000 for percent."],
        [{ width: 2.5 }, "Choose a whole number from 1 to 32767 for width."],
        [{ method: "lanczos" }, "Choose method from: automatic, bicubic, smoother, sharper, bilinear, nearest, preserve_details."],
        [{ width: 32767, height: 32767, keep_shape: false }, "32767 by 32767 pixels is too big for Studio. Keep each side to 32,767 pixels and the whole to 67,108,864."],
    ];
    for (const [args, message] of refusals) {
        folder = h.job("resize_pictures", { hero: [40, 40, fill(40, 40, RED)] }, args);
        assert.equal(h.run("resize.js", folder), "problem");
        assert.deepEqual(h.said(folder), { problem: message });
        assert.equal(h.ps.documents.length, 0);
    }
});

test("hand-offs that are not whole or not Studio's are refused", (t) => {
    const h = home(t);
    const incomplete = "The picture hand-off is incomplete. Start the tool again from Studio.";
    const cases = [
        [(j) => { j.tool = "make_tileable"; }, incomplete],
        [(j) => { j.plugin = "someone.else"; }, incomplete],
        [(j) => { j.way = "open"; }, incomplete],
        [(j) => { j.job = "ffffffffffffffffffffffff"; }, incomplete],
        [(j) => { j.layout = 2; }, incomplete],
        [(j) => { j.work = "/tmp"; }, incomplete],
        [(j) => { j.game = "../game1"; }, incomplete],
        [(j) => { j.objects[0].asset = "con"; j.objects[0].link = "game1/con"; }, incomplete],
        [(j) => { j.objects[0].back = "../hero.png"; }, incomplete],
        [(j) => { j.objects[0].kind = "model"; }, "This tool works only on pictures."],
        [(j) => { j.objects.push(j.objects[0]); }, incomplete],
        [(j) => { j.objects = []; }, "Choose a picture and start this tool again."],
        [(j) => { j.objects = Array.from({ length: 17 }, () => j.objects[0]); }, "Choose at most 16 pictures for one call."],
    ];
    for (const [change, message] of cases) {
        const folder = h.job("resize_pictures", { hero: [4, 4, fill(4, 4, RED)] }, {}, change);
        assert.equal(h.run("resize.js", folder), "problem", String(change));
        assert.deepEqual(h.said(folder), { problem: message }, String(change));
        assert.equal(h.back(folder, "hero"), null);
    }
    // A damaged picture.
    let folder = h.job("resize_pictures", { hero: [4, 4, fill(4, 4, RED)] });
    fs.writeFileSync(path.join(folder, "out", "hero.png"), Buffer.alloc(80));
    assert.equal(h.run("resize.js", folder), "problem");
    assert.deepEqual(h.said(folder), { problem: "The PNG is incomplete or damaged." });
    // A job folder outside Studio's jobs gets no answer at all.
    const elsewhere = path.join(h.root, "elsewhere", JOB_ID);
    fs.mkdirSync(elsewhere, { recursive: true });
    assert.equal(h.run("resize.js", elsewhere), "problem");
    assert.equal(fs.existsSync(path.join(elsewhere, "said.json")), false);
    // A linked job.json is never read.
    folder = h.job("resize_pictures", { hero: [4, 4, fill(4, 4, RED)] });
    fs.renameSync(path.join(folder, "job.json"), path.join(h.root, "job.json"));
    fs.symlinkSync(path.join(h.root, "job.json"), path.join(folder, "job.json"));
    assert.equal(h.run("resize.js", folder), "problem");
    assert.deepEqual(h.said(folder), { problem: incomplete });
    // A file where the job folder should be gets no answer either.
    const plainFile = path.join(h.root, "jobs", "0123456789abcdef0123ffff");
    fs.writeFileSync(plainFile, "");
    assert.equal(h.run("resize.js", plainFile), "problem");
    // A key named like an object's own method is only a key.
    folder = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] }, { hasOwnProperty: 1 });
    assert.equal(h.run("resize.js", folder), "done");
});

test("a background job starts no picture past its time, counted from the driver's start", (t) => {
    const h = home(t);
    let folder = h.job("resize_pictures", { a: [8, 8, fill(8, 8, RED)], b: [8, 8, fill(8, 8, RED)] });
    const began = String(Date.now() - 241000);
    assert.equal(h.ps.step(HELPER, path.join(SCRIPTS, "resize.js"), folder, "job", began), "problem");
    assert.deepEqual(h.said(folder), { problem: "the job ran out of time after 0 of 2 pictures. Try fewer at once." });
    assert.equal(h.back(folder, "a"), null);
    // A start from the driver a moment ago leaves the job its time, and one
    // that can't be this job's is not used.
    for (const start of [String(Date.now() - 1000), "later", String(Date.now() + 3600000)]) {
        folder = h.job("resize_pictures", { a: [8, 8, fill(8, 8, RED)] });
        assert.equal(h.ps.step(HELPER, path.join(SCRIPTS, "resize.js"), folder, "job", start), "done", start);
    }
});

test("a background job leaves the person's own picture active", (t) => {
    const h = home(t);
    layered(h);
    const mine = h.ps.open(new (h.ps.evaluate("File"))(path.join(h.work, "hero.psd")));
    let folder = h.job("resize_pictures", { a: [8, 8, fill(8, 8, RED)] });
    assert.equal(h.run("resize.js", folder), "done");
    assert.equal(h.ps.app.activeDocument, mine);
    folder = h.job("resize_pictures", { a: [8, 8, fill(8, 8, RED)] }, { percent: 0 });
    assert.equal(h.run("resize.js", folder), "problem");
    assert.equal(h.ps.app.activeDocument, mine);
    folder = layerJob(h, { asset: "hero", assets: ["hero_body"], layers: ["Hat"] });
    assert.equal(h.run("layers.js", folder), "done");
    assert.equal(h.ps.app.activeDocument, mine);
    assert.deepEqual(h.ps.documents, [mine]);
});

test("an old Photoshop is told it is too old", (t) => {
    const h = home(t);
    h.restart({ version: "21.2.0" });
    const folder = h.job("resize_pictures", { hero: [4, 4, fill(4, 4, RED)] });
    assert.equal(h.run("resize.js", folder), "problem");
    assert.deepEqual(h.said(folder), { problem: "This bridge needs Photoshop 2021 or newer, and this Photoshop is 21.2.0." });
});

// --------------------------------------------------------------- actions

test("an action plays on each picture with dialogs off and closes what it opened", (t) => {
    const h = home(t);
    h.restart({
        actions: {
            "Default Actions/Make blue": (doc) => {
                doc.list[0].px = fill(doc.w, doc.h, BLUE);
            },
            "Mine/Duplicate and grow": (doc, api) => {
                doc.duplicate("extra", false);
                api.app.activeDocument = doc;
                doc.resizeImage(new Proxy({}, { get: () => () => 8 }), 8, 72, "BICUBIC");
            },
            "Mine/Close it": (doc) => doc.close(),
            "Mine/Reach across": (doc, api) => api.documents[0].touch(),
            "Mine/Reach and fail": (doc, api) => {
                api.documents[0].touch();
                doc.duplicate("extra", false);
                throw new Error("The object is not available.");
            },
            "Mine/Shut the other": (doc, api) => api.documents[0].close(),
        },
    });
    let folder = h.job("run_action", { a: [4, 4, fill(4, 4, RED)], b: [4, 4, fill(4, 4, RED)] }, { assets: ["a", "b"], action: "Make blue" });
    assert.equal(h.run("action.js", folder), "done");
    assert.equal(h.said(folder).says, "a: played \"Make blue\" from \"Default Actions\". b: played \"Make blue\" from \"Default Actions\".");
    assert.deepEqual(pixel(h.back(folder, "b"), 2, 2), BLUE);
    assert.deepEqual(h.ps.log.actions.map((played) => played[2]), ["NO", "NO"]);

    folder = h.job("run_action", { a: [4, 4, fill(4, 4, RED)] }, { action: "Duplicate and grow", set: "Mine" });
    assert.equal(h.run("action.js", folder), "done");
    assert.equal(h.said(folder).says, "a: played \"Duplicate and grow\" from \"Mine\", 4 by 4 pixels to 8 by 8, and closed 1 other picture it opened.");
    assert.equal(h.back(folder, "a").width, 8);
    assert.equal(h.ps.documents.length, 0);

    folder = h.job("run_action", { a: [4, 4, fill(4, 4, RED)] }, { action: "Close it", set: "Mine" });
    assert.equal(h.run("action.js", folder), "problem");
    assert.deepEqual(h.said(folder), { problem: "the action \"Close it\" closed the picture, so nothing came back." });

    // The person's own open pictures: unsaved changes stop it before it
    // plays, and a saved one it changes stops it there and is named.
    layered(h);
    const own = h.ps.open(new (h.ps.evaluate("File"))(path.join(h.work, "hero.psd")));
    const played = h.ps.log.actions.length;
    folder = h.job("run_action", { a: [4, 4, fill(4, 4, RED)] }, { action: "Make blue" });
    own.saved = false;
    assert.equal(h.run("action.js", folder), "problem");
    assert.match(h.said(folder).problem, /^Changes in "hero.psd" aren't saved in Photoshop/);
    assert.equal(h.ps.log.actions.length, played);
    assert.deepEqual(h.ps.documents, [own]);
    own.saved = true;
    const undo = " It changed \"hero.psd\", open in Photoshop. Undo that there before you save, then close what you have open or pick another action.";
    const asked = h.ps.log.actions.length;
    folder = h.job("run_action", { a: [4, 4, fill(4, 4, RED)], b: [4, 4, fill(4, 4, RED)] }, { assets: ["a", "b"], action: "Reach across", set: "Mine" });
    assert.equal(h.run("action.js", folder), "problem");
    assert.deepEqual(h.said(folder), { problem: "the action \"Reach across\" didn't keep to its own picture, so nothing came back." + undo });
    // The second picture is never played.
    assert.equal(h.ps.log.actions.length, asked + 1);
    assert.deepEqual(h.ps.documents, [own]);
    own.saved = true;
    folder = h.job("run_action", { a: [4, 4, fill(4, 4, RED)] }, { action: "Reach and fail", set: "Mine" });
    assert.equal(h.run("action.js", folder), "problem");
    assert.match(h.said(folder).problem, /^Photoshop could not play the action "Reach and fail" in the set "Mine"\./);
    assert.ok(h.said(folder).problem.endsWith(undo));
    // What a failed action opened is closed too.
    assert.deepEqual(h.ps.documents, [own]);
    own.saved = true;
    folder = h.job("run_action", { a: [4, 4, fill(4, 4, RED)] }, { action: "Shut the other", set: "Mine" });
    assert.equal(h.run("action.js", folder), "done");
    assert.equal(h.said(folder).says, "a: played \"Shut the other\" from \"Mine\". The action also closed 1 picture you had open.");

    folder = h.job("run_action", { a: [4, 4, fill(4, 4, RED)] }, { action: "Nope" });
    assert.equal(h.run("action.js", folder), "problem");
    assert.match(h.said(folder).problem, /^Photoshop could not play the action "Nope" in the set "Default Actions"\./);
    assert.equal(h.back(folder, "a"), null);

    folder = h.job("run_action", { a: [4, 4, fill(4, 4, RED)] }, { action: "  " });
    assert.equal(h.run("action.js", folder), "problem");
    assert.deepEqual(h.said(folder), { problem: "Give action as a name of 1 to 255 characters." });
});

// -------------------------------------------------------------- tileable

// How far apart neighbouring columns (or rows) are on average, and how far
// apart the last and first are, which meet when the picture repeats.
function seams(picture, across) {
    const { width, height } = picture;
    const long = across ? width : height;
    const short = across ? height : width;
    const at = (i, j) => (across ? pixel(picture, i, j) : pixel(picture, j, i));
    const step = (i, k) => {
        let sum = 0;
        for (let j = 0; j < short; j += 1) {
            const a = at(i, j);
            const b = at(k, j);
            sum += Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]) + Math.abs(a[2] - b[2]);
        }
        return sum / short;
    };
    let most = 0;
    for (let i = 0; i + 1 < long; i += 1) {
        most = Math.max(most, step(i, i + 1));
    }
    return { most, wrap: step(long - 1, 0) };
}

test("Make tileable hides the seams both ways and keeps the size", (t) => {
    const h = home(t);
    // A gradient: the left and right edges, and the top and bottom, are far apart.
    const gradient = fill(48, 32, (x, y) => [x * 5, y * 7, 100, 255]);
    const before = seams({ width: 48, height: 32, rgba: gradient }, true);
    assert.ok(before.wrap > 200);
    const folder = h.job("make_tileable", { grass: [48, 32, gradient] });
    assert.equal(h.run("tile.js", folder), "done");
    assert.deepEqual(h.said(folder), { says: "grass: now tiles across and down, blended over 75% of the widest band." });
    const back = h.back(folder, "grass");
    assert.deepEqual([back.width, back.height], [48, 32]);
    for (const across of [true, false]) {
        const after = seams(back, across);
        assert.ok(after.wrap <= after.most + 1, JSON.stringify(after));
    }
    for (let i = 3; i < back.rgba.length; i += 4) {
        assert.equal(Math.round(back.rgba[i]), 255);
    }
});

test("tiling one way leaves the middle of the picture as it was", (t) => {
    const h = home(t);
    const gradient = fill(40, 24, (x) => [x * 6, 0, 0, 255]);
    const folder = h.job("make_tileable", { strip: [40, 24, gradient] }, { direction: "across", blend: 40 });
    assert.equal(h.run("tile.js", folder), "done");
    assert.deepEqual(h.said(folder), { says: "strip: now tiles across, blended over 40% of the widest band." });
    const back = h.back(folder, "strip");
    assert.ok(seams(back, true).wrap <= seams(back, true).most + 1);
    // The middle column is the picture's own, even at the top and bottom
    // rows, where a selection's soft edge would otherwise fade the clear.
    for (const y of [0, 12, 23]) {
        assert.deepEqual(pixel(back, 20, y), [120, 0, 0, 255], "row " + y);
    }
    // Every row is the same, since the picture was the same at every height.
    for (let x = 0; x < 40; x += 1) {
        assert.deepEqual(pixel(back, x, 0), pixel(back, x, 23));
    }
});

test("tiling refuses tiny pictures and wrong settings", (t) => {
    const h = home(t);
    const cases = [
        [[12, 20], {}, "the picture must be at least 16 by 16 pixels to tile."],
        [[20, 20], { blend: 5 }, "Choose a number from 10 to 100 for blend."],
        [[20, 20], { direction: "sideways" }, "Choose direction from: both, across, down."],
    ];
    for (const [[width, height], args, message] of cases) {
        const folder = h.job("make_tileable", { grass: [width, height, fill(width, height, RED)] }, args);
        assert.equal(h.run("tile.js", folder), "problem");
        assert.deepEqual(h.said(folder), { problem: message });
    }
});

// ------------------------------------------------------------------ edit

function save(h, doc) {
    // Cmd+S in Photoshop: the working file is written again.
    doc.saveAs(new (h.ps.evaluate("File"))(doc.file), new (h.ps.evaluate("PhotoshopSaveOptions"))(), false);
}

function paint(doc, colour, name = "Paint") {
    const layer = new doc.list[0].constructor(doc, name, fill(doc.w, doc.h, colour));
    doc.list.unshift(layer);
    doc.touch();
    return layer;
}

test("Edit in Photoshop opens a layered working file and sends each save", (t) => {
    const h = home(t);
    const folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    const psd = path.join(h.work, "hero.psd");
    assert.equal(h.run("edit.js", folder, "open"), "open\n" + psd);
    assert.ok(fs.existsSync(psd));
    assert.deepEqual(JSON.parse(fs.readFileSync(path.join(h.work, "hero.studio.json"), "utf8")), { content: "v1" });
    const doc = h.ps.app.activeDocument;
    assert.equal(doc.file, psd);
    assert.equal(doc.list[0].isBackgroundLayer, false);
    assert.equal(h.run("edit.js", folder, "look"), "open");

    // Paint a layer and a hidden one, and save.
    paint(doc, BLUE);
    paint(doc, [0, 255, 0, 255], "Hidden").visible = false;
    save(h, doc);
    assert.equal(h.run("edit.js", folder, "send"), "sent");
    assert.deepEqual(pixel(h.back(folder, "hero"), 0, 0), BLUE);
    assert.equal(h.ps.app.activeDocument, doc);
    assert.equal(h.ps.documents.length, 1);

    // Unsaved changes since are not sent: what was saved is.
    paint(doc, [255, 255, 0, 255], "Unsaved");
    fs.rmSync(path.join(folder, "back", "hero.png"));
    assert.equal(h.run("edit.js", folder, "send"), "sent");
    assert.deepEqual(pixel(h.back(folder, "hero"), 0, 0), BLUE);
    assert.equal(doc.list[0].name, "Unsaved");
    assert.equal(h.ps.app.activeDocument, doc);
    assert.equal(fs.existsSync(path.join(folder, "sending.psd")), false);
    assert.deepEqual(h.ps.log.alerts, []);

    // Another picture the person has moved on to stays in front.
    const other = h.ps.app.open(new (h.ps.evaluate("File"))(path.join(folder, "out", "hero.png")));
    h.ps.app.activeDocument = other;
    assert.equal(h.run("edit.js", folder, "send"), "sent");
    assert.equal(h.ps.app.activeDocument, other);
    save(h, doc);
    h.ps.app.activeDocument = other;
    assert.equal(h.run("edit.js", folder, "send"), "sent");
    assert.equal(h.ps.app.activeDocument, other);

    doc.close();
    assert.equal(h.run("edit.js", folder, "look"), "closed");
});

test("the next session reopens the working file, and sends a save that never arrived", (t) => {
    const h = home(t);
    let folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    h.run("edit.js", folder, "open");
    let doc = h.ps.app.activeDocument;
    paint(doc, BLUE);
    save(h, doc);
    doc.close();
    // Studio took no save, so its note is older than the working file.
    const note = path.join(h.work, "hero.studio.json");
    const psd = path.join(h.work, "hero.psd");
    fs.utimesSync(note, new Date(1000), new Date(1000));

    // Photoshop quit; a new session starts.
    h.restart();
    folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    assert.equal(h.run("edit.js", folder, "open"),
                 "open\n" + psd + "\nYour last save had not reached Studio, so it has been sent now.");
    doc = h.ps.app.activeDocument;
    assert.equal(doc.list.length, 2);
    assert.deepEqual(pixel(h.back(folder, "hero"), 0, 0), BLUE);
    assert.deepEqual(h.ps.log.alerts, []);
    assert.deepEqual(fs.readdirSync(h.work).sort(), ["hero.psd", "hero.studio.json"]);

    // Once Studio has it, its note is newer and nothing is sent again.
    doc.close();
    fs.utimesSync(note, new Date(Date.now() + 10000), new Date(Date.now() + 10000));
    folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    assert.equal(h.run("edit.js", folder, "open"), "open\n" + psd);
    assert.equal(h.back(folder, "hero"), null);
});

test("a picture changed in Studio starts a fresh working file and keeps the old one", (t) => {
    const h = home(t);
    let folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    h.run("edit.js", folder, "open");
    let doc = h.ps.app.activeDocument;
    paint(doc, BLUE);
    save(h, doc);

    // While the old file is open, nothing new opens.
    folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, [0, 255, 0, 255]), "v2"] });
    assert.match(h.run("edit.js", folder, "open"), /^problem\nThis picture changed in Studio since its Photoshop file was opened\./);
    assert.equal(h.ps.documents.length, 1);

    doc.close();
    assert.equal(h.run("edit.js", folder, "open"), "open\n" + path.join(h.work, "hero.psd")
                 + "\nYour earlier Photoshop file doesn't match the picture Studio has now, so it is kept beside this one, with \"previous\" in its name.");
    doc = h.ps.app.activeDocument;
    assert.equal(doc.list.length, 1);
    assert.deepEqual(Array.from(doc.list[0].px.slice(0, 4)), [0, 255, 0, 255]);
    const previous = "hero-previous-" + path.basename(folder) + ".psd";
    assert.ok(fs.readdirSync(h.work).includes(previous));
    assert.deepEqual(h.ps.log.alerts, []);
    assert.deepEqual(JSON.parse(fs.readFileSync(path.join(h.work, "hero.studio.json"), "utf8")), { content: "v2" });
});

test("a fresh start that fails puts the earlier working file back", (t) => {
    const h = home(t);
    let folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    h.run("edit.js", folder, "open");
    let doc = h.ps.app.activeDocument;
    paint(doc, BLUE);
    save(h, doc);
    doc.close();
    const psd = path.join(h.work, "hero.psd");
    const before = fs.readFileSync(psd);

    folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v2"] });
    fs.writeFileSync(path.join(folder, "out", "hero.png"), "not a picture");
    assert.match(h.run("edit.js", folder, "open"), /^problem\n/);
    assert.deepEqual(fs.readFileSync(psd), before);
    assert.deepEqual(fs.readdirSync(h.work).sort(), ["hero.psd", "hero.studio.json"]);
});

test("an edit hand-off that is not whole is told in Photoshop and opens nothing", (t) => {
    const h = home(t);
    let folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED)] }, {}, (j) => { j.way = "job"; });
    assert.equal(h.run("edit.js", folder, "open"), "problem\nThe picture hand-off is incomplete. Start the tool again from Studio.");
    assert.equal(h.ps.documents.length, 0);
    assert.equal(fs.existsSync(path.join(h.work, "hero.psd")), false);

    folder = h.job("edit_in_photoshop", { a: [4, 4, fill(4, 4, RED)], b: [4, 4, fill(4, 4, RED)] });
    assert.equal(h.run("edit.js", folder, "open"), "problem\nChoose exactly one picture and start this tool again.");

    folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED)] });
    assert.match(h.run("edit.js", folder, "remove"), /^problem\n/);
    assert.deepEqual(h.ps.log.alerts, []);
});

// ---------------------------------------------------------------- layers

function layered(h, content = "c-hero") {
    const half = (colour, left) => fill(8, 8, (x) => ((x < 4) === left ? colour : CLEAR));
    h.ps.writePsd(path.join(h.work, "hero.psd"), 8, 8, [
        { name: "Hat", px: half(BLUE, false) },
        { name: "Arms", children: [{ name: "Left", px: fill(8, 8, (x, y) => (y === 0 ? RED : CLEAR)) }] },
        { name: "Body", px: half(RED, true) },
        { name: "Backdrop", px: fill(8, 8, [9, 9, 9, 255]), visible: false },
    ]);
    fs.writeFileSync(path.join(h.work, "hero.studio.json"), JSON.stringify({ content }));
}

function layerJob(h, args, change) {
    return h.job("export_layers", {
        hero: [8, 8, fill(8, 8, RED)],
        hero_body: [8, 8, fill(8, 8, RED)],
        hero_hat: [8, 8, fill(8, 8, RED)],
    }, args, change);
}

test("layers are exported as separate sprites the whole picture's size", (t) => {
    const h = home(t);
    layered(h);
    const before = fs.readFileSync(path.join(h.work, "hero.psd"));
    const folder = layerJob(h, { asset: "hero", assets: ["hero_body", "hero_hat"], layers: ["body", "Hat"] });
    assert.equal(h.run("layers.js", folder), "done");
    assert.deepEqual(h.said(folder), {
        says: "Exported 2 layers: hero body from \"Body\" (8 by 8 pixels), hero hat from \"Hat\" (8 by 8 pixels).",
    });
    const body = h.back(folder, "hero_body");
    const hat = h.back(folder, "hero_hat");
    assert.deepEqual([pixel(body, 0, 3), pixel(body, 6, 3)], [RED, CLEAR]);
    assert.deepEqual([pixel(hat, 0, 3), pixel(hat, 6, 3)], [CLEAR, BLUE]);
    assert.equal(h.back(folder, "hero"), null);
    assert.deepEqual(fs.readFileSync(path.join(h.work, "hero.psd")), before);
    assert.equal(h.ps.documents.length, 0);
});

test("exported layers can be trimmed, and a group exports as one", (t) => {
    const h = home(t);
    layered(h);
    const folder = layerJob(h, { asset: "hero", assets: ["hero_body", "hero_hat"], layers: ["Body", "arms"], trim: true });
    assert.equal(h.run("layers.js", folder), "done");
    assert.equal(h.said(folder).says, "Exported 2 layers: hero body from \"Body\" (4 by 8 pixels), hero hat from \"Arms\" (8 by 1 pixels).");
    assert.deepEqual(pixel(h.back(folder, "hero_hat"), 7, 0), RED);
});

test("an open working file is used only when it is saved, and is left open", (t) => {
    const h = home(t);
    layered(h);
    const doc = h.ps.open(new (h.ps.evaluate("File"))(path.join(h.work, "hero.psd")));
    paint(doc, [0, 255, 0, 255], "Body");
    let folder = layerJob(h, { asset: "hero", assets: ["hero_body"], layers: ["Hat"] });
    assert.equal(h.run("layers.js", folder), "problem");
    assert.deepEqual(h.said(folder), { problem: "Save hero in Photoshop first, so the layers match what Studio has." });
    doc.saved = true;
    doc.list.shift();
    folder = layerJob(h, { asset: "hero", assets: ["hero_body"], layers: ["Hat"] });
    assert.equal(h.run("layers.js", folder), "done");
    assert.deepEqual(h.ps.documents, [doc]);
    assert.ok(doc.list.every((layer) => layer.name !== "Backdrop" || layer.visible === false));
    assert.ok(doc.list.find((layer) => layer.name === "Body").visible);
});

test("exporting layers refuses what it can't do", (t) => {
    const h = home(t);
    layered(h);
    const cases = [
        [{ asset: "hero", assets: ["hero_body"], layers: ["Cape"] }, "the Photoshop file has no top layer or group named \"Cape\". Name one that sits at the top of the Layers panel, not inside a group."],
        [{ asset: "hero", assets: ["hero_body"], layers: ["Left"] }, "the Photoshop file has no top layer or group named \"Left\". Name one that sits at the top of the Layers panel, not inside a group."],
        [{ asset: "hero", assets: ["hero_body", "hero_hat"], layers: ["Body"] }, "Give one layer name for each picture in assets, in the same order."],
        [{ asset: "hero", assets: ["hero"], layers: ["Body"] }, "A layer can't fill the picture that holds the layers. Make a copy for it first."],
        [{ asset: "hero", assets: [], layers: ["Body"] }, "Name the pictures to fill, as assets: make each first as a copy of the picture."],
        [{ asset: "hero", assets: ["hero_body"], layers: ["Body"], trim: "yes" }, "Choose true or false for trim."],
        [{ asset: "hero", assets: ["hero_body", "hero_body"], layers: ["Body", "Hat"] }, "Name each picture in assets once: each takes one layer."],
    ];
    for (const [args, message] of cases) {
        const folder = layerJob(h, args);
        assert.equal(h.run("layers.js", folder), "problem", message);
        assert.deepEqual(h.said(folder), { problem: message });
    }
    // A working file for an older version of the picture is not used.
    layered(h, "c-older");
    const folder = layerJob(h, { asset: "hero", assets: ["hero_body"], layers: ["Body"] });
    assert.equal(h.run("layers.js", folder), "problem");
    assert.deepEqual(h.said(folder), {
        problem: "Studio has no Photoshop file for hero that matches it. Open it with Edit in Photoshop, build the layers, save, then try again.",
    });
    assert.equal(h.ps.documents.length, 0);
    // A save Studio never received is not exported.
    layered(h);
    fs.utimesSync(path.join(h.work, "hero.studio.json"), new Date(1000), new Date(1000));
    const late = layerJob(h, { asset: "hero", assets: ["hero_body"], layers: ["Body"] });
    assert.equal(h.run("layers.js", late), "problem");
    assert.deepEqual(h.said(late), {
        problem: "The Photoshop file for hero has a save Studio has not received. Choose Edit in Photoshop on it once so the save is sent, then try again.",
    });
});

// ---------------------------------------------------------------- driver

// A stand-in for macOS's JavaScript for Automation, running the driver with
// Photoshop's "do javascript" handed to the Photoshop stand-in. Time passes
// only through `delay`, and `at` runs the person's own steps at set times.
function driver(h, { installed = true, running = false, allowed = true, timeOut = false, at = {} } = {}) {
    const state = { clock: 0, running, quit: 0, alerts: [], asked: [], launched: false, activated: 0, began: [] };
    const steps = Object.entries(at).map(([time, work]) => [Number(time), work]).sort((a, b) => a[0] - b[0]);
    const wrap = (value) => ({ value, isNil: () => value === null || value === undefined });
    const failure = (errorNumber) => Object.assign(new Error("Apple event failed"), { errorNumber });
    const photoshop = {
        doJavascript(code, { withArguments, showDebugger }) {
            assert.equal(showDebugger, "never");
            if (!allowed) {
                throw failure(-1743);
            }
            state.running = true;
            state.asked.push(withArguments[3] || code);
            if (withArguments[4] !== undefined) {
                state.began.push(withArguments[4]);
            }
            if (code === "app.version") {
                return h.ps.app.version;
            }
            if (code === "String(app.documents.length)") {
                return String(h.ps.documents.length);
            }
            assert.equal(code, "var cashelArguments = arguments; $.evalFile(new File(cashelArguments[0])); $.evalFile(new File(cashelArguments[1]));");
            const answer = h.ps.step(...withArguments);
            if (timeOut) {
                throw failure(-1712);
            }
            return answer;
        },
        quit() {
            state.quit += 1;
            state.running = false;
        },
        activate() {
            state.activated += 1;
        },
    };
    const $ = {
        getenv: (name) => (name === "CASHEL_BRIDGE_JOB" ? state.job : undefined),
        NSUTF8StringEncoding: 4,
        NSString: {
            stringWithContentsOfFileEncodingError: (file) => wrap(fs.existsSync(file) ? fs.readFileSync(file, "utf8") : null),
            alloc: {
                initWithUTF8String: (text) => ({
                    writeToFileAtomicallyEncodingError: (file) => fs.writeFileSync(file, text),
                }),
            },
        },
        NSFileManager: {
            defaultManager: {
                fileExistsAtPath: (file) => fs.existsSync(file),
                contentsOfDirectoryAtPathError: (folder) => wrap(fs.existsSync(folder) ? fs.readdirSync(folder) : null),
                attributesOfItemAtPathError(file) {
                    if (!fs.existsSync(file)) {
                        return wrap(null);
                    }
                    const info = fs.statSync(file);
                    return Object.assign(wrap(info), {
                        objectForKey: (key) => (key === "NSFileSize" ? wrap(info.size) : { timeIntervalSince1970: info.mtimeMs / 1000 }),
                    });
                },
            },
        },
        NSWorkspace: { sharedWorkspace: { URLForApplicationWithBundleIdentifier: () => wrap(installed ? "file:///Applications/Adobe Photoshop 2026/" : null) } },
        NSRunningApplication: { runningApplicationsWithBundleIdentifier: () => ({ count: state.running ? 1 : 0 }) },
    };
    function Application(id) {
        assert.equal(id, "com.adobe.Photoshop");
        return photoshop;
    }
    Application.currentApplication = () => ({
        displayAlert(title, { message }) {
            state.alerts.push(message);
        },
    });
    const context = vm.createContext({
        ObjC: { import() {}, unwrap: (value) => value.value, deepUnwrap: (value) => value.value },
        $,
        Application,
        delay(seconds) {
            state.clock += seconds;
            while (steps.length && steps[0][0] <= state.clock) {
                steps.shift()[1](state);
            }
            assert.ok(state.clock < 600, "the driver never finished");
        },
    });
    vm.runInContext(fs.readFileSync(path.join(SCRIPTS, "drive.js"), "utf8"), context, { filename: "drive.js" });
    state.start = (folder, script) => {
        state.job = folder;
        context.run([path.join(SCRIPTS, script)]);
    };
    return state;
}

test("the driver runs a background job, then quits a Photoshop it started", (t) => {
    const h = home(t);
    let folder = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] });
    let mac = driver(h);
    mac.start(folder, "resize.js");
    assert.deepEqual(h.said(folder), { says: "hero: 8 by 8 pixels to 4 by 4." });
    assert.deepEqual(mac.asked, ["app.version", "job", "String(app.documents.length)"]);
    assert.equal(mac.quit, 1);
    // The tool script hears when the driver began.
    assert.equal(mac.began.length, 1);
    assert.ok(Math.abs(Number(mac.began[0]) - Date.now()) < 60000);

    // Another job of this plugin waiting keeps Photoshop open for it.
    const waiting = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] });
    folder = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] });
    mac = driver(h);
    mac.start(folder, "resize.js");
    assert.equal(mac.quit, 0);
    fs.rmSync(waiting, { recursive: true });

    // A Photoshop the person had open is left open.
    folder = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] });
    mac = driver(h, { running: true });
    mac.start(folder, "resize.js");
    assert.equal(mac.quit, 0);
    assert.equal(h.said(folder).says, "hero: 8 by 8 pixels to 4 by 4.");
});

test("the driver says why a job could not start", (t) => {
    const h = home(t);
    let folder = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] });
    driver(h, { installed: false }).start(folder, "resize.js");
    assert.match(h.said(folder).problem, /^Studio could not find Adobe Photoshop on this Mac\./);

    folder = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] });
    const refused = driver(h, { allowed: false });
    refused.start(folder, "resize.js");
    assert.match(h.said(folder).problem, /Privacy & Security > Automation, allow Cashel Studio to control Adobe Photoshop/);
    assert.equal(refused.quit, 0);

    // An edit says it on screen, since Studio reads no said.json for it.
    folder = h.job("edit_in_photoshop", { hero: [8, 8, fill(8, 8, RED)] });
    const edit = driver(h, { allowed: false });
    edit.start(folder, "edit.js");
    assert.equal(edit.alerts.length, 1);
    assert.match(edit.alerts[0], /^macOS did not let Studio control Photoshop\./);

    // A folder that isn't absolute, or a job.json that can't be read.
    const lost = driver(h);
    lost.start("jobs/x", "resize.js");
    assert.deepEqual(lost.alerts, ["The picture hand-off is incomplete. Start the tool again from Studio."]);
    folder = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] });
    fs.writeFileSync(path.join(folder, "job.json"), "{");
    const unreadable = driver(h);
    unreadable.start(folder, "resize.js");
    assert.equal(unreadable.alerts.length, 1);
    assert.deepEqual(unreadable.asked, []);
});

test("a job that outlasts macOS's wait is waited for through its answer", (t) => {
    const h = home(t);
    const folder = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] });
    const answer = path.join(folder, "said.json");
    // Photoshop is still working when macOS stops waiting: its answer is
    // hidden until a few seconds later.
    const mac = driver(h, {
        timeOut: true,
        running: true,
        at: { 3: () => fs.renameSync(answer + ".later", answer) },
    });
    const step = h.ps.step;
    h.ps.step = (...args) => {
        const result = step(...args);
        fs.renameSync(answer, answer + ".later");
        return result;
    };
    mac.start(folder, "resize.js");
    assert.equal(mac.clock, 3);
    assert.equal(h.said(folder).says, "hero: 8 by 8 pixels to 4 by 4.");

    // If Photoshop quits first, the job says it stopped.
    const other = h.job("resize_pictures", { hero: [8, 8, fill(8, 8, RED)] });
    const stopped = driver(h, { timeOut: true, running: true, at: { 2: (state) => { state.running = false; } } });
    h.ps.step = (...args) => {
        step(...args);
        fs.rmSync(path.join(other, "said.json"));
        return "done";
    };
    stopped.start(other, "resize.js");
    assert.deepEqual(h.said(other), { problem: "Photoshop stopped before it finished this job." });
});

test("the driver watches the working file and sends each settled save until it closes", (t) => {
    const h = home(t);
    const folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    const psd = path.join(h.work, "hero.psd");
    const later = (seconds) => new Date(Date.now() + seconds * 1000);
    const mac = driver(h, {
        running: true,
        at: {
            // The person paints and saves twice, then closes the file.
            2: () => {
                const doc = h.ps.app.activeDocument;
                paint(doc, BLUE);
                save(h, doc);
                fs.utimesSync(psd, later(2), later(2));
            },
            6: () => {
                assert.deepEqual(pixel(h.back(folder, "hero"), 0, 0), BLUE);
                fs.rmSync(path.join(folder, "back", "hero.png"));
                const doc = h.ps.app.activeDocument;
                paint(doc, [0, 255, 0, 255]);
                save(h, doc);
                fs.utimesSync(psd, later(6), later(6));
                doc.close();
            },
        },
    });
    mac.start(folder, "edit.js");
    assert.deepEqual(pixel(h.back(folder, "hero"), 0, 0), [0, 255, 0, 255]);
    assert.ok(mac.clock >= 6 && mac.clock < 8, String(mac.clock));
    assert.deepEqual(mac.asked.filter((step) => step === "send").length, 2);
    assert.deepEqual(mac.alerts, []);
});

test("a save that could not be sent is not tried again until the next save", (t) => {
    const h = home(t);
    const folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    const psd = path.join(h.work, "hero.psd");
    const later = (seconds) => new Date(Date.now() + seconds * 1000);
    const step = h.ps.step;
    let refuse = true;
    h.ps.step = (...args) => (args[3] === "send" && refuse ? "problem\nThe picture is too big for Studio." : step(...args));
    const mac = driver(h, {
        running: true,
        at: {
            2: () => {
                paint(h.ps.app.activeDocument, BLUE);
                save(h, h.ps.app.activeDocument);
                fs.utimesSync(psd, later(2), later(2));
            },
            12: () => {
                refuse = false;
                const doc = h.ps.app.activeDocument;
                paint(doc, [0, 255, 0, 255]);
                save(h, doc);
                fs.utimesSync(psd, later(12), later(12));
            },
            16: () => h.ps.app.activeDocument.close(),
        },
    });
    mac.start(folder, "edit.js");
    assert.equal(mac.asked.filter((which) => which === "send").length, 2);
    assert.deepEqual(mac.alerts, ["The picture is too big for Studio."]);
    assert.deepEqual(pixel(h.back(folder, "hero"), 0, 0), [0, 255, 0, 255]);
});

test("Edit brings Photoshop forward and shows the open step's message from the driver", (t) => {
    const h = home(t);
    let folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    let mac = driver(h, { running: true, at: { 1: () => h.ps.app.activeDocument.close() } });
    mac.start(folder, "edit.js");
    assert.equal(mac.activated, 1);
    assert.deepEqual(mac.alerts, []);

    // The picture changed in Studio: the message comes after Photoshop opens.
    folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, BLUE), "v2"] });
    mac = driver(h, { running: true, at: { 1: () => h.ps.app.activeDocument.close() } });
    mac.start(folder, "edit.js");
    assert.equal(mac.activated, 1);
    assert.deepEqual(mac.alerts, ["Your earlier Photoshop file doesn't match the picture Studio has now, so it is kept beside this one, with \"previous\" in its name."]);

    // A refused open is shown and nothing is watched.
    folder = h.job("edit_in_photoshop", { a: [4, 4, fill(4, 4, RED)], b: [4, 4, fill(4, 4, RED)] });
    mac = driver(h, { running: true });
    mac.start(folder, "edit.js");
    assert.equal(mac.activated, 0);
    assert.deepEqual(mac.alerts, ["Choose exactly one picture and start this tool again."]);
    assert.deepEqual(h.ps.log.alerts, []);
});

test("the driver stops watching when Photoshop quits", (t) => {
    const h = home(t);
    const folder = h.job("edit_in_photoshop", { hero: [4, 4, fill(4, 4, RED), "v1"] });
    const mac = driver(h, { running: true, at: { 3: (state) => { state.running = false; } } });
    mac.start(folder, "edit.js");
    assert.equal(mac.clock, 3);
    assert.equal(h.back(folder, "hero"), null);
});
