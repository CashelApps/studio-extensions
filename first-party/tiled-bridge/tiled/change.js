// Change a level in Tiled, hidden, from the changes the tool was called with.
// Studio starts this script with `tiled --evaluate change.js <job folder>`.
// It checks the whole hand-off before it touches a file, copies the level's
// folder from out/ to back/, makes the changes there and saves the level in
// its own format, so Studio reads it back onto the same objects.

const MOST_FILES = 128;
const MOST_DEPTH = 16;
const MOST_CHANGES = 256;
const MOST_SIDE = 4096;
const MOST_CELLS = 65536;
const MOST_PROPERTIES = 64;
const MOST_TEXT = 4096;
const LEVELS = ["tmx", "tmj"];
const KEEP = ["tmx", "tmj", "tsx", "tsj", "png", "jpg", "jpeg", "bmp", "gif", "webp"];

let problem = null;

function stop(reason) {
  problem = reason;
  throw new Error(reason);
}

function check(ok, reason) {
  if (!ok) {
    stop(reason || "The level hand-off is incomplete. Start the tool again from Studio.");
  }
}

function normalized(path) {
  return typeof path === "string" ? path.replace(/\\/g, "/").replace(/\/+$/, "") : "";
}

const args = tiled.scriptArguments || [];
const folder = normalized(args.length > 0 ? args[args.length - 1] : "");
const named = folder.match(/^(.*)\/jobs\/([0-9a-f]{24})$/);

function join(a, b) {
  return a + "/" + b;
}

function plain(value) {
  return typeof value === "string" && value.length <= 64 && /^[A-Za-z0-9_-]+$/.test(value);
}

// A path inside the level's folder: plain parts, never up, never hidden.
function plainPath(path) {
  if (typeof path !== "string" || path.length === 0 || path.length > 400) {
    return false;
  }
  const parts = path.split("/");
  if (parts.length > MOST_DEPTH) {
    return false;
  }
  for (const part of parts) {
    if (part.length === 0 || part.charAt(0) === "." || /[\\:\u0000-\u001f\u007f]/.test(part)) {
      return false;
    }
  }
  return true;
}

function ending(path) {
  const dot = path.lastIndexOf(".");
  return dot < 0 ? "" : path.slice(dot + 1).toLowerCase();
}

function readText(path, most) {
  check(File.exists(path), "Studio's job file is missing. Start the tool again.");
  const sized = new BinaryFile(path, BinaryFile.ReadOnly);
  const size = sized.size;
  sized.close();
  check(size <= most, "Studio's job file is larger than expected. Start the tool again.");
  const file = new TextFile(path, TextFile.ReadOnly);
  const text = file.readAll();
  file.close();
  return text;
}

function writeSaid(value) {
  const file = new TextFile(join(folder, "said.json"), TextFile.WriteOnly);
  file.write(JSON.stringify(value));
  file.commit();
}

function loadJob() {
  check(named !== null, "Start this tool from Studio with its assigned job folder.");
  const job = JSON.parse(readText(join(folder, "job.json"), 2097152));
  check(job !== null && typeof job === "object" && job.layout === 1 && job.job === named[2]
    && job.plugin === "cashel.tiled-bridge" && job.tool === "change_level_in_tiled"
    && job.way === "job" && plain(job.game) && job.arguments !== null
    && typeof job.arguments === "object" && Array.isArray(job.objects));
  check(job.objects.length === 1, "Choose exactly one level and start this tool again.");
  const item = job.objects[0];
  check(item !== null && typeof item === "object" && item.kind === "level" && plain(item.asset)
    && item.link === job.game + "/" + item.asset && typeof item.name === "string");
  const out = "out/" + item.asset + "/";
  const back = "back/" + item.asset + "/";
  check(typeof item.file === "string" && item.file.indexOf(out) === 0);
  const level = item.file.slice(out.length);
  check(plainPath(level) && item.back === back + level,
    "The level's place in its folder isn't one Studio hands out. Start the tool again.");
  check(LEVELS.indexOf(ending(level)) >= 0,
    "This level isn't a Tiled map. Use Edit in LDtk for an LDtk project.");
  check(File.exists(join(folder, item.file)), "Studio's level is missing. Start the tool again.");
  return { job: job, item: item, level: level, out: join(folder, out.slice(0, -1)), back: join(folder, back.slice(0, -1)) };
}

// Copy the level's own files from out/<asset>/ to back/<asset>/, so the
// paths the level names to its tilesets and pictures stay inside its folder.
function copyFolder(from, to) {
  let count = 0;
  const plainEntries = File.NoSymLinks | File.NoDotAndDotDot;
  const walk = function (here, depth) {
    check(depth <= MOST_DEPTH, "The level's folder is deeper than Studio sends.");
    const at = join(from, here);
    for (const name of File.directoryEntries(at, File.Files | plainEntries, File.Name)) {
      const rel = here === "." ? name : here + "/" + name;
      if (name.charAt(0) === "." || KEEP.indexOf(ending(name)) < 0) {
        continue;
      }
      check(plainPath(rel), "The level's folder holds a name Studio doesn't send.");
      count += 1;
      check(count <= MOST_FILES, "The level's folder has more files than Studio sends.");
      File.makePath(here === "." ? to : join(to, here));
      if (File.exists(join(to, rel))) {
        File.remove(join(to, rel));
      }
      check(File.copy(join(from, rel), join(to, rel)), "Tiled couldn't copy the level's files.");
    }
    for (const name of File.directoryEntries(at, File.Dirs | plainEntries, File.Name)) {
      if (name.charAt(0) !== ".") {
        walk(here === "." ? name : here + "/" + name, depth + 1);
      }
    }
  };
  File.makePath(to);
  walk(".", 1);
}

function whole(value, least, most, what) {
  check(typeof value === "number" && value % 1 === 0 && value >= least && value <= most,
    what + " must be a whole number from " + least + " to " + most + ".");
  return value;
}

function number(value, what) {
  check(typeof value === "number" && isFinite(value) && Math.abs(value) <= 1048576,
    what + " must be a number of cells.");
  return value;
}

function text(value, what) {
  check(typeof value === "string" && value.length > 0 && value.length <= MOST_TEXT
    && !/[\u0000-\u0008\u000b-\u001f\u007f]/.test(value), what + " must be plain text.");
  return value;
}

function allLayers(map) {
  const found = [];
  const walk = function (list) {
    for (const layer of list) {
      found.push(layer);
      if (layer.isGroupLayer) {
        walk(layer.layers);
      }
    }
  };
  walk(map.layers);
  return found;
}

function layerNamed(map, name, kind) {
  text(name, "layer");
  const matches = allLayers(map).filter(function (layer) { return layer.name === name; });
  check(matches.length > 0, "The level has no layer named " + name + ".");
  check(matches.length === 1, "The level has more than one layer named " + name + ". Rename one in Tiled first.");
  const layer = matches[0];
  if (kind === "tiles") {
    check(layer.isTileLayer, name + " isn't a tile layer.");
  } else if (kind === "objects") {
    check(layer.isObjectLayer, name + " isn't an object layer.");
  }
  return layer;
}

function objectNamed(layer, name) {
  text(name, "object");
  const matches = layer.objects.filter(function (object) { return object.name === name; });
  check(matches.length > 0, layer.name + " has no object named " + name + ".");
  check(matches.length === 1, layer.name + " has more than one object named " + name + ". Rename one in Tiled first.");
  return matches[0];
}

function tilesetNamed(map, name) {
  const sets = map.tilesets;
  check(sets.length > 0, "The level has no tileset to draw tiles from. Add one in Tiled first.");
  if (name === undefined) {
    return sets[0];
  }
  text(name, "tileset");
  const matches = sets.filter(function (set) { return set.name === name; });
  check(matches.length === 1, "The level has no single tileset named " + name + ".");
  return matches[0];
}

function tileOf(set, id) {
  if (id === -1) {
    return null;
  }
  whole(id, 0, 1048575, "tile");
  const tile = set.findTile(id);
  check(tile !== null, set.name + " has no tile " + id + ".");
  return tile;
}

function setProperties(target, properties) {
  if (properties === undefined) {
    return;
  }
  check(properties !== null && typeof properties === "object" && !Array.isArray(properties),
    "properties must be names with values.");
  const names = Object.keys(properties);
  check(names.length <= MOST_PROPERTIES, "Set at most " + MOST_PROPERTIES + " properties at once.");
  for (const name of names) {
    text(name, "A property's name");
    const value = properties[name];
    check(typeof value === "boolean" || (typeof value === "number" && isFinite(value))
      || (typeof value === "string" && value.length <= MOST_TEXT),
      "A property's value must be text, a number, true or false.");
    target.setProperty(name, value);
  }
}

function fits(layer, x, y, width, height) {
  check(x >= 0 && y >= 0 && x + width <= layer.width && y + height <= layer.height,
    "The cells fall outside " + layer.name + ", which is " + layer.width + " by " + layer.height
    + ". Resize the level first.");
}

// The smallest upright box, in pixels, around everything an object draws.
function boxOf(object) {
  const shaped = (object.polygon || []).length > 0;
  const corners = shaped ? object.polygon : [
    { x: 0, y: 0 }, { x: object.width, y: 0 },
    { x: 0, y: object.height }, { x: object.width, y: object.height }
  ];
  // A tile stands on its place, so it reaches up from it, not down.
  const lift = object.tile ? object.height : 0;
  const turn = object.rotation * Math.PI / 180;
  const box = { left: Infinity, top: Infinity, right: -Infinity, bottom: -Infinity };
  for (const corner of corners) {
    const up = corner.y - lift;
    const x = object.x + corner.x * Math.cos(turn) - up * Math.sin(turn);
    const y = object.y + corner.x * Math.sin(turn) + up * Math.cos(turn);
    box.left = Math.min(box.left, x);
    box.right = Math.max(box.right, x);
    box.top = Math.min(box.top, y);
    box.bottom = Math.max(box.bottom, y);
  }
  return box;
}

// Shift every object on a layer, then remove those wholly outside the map.
// Gives back how many went.
function moveObjects(layer, right, down, width, height) {
  let gone = 0;
  for (const object of layer.objects.slice()) {
    object.x += right;
    object.y += down;
    const box = boxOf(object);
    if (box.right < 0 || box.bottom < 0 || box.left > width || box.top > height) {
      layer.removeObject(object);
      gone += 1;
    }
  }
  return gone;
}

const said = [];

const doers = {
  set_tiles: function (map, change) {
    const layer = layerNamed(map, change.layer, "tiles");
    const set = tilesetNamed(map, change.tileset);
    const x = whole(change.x, 0, MOST_SIDE, "x");
    const y = whole(change.y, 0, MOST_SIDE, "y");
    const rows = change.rows;
    check(Array.isArray(rows) && rows.length > 0 && rows.length <= 256, "rows must list 1 to 256 rows of tiles.");
    let widest = 0;
    let cells = 0;
    for (const row of rows) {
      check(Array.isArray(row) && row.length <= 256, "Each row lists at most 256 tiles.");
      widest = Math.max(widest, row.length);
      cells += row.length;
    }
    check(cells <= MOST_CELLS, "Set at most " + MOST_CELLS + " cells at once.");
    fits(layer, x, y, widest, rows.length);
    const edit = layer.edit();
    rows.forEach(function (row, down) {
      row.forEach(function (id, across) {
        edit.setTile(x + across, y + down, tileOf(set, id), 0);
      });
    });
    edit.apply();
    said.push("set " + cells + " cells on " + layer.name);
  },
  fill: function (map, change) {
    const layer = layerNamed(map, change.layer, "tiles");
    const set = tilesetNamed(map, change.tileset);
    const x = whole(change.x, 0, MOST_SIDE, "x");
    const y = whole(change.y, 0, MOST_SIDE, "y");
    const width = whole(change.width, 1, MOST_SIDE, "width");
    const height = whole(change.height, 1, MOST_SIDE, "height");
    check(width * height <= MOST_CELLS, "Fill at most " + MOST_CELLS + " cells at once.");
    fits(layer, x, y, width, height);
    const tile = tileOf(set, change.tile);
    const edit = layer.edit();
    for (let down = 0; down < height; down += 1) {
      for (let across = 0; across < width; across += 1) {
        edit.setTile(x + across, y + down, tile, 0);
      }
    }
    edit.apply();
    said.push((tile === null ? "cleared " : "filled ") + width * height + " cells on " + layer.name);
  },
  add_object: function (map, change) {
    const layer = layerNamed(map, change.layer, "objects");
    const name = text(change.name, "name");
    check(layer.objects.filter(function (o) { return o.name === name; }).length === 0,
      layer.name + " already has an object named " + name + ". Choose another name.");
    const object = new MapObject(name);
    object.x = number(change.x, "x") * map.tileWidth;
    object.y = number(change.y, "y") * map.tileHeight;
    if (change.width === undefined && change.height === undefined) {
      object.shape = MapObject.Point;
    } else {
      object.shape = MapObject.Rectangle;
      object.width = number(change.width, "width") * map.tileWidth;
      object.height = number(change.height, "height") * map.tileHeight;
      check(object.width > 0 && object.height > 0, "width and height must be more than 0 cells.");
    }
    if (change.class !== undefined) {
      object.className = text(change.class, "class");
    }
    setProperties(object, change.properties);
    layer.addObject(object);
    said.push("added " + name + " to " + layer.name);
  },
  move_object: function (map, change) {
    const layer = layerNamed(map, change.layer, "objects");
    const object = objectNamed(layer, change.name);
    object.x = number(change.x, "x") * map.tileWidth;
    object.y = number(change.y, "y") * map.tileHeight;
    said.push("moved " + object.name);
  },
  remove_object: function (map, change) {
    const layer = layerNamed(map, change.layer, "objects");
    const object = objectNamed(layer, change.name);
    layer.removeObject(object);
    said.push("removed " + change.name + " from " + layer.name);
  },
  set_property: function (map, change) {
    let target = map;
    let where = "the level";
    if (change.layer !== undefined) {
      const layer = layerNamed(map, change.layer);
      target = layer;
      where = layer.name;
      if (change.name !== undefined) {
        check(layer.isObjectLayer, layer.name + " isn't an object layer.");
        target = objectNamed(layer, change.name);
        where = change.name;
      }
    } else {
      check(change.name === undefined, "Name the object's layer as well as the object.");
    }
    setProperties(target, change.properties);
    said.push("set properties on " + where);
  },
  add_layer: function (map, change) {
    const name = text(change.layer, "layer");
    check(allLayers(map).filter(function (l) { return l.name === name; }).length === 0,
      "The level already has a layer named " + name + ".");
    check(allLayers(map).length < 256, "The level already has 256 layers.");
    let layer;
    if (change.kind === "objects") {
      layer = new ObjectGroup(name);
    } else {
      check(change.kind === "tiles", "kind must be tiles or objects.");
      check(!map.infinite, "Add tile layers to an infinite map in Tiled itself.");
      layer = new TileLayer(name);
      layer.resize(Qt.size(map.width, map.height), Qt.point(0, 0));
    }
    map.addLayer(layer);
    said.push("added the layer " + name);
  },
  resize: function (map, change) {
    check(!map.infinite, "An infinite map grows by itself. Resize a fixed map only.");
    const width = whole(change.width, 1, MOST_SIDE, "width");
    const height = whole(change.height, 1, MOST_SIDE, "height");
    check(width * height <= 262144, "A level may have at most 262,144 cells.");
    const x = change.x === undefined ? 0 : whole(change.x, -MOST_SIDE, MOST_SIDE, "x");
    const y = change.y === undefined ? 0 : whole(change.y, -MOST_SIDE, MOST_SIDE, "y");
    // Tiled's own map.resize refuses a map that isn't open in its editor, so
    // each layer is resized by itself, the way that one would.
    const right = map.tileWidth * x;
    const down = map.tileHeight * y;
    let gone = 0;
    for (const layer of allLayers(map)) {
      if (layer.isTileLayer) {
        layer.resize(Qt.size(width, height), Qt.point(x, y));
      } else if (layer.isObjectLayer) {
        gone += moveObjects(layer, right, down, map.tileWidth * width, map.tileHeight * height);
      } else if (layer.isImageLayer) {
        layer.offset = Qt.point(layer.offset.x + right, layer.offset.y + down);
      }
    }
    map.setSize(width, height);
    said.push("resized the level to " + width + " by " + height + " cells" +
      (gone > 0 ? " and removed " + gone + (gone === 1 ? " object" : " objects") + " outside it" : ""));
  }
};

let ok = true;
try {
  const loaded = loadJob();
  const changes = loaded.job.arguments.changes;
  check(Array.isArray(changes) && changes.length > 0 && changes.length <= MOST_CHANGES,
    "List 1 to " + MOST_CHANGES + " changes.");
  for (const change of changes) {
    check(change !== null && typeof change === "object" && doers.hasOwnProperty(change.do),
      "Each change says what to do: " + Object.keys(doers).join(", ") + ".");
  }
  copyFolder(loaded.out, loaded.back);
  const path = join(loaded.back, loaded.level);
  const format = tiled.mapFormatForFile(path);
  check(format !== undefined && format !== null && format.canRead && format.canWrite,
    "Tiled can't read this level's format.");
  const map = format.read(path);
  check(map !== null && map !== undefined, "Tiled couldn't open the level.");
  for (const change of changes) {
    doers[change.do](map, change);
  }
  const failed = format.write(map, path);
  check(!failed, "Tiled couldn't save the level: " + failed);
  const label = String(loaded.item.name).replace(/[\u0000-\u001f]/g, " ");
  writeSaid({ says: label + ": " + said.join("; ") + "." });
} catch (error) {
  ok = false;
}

if (!ok) {
  const message = problem || "Check the level and allow Tiled to read and write this Studio job.";
  try {
    writeSaid({ problem: message });
  } catch (ignored) {
    // The job folder can't be written: Studio reports the missing answer.
  }
  throw new Error(message);
}
