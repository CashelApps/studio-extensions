// Runs a Tiled Bridge job script against a small stand-in for Tiled's
// scripting API, so its checks and changes can be tested without Tiled.
// The stand-in reads and writes maps as plain JSON. It follows Tiled's
// published scripting reference only as far as the script uses it.
//
// node scripts/tiled_job_check.mjs <script> <job folder>
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";

const [script, job] = process.argv.slice(2);

class Layer {
  constructor(name) {
    this.name = name;
    this.properties = {};
  }
  setProperty(name, value) {
    this.properties[name] = value;
  }
}

class TileLayer extends Layer {
  constructor(name) {
    super(name);
    this.isTileLayer = true;
    this.width = 0;
    this.height = 0;
    this.cells = [];
  }
  resize(size, offset) {
    const cells = [];
    for (let y = 0; y < size.height; y += 1) {
      const row = [];
      for (let x = 0; x < size.width; x += 1) {
        const from = this.cells[y - offset.y];
        row.push(from && from[x - offset.x] !== undefined ? from[x - offset.x] : -1);
      }
      cells.push(row);
    }
    this.cells = cells;
    this.width = size.width;
    this.height = size.height;
  }
  edit() {
    const layer = this;
    const pending = [];
    return {
      setTile(x, y, tile, flags) {
        if (x < 0 || y < 0 || x >= layer.width || y >= layer.height || flags !== 0) {
          throw new Error("setTile outside the layer");
        }
        pending.push([x, y, tile === null ? -1 : tile.id]);
      },
      apply() {
        for (const [x, y, id] of pending) {
          layer.cells[y][x] = id;
        }
      },
    };
  }
}

class ObjectGroup extends Layer {
  constructor(name) {
    super(name);
    this.isObjectLayer = true;
    this.objects = [];
  }
  addObject(object) {
    this.objects.push(object);
  }
  removeObject(object) {
    this.objects = this.objects.filter((o) => o !== object);
  }
}

class ImageLayer extends Layer {
  constructor(name) {
    super(name);
    this.isImageLayer = true;
    this.offset = { x: 0, y: 0 };
  }
}

class MapObject {
  constructor(name) {
    this.name = name;
    this.x = 0;
    this.y = 0;
    this.width = 0;
    this.height = 0;
    this.rotation = 0;
    this.polygon = [];
    this.tile = null;
    this.className = "";
    this.properties = {};
  }
  setProperty(name, value) {
    this.properties[name] = value;
  }
}
MapObject.Point = "point";
MapObject.Rectangle = "rectangle";

function readMap(file) {
  const raw = JSON.parse(fs.readFileSync(file, "utf8"));
  const map = {
    width: raw.width,
    height: raw.height,
    tileWidth: raw.tileWidth,
    tileHeight: raw.tileHeight,
    infinite: Boolean(raw.infinite),
    properties: {},
    tilesets: raw.tilesets.map((set) => ({
      name: set.name,
      findTile: (id) => (id < set.tileCount ? { id } : null),
      tileCount: set.tileCount,
    })),
    layers: raw.layers.map((l) => {
      if (l.type === "tiles") {
        const layer = new TileLayer(l.name);
        layer.width = raw.width;
        layer.height = raw.height;
        layer.cells = l.cells;
        return layer;
      }
      if (l.type === "image") {
        const layer = new ImageLayer(l.name);
        layer.offset = l.offset;
        return layer;
      }
      const layer = new ObjectGroup(l.name);
      layer.objects = l.objects.map((o) => Object.assign(new MapObject(o.name), o));
      return layer;
    }),
    setProperty(name, value) {
      this.properties[name] = value;
    },
    addLayer(layer) {
      this.layers.push(layer);
    },
    // As in Tiled 1.10 to 1.12: a map read from a file by a script isn't
    // open in the editor, so it has setSize but refuses resize.
    resize() {
      throw new Error("Resize is currently not supported for detached maps");
    },
    setSize(width, height) {
      this.width = width;
      this.height = height;
    },
  };
  return map;
}

function writeMap(map, file) {
  const raw = {
    width: map.width,
    height: map.height,
    tileWidth: map.tileWidth,
    tileHeight: map.tileHeight,
    infinite: map.infinite,
    properties: map.properties,
    tilesets: map.tilesets.map((s) => ({ name: s.name, tileCount: s.tileCount })),
    layers: map.layers.map((l) =>
      l.isTileLayer
        ? { type: "tiles", name: l.name, cells: l.cells, properties: l.properties }
        : l.isImageLayer
        ? { type: "image", name: l.name, offset: l.offset, properties: l.properties }
        : {
            type: "objects",
            name: l.name,
            properties: l.properties,
            objects: l.objects.map((o) => ({
              name: o.name, x: o.x, y: o.y, width: o.width, height: o.height,
              shape: o.shape, className: o.className, properties: o.properties,
            })),
          },
    ),
  };
  fs.writeFileSync(file, JSON.stringify(raw, null, 1));
  return "";
}

const File = {
  Dirs: 0x001,
  Files: 0x002,
  NoSymLinks: 0x008,
  NoDotAndDotDot: 0x6000,
  Name: 0x00,
  exists: (p) => fs.existsSync(p),
  makePath: (p) => {
    fs.mkdirSync(p, { recursive: true });
    return true;
  },
  remove: (p) => {
    fs.rmSync(p);
    return true;
  },
  copy: (from, to) => {
    fs.mkdirSync(path.dirname(to), { recursive: true });
    fs.copyFileSync(from, to);
    return true;
  },
  directoryEntries: (at, filters) =>
    fs
      .readdirSync(at, { withFileTypes: true })
      .filter((e) => !((filters & File.NoSymLinks) && e.isSymbolicLink()))
      .filter((e) => (e.isFile() && filters & File.Files) || (e.isDirectory() && filters & File.Dirs))
      .map((e) => e.name)
      .sort(),
};

class TextFile {
  constructor(file, mode) {
    this.file = file;
    this.mode = mode;
    this.text = "";
  }
  readAll() {
    return fs.readFileSync(this.file, "utf8");
  }
  write(text) {
    this.text += text;
  }
  commit() {
    fs.writeFileSync(this.file, this.text);
  }
  close() {}
}
TextFile.ReadOnly = "r";
TextFile.WriteOnly = "w";

class BinaryFile {
  constructor(file) {
    this.size = fs.statSync(file).size;
  }
  close() {}
}
BinaryFile.ReadOnly = "r";

const context = vm.createContext({
  tiled: {
    scriptArguments: [job],
    mapFormatForFile: (file) =>
      /\.(tmx|tmj)$/.test(file)
        ? { canRead: true, canWrite: true, read: readMap, write: writeMap }
        : undefined,
  },
  File,
  TextFile,
  BinaryFile,
  MapObject,
  ObjectGroup,
  TileLayer,
  Qt: { size: (width, height) => ({ width, height }), point: (x, y) => ({ x, y }) },
});

try {
  vm.runInContext(fs.readFileSync(script, "utf8"), context, { filename: script });
} catch (error) {
  process.stderr.write(String(error && error.message) + "\n");
  process.exit(1);
}
