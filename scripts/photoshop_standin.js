// A stand-in for Photoshop's ExtendScript engine, for testing the Bridge for
// Photoshop's scripts with Node and no Photoshop.
//
// It gives the scripts the parts of Photoshop's scripting interface they use
// (app, documents, layers, selections, File and Folder, $.evalFile and the
// enumerations) over real files in a scratch folder, with pictures as RGBA
// pixels and real PNG files in and out. Photoshop files (.psd) are kept as
// JSON of the stand-in's own: only the stand-in reads them. It proves the
// scripts' own logic, not Photoshop's behaviour.
"use strict";

const fs = require("fs");
const path = require("path");
const vm = require("vm");
const zlib = require("zlib");

// ------------------------------------------------------------------- PNG

const CRC_TABLE = (() => {
    const table = new Int32Array(256);
    for (let n = 0; n < 256; n += 1) {
        let c = n;
        for (let k = 0; k < 8; k += 1) {
            c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
        }
        table[n] = c;
    }
    return table;
})();

function crc(bytes) {
    let c = -1;
    for (const b of bytes) {
        c = CRC_TABLE[(c ^ b) & 255] ^ (c >>> 8);
    }
    return (c ^ -1) >>> 0;
}

function chunk(type, data) {
    const head = Buffer.alloc(8);
    head.writeUInt32BE(data.length, 0);
    head.write(type, 4, "ascii");
    const tail = Buffer.alloc(4);
    tail.writeUInt32BE(crc(Buffer.concat([head.subarray(4), data])), 0);
    return Buffer.concat([head, data, tail]);
}

function encodePng(width, height, rgba) {
    const ihdr = Buffer.alloc(13);
    ihdr.writeUInt32BE(width, 0);
    ihdr.writeUInt32BE(height, 4);
    ihdr[8] = 8;
    ihdr[9] = 6;
    const raw = Buffer.alloc((width * 4 + 1) * height);
    for (let y = 0; y < height; y += 1) {
        raw[y * (width * 4 + 1)] = 0;
        for (let i = 0; i < width * 4; i += 1) {
            raw[y * (width * 4 + 1) + 1 + i] = Math.max(0, Math.min(255, Math.round(rgba[y * width * 4 + i])));
        }
    }
    return Buffer.concat([
        Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
        chunk("IHDR", ihdr),
        chunk("IDAT", zlib.deflateSync(raw)),
        chunk("IEND", Buffer.alloc(0)),
    ]);
}

function decodePng(bytes) {
    if (bytes.subarray(0, 8).compare(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])) !== 0) {
        throw new Error("not a PNG");
    }
    let at = 8;
    let width = 0;
    let height = 0;
    const data = [];
    while (at < bytes.length) {
        const length = bytes.readUInt32BE(at);
        const type = bytes.toString("ascii", at + 4, at + 8);
        const body = bytes.subarray(at + 8, at + 8 + length);
        if (type === "IHDR") {
            width = body.readUInt32BE(0);
            height = body.readUInt32BE(4);
            if (body[8] !== 8 || body[9] !== 6) {
                throw new Error("the stand-in reads only 8-bit RGBA PNGs");
            }
        } else if (type === "IDAT") {
            data.push(body);
        }
        at += 12 + length;
    }
    const raw = zlib.inflateSync(Buffer.concat(data));
    const rgba = new Float64Array(width * height * 4);
    for (let y = 0; y < height; y += 1) {
        if (raw[y * (width * 4 + 1)] !== 0) {
            throw new Error("the stand-in reads only unfiltered rows");
        }
        for (let i = 0; i < width * 4; i += 1) {
            rgba[y * width * 4 + i] = raw[y * (width * 4 + 1) + 1 + i];
        }
    }
    return { width, height, rgba };
}

// ---------------------------------------------------------------- pixels

function blank(width, height) {
    return new Float64Array(width * height * 4);
}

// `top` over `bottom`, both RGBA with 0 to 255 values, into a new array.
function over(top, bottom, opacity) {
    const out = new Float64Array(bottom.length);
    for (let i = 0; i < bottom.length; i += 4) {
        const ta = (top[i + 3] / 255) * opacity;
        const ba = bottom[i + 3] / 255;
        const a = ta + ba * (1 - ta);
        for (let c = 0; c < 3; c += 1) {
            out[i + c] = a > 0 ? (top[i + c] * ta + bottom[i + c] * ba * (1 - ta)) / a : 0;
        }
        out[i + 3] = a * 255;
    }
    return out;
}

function resample(px, width, height, newWidth, newHeight, nearest) {
    const out = blank(newWidth, newHeight);
    for (let y = 0; y < newHeight; y += 1) {
        for (let x = 0; x < newWidth; x += 1) {
            const sx = ((x + 0.5) * width) / newWidth - 0.5;
            const sy = ((y + 0.5) * height) / newHeight - 0.5;
            for (let c = 0; c < 4; c += 1) {
                let value;
                if (nearest) {
                    const nx = Math.min(width - 1, Math.max(0, Math.floor(((x + 0.5) * width) / newWidth)));
                    const ny = Math.min(height - 1, Math.max(0, Math.floor(((y + 0.5) * height) / newHeight)));
                    value = px[(ny * width + nx) * 4 + c];
                } else {
                    const x0 = Math.max(0, Math.min(width - 1, Math.floor(sx)));
                    const y0 = Math.max(0, Math.min(height - 1, Math.floor(sy)));
                    const x1 = Math.min(width - 1, x0 + 1);
                    const y1 = Math.min(height - 1, y0 + 1);
                    const fx = Math.max(0, Math.min(1, sx - x0));
                    const fy = Math.max(0, Math.min(1, sy - y0));
                    const at = (xx, yy) => px[(yy * width + xx) * 4 + c];
                    value = (at(x0, y0) * (1 - fx) + at(x1, y0) * fx) * (1 - fy) + (at(x0, y1) * (1 - fx) + at(x1, y1) * fx) * fy;
                }
                out[(y * newWidth + x) * 4 + c] = value;
            }
        }
    }
    return out;
}

// --------------------------------------------------------------- the host

function standin(scratch, options = {}) {
    const log = { alerts: [], actions: [], opened: [], evaluated: [] };
    const settings = { version: options.version || "26.1.0" };
    const actions = options.actions || {};

    class UnitValue {
        constructor(value, unit) {
            if (unit !== "px") {
                throw new Error("the stand-in uses pixels only");
            }
            this.value = value;
            this.type = unit;
        }
        as(unit) {
            if (unit !== "px") {
                throw new Error("the stand-in uses pixels only");
            }
            return this.value;
        }
        valueOf() {
            return this.value;
        }
    }

    function plainNumber(value) {
        return value instanceof UnitValue ? value.value : Number(value);
    }

    // File and Folder, over real paths. `Folder(p)` without `new` on a file
    // gives a File, as ExtendScript's does; `new Folder(p)` always gives a
    // Folder, which exists when anything is at its path.
    class File {
        constructor(where) {
            this.fsName = path.resolve(String(where));
            this.encoding = "UTF-8";
            this.lineFeed = "Unix";
            this.handle = null;
        }
        get name() {
            return path.basename(this.fsName);
        }
        get exists() {
            return fs.existsSync(this.fsName) && fs.statSync(this.fsName).isFile();
        }
        get alias() {
            try {
                return fs.lstatSync(this.fsName).isSymbolicLink();
            } catch (error) {
                return false;
            }
        }
        get length() {
            return this.exists ? fs.statSync(this.fsName).size : -1;
        }
        get modified() {
            return new Date(fs.statSync(this.fsName).mtimeMs);
        }
        get parent() {
            return new Folder(path.dirname(this.fsName));
        }
        get fullName() {
            return this.fsName;
        }
        open(mode) {
            try {
                if (mode === "r") {
                    this.handle = { mode, data: fs.readFileSync(this.fsName), at: 0 };
                } else {
                    if (!fs.existsSync(path.dirname(this.fsName))) {
                        return false;
                    }
                    this.handle = { mode, parts: [] };
                }
                return true;
            } catch (error) {
                return false;
            }
        }
        read(count) {
            const h = this.handle;
            const end = count === undefined ? h.data.length : Math.min(h.data.length, h.at + count);
            const part = h.data.subarray(h.at, end);
            h.at = end;
            return this.encoding === "BINARY" ? part.toString("latin1") : part.toString("utf8");
        }
        write(text) {
            this.handle.parts.push(Buffer.from(text, this.encoding === "BINARY" ? "latin1" : "utf8"));
            return true;
        }
        close() {
            if (this.handle && this.handle.mode === "w") {
                fs.writeFileSync(this.fsName, Buffer.concat(this.handle.parts));
            }
            this.handle = null;
            return true;
        }
        remove() {
            try {
                fs.unlinkSync(this.fsName);
                return true;
            } catch (error) {
                return false;
            }
        }
        rename(name) {
            if (name.includes("/")) {
                return false;
            }
            const target = path.join(path.dirname(this.fsName), name);
            if (fs.existsSync(target)) {
                return false;
            }
            try {
                fs.renameSync(this.fsName, target);
                this.fsName = target;
                return true;
            } catch (error) {
                return false;
            }
        }
        copy(target) {
            try {
                fs.copyFileSync(this.fsName, path.resolve(String(target instanceof File ? target.fsName : target)));
                return true;
            } catch (error) {
                return false;
            }
        }
    }

    function Folder(where) {
        const resolved = path.resolve(String(where));
        if (!new.target) {
            if (fs.existsSync(resolved) && fs.statSync(resolved).isFile()) {
                return new File(resolved);
            }
            return new Folder(resolved);
        }
        this.fsName = resolved;
    }
    Object.defineProperty(Folder.prototype, "exists", {
        get() {
            return fs.existsSync(this.fsName);
        },
    });
    Object.defineProperty(Folder.prototype, "alias", {
        get() {
            try {
                return fs.lstatSync(this.fsName).isSymbolicLink();
            } catch (error) {
                return false;
            }
        },
    });

    const DialogModes = { ALL: "ALL", ERROR: "ERROR", NO: "NO" };
    const Units = { PIXELS: "PIXELS", INCHES: "INCHES", CM: "CM" };
    const SaveOptions = { DONOTSAVECHANGES: "DONOTSAVECHANGES", SAVECHANGES: "SAVECHANGES" };
    const DocumentMode = { RGB: "RGB", GRAYSCALE: "GRAYSCALE", INDEXEDCOLOR: "INDEXEDCOLOR" };
    const ChangeMode = { RGB: "RGB" };
    const BitsPerChannelType = { EIGHT: 8, SIXTEEN: 16, THIRTYTWO: 32 };
    const Extension = { LOWERCASE: "LOWERCASE" };
    const AnchorPosition = { MIDDLECENTER: "MIDDLECENTER" };
    const OffsetUndefinedAreas = { WRAPAROUND: "WRAPAROUND" };
    const TrimType = { TRANSPARENT: "TRANSPARENT" };
    const ResampleMethod = {
        BICUBIC: "BICUBIC", BICUBICSMOOTHER: "BICUBICSMOOTHER", BICUBICSHARPER: "BICUBICSHARPER",
        BICUBICAUTOMATIC: "BICUBICAUTOMATIC", BILINEAR: "BILINEAR", NEARESTNEIGHBOR: "NEARESTNEIGHBOR",
        PRESERVEDETAILS: "PRESERVEDETAILS",
    };

    class PNGSaveOptions {}
    class PhotoshopSaveOptions {}

    const documents = [];
    let active = null;
    // Photoshop's ids for documents and layers.
    let lastId = 0;

    class Layer {
        constructor(doc, name, px) {
            lastId += 1;
            this.id = lastId;
            this.doc = doc;
            this.name = name;
            this.px = px;
            this.isBackgroundLayer = false;
            this.visibleFlag = true;
            this.children = null;
        }
        get visible() {
            return this.visibleFlag;
        }
        set visible(value) {
            this.visibleFlag = Boolean(value);
            this.doc.touch();
        }
        get typename() {
            return this.children ? "LayerSet" : "ArtLayer";
        }
        // What this layer shows, the size of its document.
        shown() {
            if (!this.children) {
                return this.px;
            }
            let out = blank(this.doc.w, this.doc.h);
            for (let i = this.children.length - 1; i >= 0; i -= 1) {
                if (this.children[i].visible) {
                    out = over(this.children[i].shown(), out, 1);
                }
            }
            return out;
        }
        duplicate() {
            const copy = new Layer(this.doc, this.name + " copy", Float64Array.from(this.shown()));
            this.doc.list.splice(this.doc.list.indexOf(this), 0, copy);
            this.doc.touch();
            return copy;
        }
        applyOffset(dx, dy, undefinedAreas) {
            if (undefinedAreas !== OffsetUndefinedAreas.WRAPAROUND) {
                throw new Error("the stand-in wraps only");
            }
            dx = plainNumber(dx);
            dy = plainNumber(dy);
            const { w, h } = this.doc;
            const out = blank(w, h);
            for (let y = 0; y < h; y += 1) {
                for (let x = 0; x < w; x += 1) {
                    const tx = (((x + dx) % w) + w) % w;
                    const ty = (((y + dy) % h) + h) % h;
                    for (let c = 0; c < 4; c += 1) {
                        out[(ty * w + tx) * 4 + c] = this.px[(y * w + x) * 4 + c];
                    }
                }
            }
            this.px = out;
            this.doc.touch();
        }
        merge() {
            const list = this.doc.list;
            const at = list.indexOf(this);
            if (at < 0 || at === list.length - 1) {
                throw new Error("nothing below to merge into");
            }
            const below = list[at + 1];
            below.px = over(this.visible ? this.shown() : blank(this.doc.w, this.doc.h), below.shown(), 1);
            below.children = null;
            list.splice(at, 1);
            this.doc.touch();
            return below;
        }
    }

    class Selection {
        constructor(doc) {
            this.doc = doc;
            this.mask = null;
        }
        select(region) {
            const xs = region.map((p) => plainNumber(p[0]));
            const ys = region.map((p) => plainNumber(p[1]));
            const [x0, x1, y0, y1] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
            const { w, h } = this.doc;
            this.mask = new Float64Array(w * h);
            for (let y = 0; y < h; y += 1) {
                for (let x = 0; x < w; x += 1) {
                    if (x + 0.5 >= x0 && x + 0.5 < x1 && y + 0.5 >= y0 && y + 0.5 < y1) {
                        this.mask[y * w + x] = 1;
                    }
                }
            }
        }
        // Two box blurs of the given radius, with nothing selected past the
        // canvas's edge, so a selection fades where it meets the edge, as
        // Photoshop's does.
        feather(radius) {
            const r = Math.max(1, Math.round(plainNumber(radius)));
            const { w, h } = this.doc;
            const blur = (mask, across) => {
                const out = new Float64Array(w * h);
                for (let y = 0; y < h; y += 1) {
                    for (let x = 0; x < w; x += 1) {
                        let sum = 0;
                        for (let d = -r; d <= r; d += 1) {
                            const xx = across ? x + d : x;
                            const yy = across ? y : y + d;
                            if (xx >= 0 && xx < w && yy >= 0 && yy < h) {
                                sum += mask[yy * w + xx];
                            }
                        }
                        out[y * w + x] = sum / (2 * r + 1);
                    }
                }
                return out;
            };
            for (let pass = 0; pass < 2; pass += 1) {
                this.mask = blur(blur(this.mask, true), false);
            }
        }
        clear() {
            const layer = this.doc.activeLayer;
            for (let i = 0; i < this.mask.length; i += 1) {
                layer.px[i * 4 + 3] *= 1 - this.mask[i];
            }
            this.doc.touch();
        }
        deselect() {
            this.mask = null;
        }
    }

    class Document {
        constructor(w, h, list, file) {
            lastId += 1;
            this.id = lastId;
            this.w = w;
            this.h = h;
            this.list = list;
            for (const layer of list) {
                layer.doc = this;
                for (const child of layer.children || []) {
                    child.doc = this;
                }
            }
            this.file = file;
            this.saved = Boolean(file);
            this.mode = DocumentMode.RGB;
            this.bitsPerChannel = BitsPerChannelType.EIGHT;
            this.resolution = 72;
            this.selection = new Selection(this);
            this.active = list[0];
            this.isOpen = true;
            this.label = file ? path.basename(file) : "Untitled";
            documents.push(this);
            active = this;
        }
        touch() {
            this.saved = false;
        }
        check() {
            if (!this.isOpen) {
                throw new Error("the document is closed");
            }
        }
        get name() {
            this.check();
            return this.label;
        }
        get width() {
            this.check();
            return new UnitValue(this.w, "px");
        }
        get height() {
            this.check();
            return new UnitValue(this.h, "px");
        }
        get layers() {
            this.check();
            return this.list;
        }
        get activeLayer() {
            return this.active;
        }
        set activeLayer(layer) {
            this.active = layer;
        }
        get fullName() {
            if (!this.file) {
                throw new Error("the document has not been saved");
            }
            return new File(this.file);
        }
        composite() {
            let out = blank(this.w, this.h);
            for (let i = this.list.length - 1; i >= 0; i -= 1) {
                if (this.list[i].visible) {
                    out = over(this.list[i].shown(), out, 1);
                }
            }
            return out;
        }
        changeMode(mode) {
            this.mode = mode;
        }
        duplicate(name, merged) {
            this.check();
            const list = merged
                ? [new Layer(null, "Layer 0", this.composite())]
                : this.list.map((layer) => copyLayer(layer));
            const doc = new Document(this.w, this.h, list, null);
            doc.label = name || this.label + " copy";
            doc.mode = this.mode;
            doc.bitsPerChannel = this.bitsPerChannel;
            return doc;
        }
        resizeImage(width, height, resolution, method) {
            const w = plainNumber(width);
            const h = plainNumber(height);
            log.resampled = method;
            const each = (layer) => {
                if (layer.children) {
                    layer.children.forEach(each);
                } else {
                    layer.px = resample(layer.px, this.w, this.h, w, h, method === ResampleMethod.NEARESTNEIGHBOR);
                }
            };
            this.list.forEach(each);
            this.w = w;
            this.h = h;
            this.touch();
        }
        resizeCanvas(width, height, anchor) {
            if (anchor !== AnchorPosition.MIDDLECENTER) {
                throw new Error("the stand-in anchors in the middle only");
            }
            const w = plainNumber(width);
            const h = plainNumber(height);
            const ox = Math.floor((w - this.w) / 2);
            const oy = Math.floor((h - this.h) / 2);
            const each = (layer) => {
                if (layer.children) {
                    layer.children.forEach(each);
                    return;
                }
                const out = blank(w, h);
                for (let y = 0; y < h; y += 1) {
                    for (let x = 0; x < w; x += 1) {
                        const sx = x - ox;
                        const sy = y - oy;
                        if (sx >= 0 && sx < this.w && sy >= 0 && sy < this.h) {
                            for (let c = 0; c < 4; c += 1) {
                                out[(y * w + x) * 4 + c] = layer.px[(sy * this.w + sx) * 4 + c];
                            }
                        }
                    }
                }
                layer.px = out;
            };
            this.list.forEach(each);
            this.w = w;
            this.h = h;
            this.touch();
        }
        trim(type) {
            if (type !== TrimType.TRANSPARENT) {
                throw new Error("the stand-in trims see-through edges only");
            }
            const px = this.composite();
            let [x0, y0, x1, y1] = [this.w, this.h, -1, -1];
            for (let y = 0; y < this.h; y += 1) {
                for (let x = 0; x < this.w; x += 1) {
                    if (px[(y * this.w + x) * 4 + 3] > 0) {
                        x0 = Math.min(x0, x);
                        y0 = Math.min(y0, y);
                        x1 = Math.max(x1, x);
                        y1 = Math.max(y1, y);
                    }
                }
            }
            if (x1 < 0) {
                throw new Error("nothing to trim to");
            }
            const w = x1 - x0 + 1;
            const h = y1 - y0 + 1;
            const out = blank(w, h);
            for (let y = 0; y < h; y += 1) {
                for (let x = 0; x < w; x += 1) {
                    for (let c = 0; c < 4; c += 1) {
                        out[(y * w + x) * 4 + c] = px[((y + y0) * this.w + x + x0) * 4 + c];
                    }
                }
            }
            this.list = [new Layer(this, "Layer 0", out)];
            this.w = w;
            this.h = h;
            this.touch();
        }
        saveAs(file, saveOptions, asCopy) {
            this.check();
            const where = file.fsName;
            if (saveOptions instanceof PNGSaveOptions) {
                if (this.bitsPerChannel !== 8 || this.mode !== DocumentMode.RGB) {
                    throw new Error("the stand-in writes 8-bit RGB PNGs only");
                }
                fs.writeFileSync(where, encodePng(this.w, this.h, this.composite()));
            } else if (saveOptions instanceof PhotoshopSaveOptions) {
                fs.writeFileSync(where, JSON.stringify(savedDocument(this)));
            } else {
                throw new Error("unknown save options");
            }
            if (!asCopy) {
                this.file = where;
                this.label = path.basename(where);
                this.saved = true;
            }
        }
        close() {
            this.check();
            this.isOpen = false;
            documents.splice(documents.indexOf(this), 1);
            if (active === this) {
                active = documents[documents.length - 1] || null;
            }
        }
    }

    function copyLayer(layer) {
        const copy = new Layer(null, layer.name, layer.px ? Float64Array.from(layer.px) : null);
        copy.visibleFlag = layer.visibleFlag;
        copy.isBackgroundLayer = layer.isBackgroundLayer;
        if (layer.children) {
            copy.children = layer.children.map(copyLayer);
        }
        return copy;
    }

    function savedLayer(layer) {
        return {
            name: layer.name,
            visible: layer.visibleFlag,
            px: layer.px ? Buffer.from(Uint8ClampedArray.from(layer.px)).toString("base64") : null,
            children: layer.children ? layer.children.map(savedLayer) : null,
        };
    }

    function savedDocument(doc) {
        return { standinPsd: 1, width: doc.w, height: doc.h, layers: doc.list.map(savedLayer) };
    }

    function loadedLayer(saved) {
        const layer = new Layer(null, saved.name, saved.px ? Float64Array.from(Buffer.from(saved.px, "base64")) : null);
        layer.visibleFlag = saved.visible;
        if (saved.children) {
            layer.children = saved.children.map(loadedLayer);
        }
        return layer;
    }

    // A Photoshop file of the stand-in's own, for tests to make.
    function writePsd(where, width, height, layers) {
        fs.writeFileSync(where, JSON.stringify({
            standinPsd: 1,
            width,
            height,
            layers: layers.map(function saved(layer) {
                return {
                    name: layer.name,
                    visible: layer.visible !== false,
                    px: layer.px ? Buffer.from(Uint8ClampedArray.from(layer.px)).toString("base64") : null,
                    children: layer.children ? layer.children.map(saved) : null,
                };
            }),
        }));
    }

    function open(file) {
        const where = file.fsName;
        log.opened.push(path.basename(where));
        for (const doc of documents) {
            if (doc.file === where) {
                active = doc;
                return doc;
            }
        }
        const bytes = fs.readFileSync(where);
        if (where.endsWith(".png")) {
            const png = decodePng(bytes);
            let opaque = true;
            for (let i = 3; i < png.rgba.length; i += 4) {
                opaque = opaque && png.rgba[i] === 255;
            }
            const layer = new Layer(null, opaque ? "Background" : "Layer 0", png.rgba);
            layer.isBackgroundLayer = opaque;
            return new Document(png.width, png.height, [layer], where);
        }
        const saved = JSON.parse(bytes.toString("utf8"));
        if (saved.standinPsd !== 1) {
            throw new Error("not a stand-in Photoshop file");
        }
        return new Document(saved.width, saved.height, saved.layers.map(loadedLayer), where);
    }

    const app = {
        get version() {
            return settings.version;
        },
        displayDialogs: DialogModes.ALL,
        preferences: { rulerUnits: Units.INCHES },
        documents,
        get activeDocument() {
            if (!active) {
                throw new Error("no document is open");
            }
            return active;
        },
        set activeDocument(doc) {
            doc.check();
            active = doc;
        },
        open,
        doAction(action, set) {
            log.actions.push([set, action, app.displayDialogs]);
            const play = actions[set + "/" + action];
            if (!play) {
                throw new Error("The command \"Play\" is not currently available.");
            }
            play(active, standinApi);
        },
    };

    const context = {
        app,
        File,
        Folder,
        UnitValue,
        DialogModes,
        Units,
        SaveOptions,
        DocumentMode,
        ChangeMode,
        BitsPerChannelType,
        Extension,
        AnchorPosition,
        OffsetUndefinedAreas,
        TrimType,
        ResampleMethod,
        PNGSaveOptions,
        PhotoshopSaveOptions,
        alert(message) {
            log.alerts.push(String(message));
        },
    };
    context.$ = {
        evalFile(file) {
            log.evaluated.push(path.basename(file.fsName));
            const source = fs.readFileSync(file.fsName, "utf8");
            return vm.runInContext(source, sandbox, { filename: file.fsName });
        },
        sleep() {},
        getenv() {
            return "";
        },
    };
    const sandbox = vm.createContext(context);
    // ExtendScript has no JSON object: take Node's away so a script that
    // used it would fail here.
    vm.runInContext("delete this.JSON; this.JSON = undefined;", sandbox);

    // Runs one step as the driver's "do javascript" does: the loader with
    // the helper, the tool script, the job folder and the step's name.
    function step(helper, script, job, which, began) {
        const loader = "var cashelArguments = arguments; $.evalFile(new File(cashelArguments[0])); $.evalFile(new File(cashelArguments[1]));";
        sandbox.arguments = began === undefined ? [helper, script, job, which] : [helper, script, job, which, began];
        return String(vm.runInContext(loader, sandbox));
    }

    // Runs `code` in the stand-in's engine, as a script Photoshop ran.
    function evaluate(code) {
        return vm.runInContext(code, sandbox);
    }

    const standinApi = {
        evaluate,
        app,
        log,
        settings,
        documents,
        step,
        Layer,
        Document,
        writePsd,
        encodePng,
        decodePng,
        open,
        scratch,
    };
    return standinApi;
}

module.exports = { standin, encodePng, decodePng, over };
