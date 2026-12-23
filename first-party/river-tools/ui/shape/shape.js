// River Tools' own page: the river drawn as if cut across, with handles to
// drag, over the ground along its path. The page draws and asks; the
// plugin's tools read the ground and carve, exactly as its buttons and the
// assistant run them.

(() => {
  "use strict";

  const SVG = "http://www.w3.org/2000/svg";
  const byId = (id) => document.getElementById(id);

  // The river's shape: each number's default, range and step, as
  // carve_river's input says.
  const SHAPE = {
    width: { start: 6, least: 1, most: 60, step: 0.5, label: "Width at the spring", unit: "metres" },
    mouth_width: { start: 12, least: 1, most: 120, step: 0.5, label: "Width at the mouth", unit: "metres" },
    depth: { start: 1.5, least: 0.3, most: 12, step: 0.1, label: "Depth", unit: "metres" },
    banks: { start: 15, least: 5, most: 70, step: 1, label: "Bank slope", unit: "degrees" },
  };

  // The most of the check's findings listed here; Check has the rest.
  const MOST_LISTED = 6;

  const shape = {};
  let river = null; // The last check: { path, profile, findings }.
  let held = null; // The handle being dragged, with the scale it began at.
  let busy = false;

  const metres = (n) => `${Number(n.toFixed(1))} m`;

  /** `value` in `key`'s range, on its step. */
  function fitted(key, value) {
    const { least, most, step } = SHAPE[key];
    if (!Number.isFinite(value)) return shape[key];
    const stepped = Math.round(value / step) * step;
    return Number(Math.min(most, Math.max(least, stepped)).toFixed(2));
  }

  function part(name, attributes, words) {
    const made = document.createElementNS(SVG, name);
    for (const [key, value] of Object.entries(attributes)) made.setAttribute(key, String(value));
    if (words !== undefined) made.textContent = words;
    return made;
  }

  // Across the river.

  /** How metres sit on the picture. Kept still while a handle is dragged. */
  function scale(width) {
    const rise = Math.max(0.8, shape.depth * 0.6);
    const run = rise / Math.tan((shape.banks * Math.PI) / 180);
    const half = Math.max(shape.width, shape.mouth_width) / 2 + run + 1;
    const across = (width - 48) / (half * 2);
    const down = Math.min(across * 12, Math.max(across, 86 / shape.depth, 1));
    return { across, down: Math.min(down, 150 / (shape.depth + rise)), rise, middle: width / 2, water: 76 };
  }

  /** The outline of a river `wide` metres across: its banks and its bed. */
  function outline(at, wide, run) {
    const x = (m) => at.middle + m * at.across;
    const half = wide / 2;
    const top = at.water - at.rise * at.down;
    // A curve through the bed's middle at the river's depth.
    const bed = at.water + shape.depth * 2 * at.down;
    return {
      top,
      left: x(-half - run),
      banks: `L ${x(-half - run)} ${top} L ${x(-half)} ${at.water} Q ${at.middle} ${bed} ${x(half)} ${at.water} L ${x(half + run)} ${top}`,
      water: `M ${x(-half)} ${at.water} Q ${at.middle} ${bed} ${x(half)} ${at.water} Z`,
    };
  }

  function handle(key, way, x, y) {
    const { least, most, label, unit } = SHAPE[key];
    const made = part("g", {
      class: held?.key === key ? "handle held" : "handle",
      "data-key": key,
      "data-way": way,
      role: "slider",
      tabindex: 0,
      "aria-label": label,
      "aria-valuemin": least,
      "aria-valuemax": most,
      "aria-valuenow": shape[key],
      "aria-valuetext": `${shape[key]} ${unit}`,
      "aria-orientation": way === "down" ? "vertical" : "horizontal",
      transform: `translate(${x} ${y})`,
    });
    made.append(part("circle", { class: "reach", r: 18 }), part("circle", { class: "dot", r: 7 }));
    return made;
  }

  function drawBed() {
    const bed = byId("bed");
    const width = bed.clientWidth;
    if (!width) return;
    const height = bed.clientHeight;
    const at = held?.at ?? scale(width);
    const run = at.rise / Math.tan((shape.banks * Math.PI) / 180);
    const spring = outline(at, shape.width, run);
    const mouth = outline(at, shape.mouth_width, run);
    const focused = document.activeElement?.getAttribute?.("data-key");
    bed.setAttribute("viewBox", `0 0 ${width} ${height}`);
    bed.replaceChildren(
      part("path", { class: "land", d: `M -4 ${height + 4} L -4 ${spring.top} ${spring.banks} L ${width + 4} ${spring.top} L ${width + 4} ${height + 4} Z` }),
      part("path", { class: "water", d: spring.water }),
      part("path", { class: "mouth", d: mouth.banks.replace("L", "M") }),
      part("text", { x: at.middle, y: at.water - 10, "text-anchor": "middle" }, `${metres(shape.width)} wide, ${metres(shape.depth)} deep`),
      handle("banks", "across", spring.left, spring.top),
      handle("width", "across", at.middle + (shape.width / 2) * at.across, at.water),
      handle("depth", "down", at.middle, at.water + shape.depth * at.down),
    );
    // Drawing again replaces the handle the person is on, so it keeps the keys.
    if (focused && bed.querySelector(`[data-key="${focused}"]`)) bed.querySelector(`[data-key="${focused}"]`).focus();
    const taller = at.down / at.across;
    byId("scale").textContent = taller > 1.1 ? `Drawn ${taller.toFixed(1)} times taller than it is.` : "";
    for (const key of Object.keys(SHAPE)) {
      const field = byId(key);
      if (document.activeElement !== field) field.value = shape[key];
    }
  }

  /** Sets one number, and keeps it once the person lets go of it. */
  function set(key, value, keep) {
    const next = fitted(key, value);
    const changed = next !== shape[key];
    shape[key] = next;
    drawBed();
    if (keep && cashel.values[key] !== next) {
      cashel.setValue(key, next).catch((error) => note(error.message, "bad"));
      tell();
    }
    return changed;
  }

  function dragged(event) {
    const box = byId("bed").getBoundingClientRect();
    const across = (event.clientX - box.left - held.at.middle) / held.at.across;
    const down = (event.clientY - box.top - held.at.water) / held.at.down;
    if (held.key === "width") return Math.abs(across) * 2;
    if (held.key === "depth") return down;
    // The bank from the water's edge up to the handle.
    const run = Math.max(0.01, Math.abs(across) - shape.width / 2);
    return (Math.atan(held.at.rise / run) * 180) / Math.PI;
  }

  function wireBed() {
    const bed = byId("bed");
    bed.addEventListener("pointerdown", (event) => {
      const key = event.target.closest?.(".handle")?.getAttribute("data-key");
      if (!key || event.button !== 0) return;
      event.preventDefault();
      held = { key, at: scale(bed.clientWidth) };
      bed.setPointerCapture(event.pointerId);
      drawBed();
      bed.querySelector(`[data-key="${key}"]`).focus();
    });
    bed.addEventListener("pointermove", (event) => {
      if (held) set(held.key, dragged(event), false);
    });
    const letGo = () => {
      if (!held) return;
      const { key } = held;
      held = null;
      set(key, shape[key], true);
    };
    bed.addEventListener("pointerup", letGo);
    bed.addEventListener("pointercancel", letGo);
    bed.addEventListener("keydown", (event) => {
      const key = event.target.closest?.(".handle")?.getAttribute("data-key");
      if (!key) return;
      const { least, most, step } = SHAPE[key];
      const next = {
        ArrowRight: shape[key] + step,
        ArrowUp: shape[key] + step,
        ArrowLeft: shape[key] - step,
        ArrowDown: shape[key] - step,
        PageUp: shape[key] + step * 10,
        PageDown: shape[key] - step * 10,
        Home: least,
        End: most,
      }[event.key];
      if (next === undefined) return;
      event.preventDefault();
      set(key, next, true);
    });
    for (const key of Object.keys(SHAPE)) {
      byId(key).addEventListener("change", (event) => {
        set(key, event.target.valueAsNumber, true);
        event.target.value = shape[key];
      });
    }
  }

  // Along the river.

  function drawGround() {
    const profile = river?.profile ?? [];
    byId("ground").hidden = profile.length < 2;
    const list = byId("findings");
    const findings = river?.findings ?? [];
    list.replaceChildren(
      ...findings.slice(0, MOST_LISTED).map((finding) => {
        const line = document.createElement("li");
        line.textContent = finding.message;
        return line;
      }),
    );
    if (findings.length > MOST_LISTED) {
      const more = document.createElement("li");
      more.textContent = `And ${findings.length - MOST_LISTED} more, on Check.`;
      list.append(more);
    }
    if (profile.length < 2) return;
    const svg = byId("profile");
    const width = svg.clientWidth;
    const height = svg.clientHeight;
    if (!width) return;
    const long = profile[profile.length - 1][0];
    const heights = profile.map((point) => point[1]);
    const low = Math.min(...heights);
    const high = Math.max(...heights, low + 1);
    const x = (m) => 8 + (m / long) * (width - 16);
    const y = (m) => 24 + ((high - m) / (high - low)) * (height - 60);
    const line = profile.map(([m, h]) => `${x(m)} ${y(h)}`).join(" L ");
    svg.setAttribute("viewBox", `0 0 ${width} ${height}`);
    svg.replaceChildren(
      part("line", { class: "grid", x1: 8, x2: width - 8, y1: y(high), y2: y(high) }),
      part("line", { class: "grid", x1: 8, x2: width - 8, y1: y(low), y2: y(low) }),
      part("path", { class: "land", d: `M ${x(0)} ${height - 20} L ${line} L ${x(long)} ${height - 20} Z` }),
      part("text", { x: 8, y: y(high) - 6 }, metres(high)),
      part("text", { x: width - 14, y: y(low) + 14, "text-anchor": "end" }, metres(low)),
      part("text", { x: 8, y: height - 6 }, "Spring"),
      part("text", { x: width - 8, y: height - 6, "text-anchor": "end" }, `Mouth, ${metres(long)} along`),
    );
    findings.slice(0, MOST_LISTED).forEach((finding, i) => {
      if (typeof finding.along !== "number") return;
      const mark = part("g", {
        class: `mark ${finding.rule === "falls" ? "falls" : "uphill"}`,
        transform: `translate(${x(finding.along)} ${y(heightAt(finding.along)) - 11})`,
      });
      mark.append(part("circle", { r: 8 }), part("text", { y: 4, "text-anchor": "middle" }, i + 1));
      svg.append(mark);
    });
    const cross = part("line", { class: "cross", y1: 20, y2: height - 20, visibility: "hidden" });
    svg.append(cross);
    svg.onpointermove = (event) => {
      const along = Math.min(long, Math.max(0, ((event.clientX - svg.getBoundingClientRect().left - 8) / (width - 16)) * long));
      cross.setAttribute("x1", x(along));
      cross.setAttribute("x2", x(along));
      cross.setAttribute("visibility", "visible");
      byId("here").textContent = `${metres(along)} along, the ground is at ${metres(heightAt(along))}.`;
    };
    svg.onpointerleave = () => {
      cross.setAttribute("visibility", "hidden");
      byId("here").textContent = "";
    };
  }

  /** The ground's height `along` metres down the river. */
  function heightAt(along) {
    const { profile } = river;
    const next = profile.findIndex(([m]) => m >= along);
    if (next <= 0) return profile[next < 0 ? profile.length - 1 : 0][1];
    const [a, from] = profile[next - 1];
    const [b, to] = profile[next];
    return from + ((to - from) * (along - a)) / Math.max(0.001, b - a);
  }

  const list = (value) => (Array.isArray(value) ? value : []);

  function note(words, tone) {
    const at = byId("note");
    at.textContent = words;
    at.className = tone ? `cashel-${tone}` : "cashel-quiet";
  }

  /** What the page shows, for the assistant. */
  function tell() {
    const found = river ? `${byId("found").textContent} ` : "";
    cashel.say(
      `${found}The shape set here: ${metres(shape.width)} wide at the spring, ${metres(shape.mouth_width)} at the mouth, ${metres(shape.depth)} deep, banks at ${shape.banks} degrees.`,
    );
  }

  /** Runs one of the plugin's tools, one at a time. */
  async function ask(tool, input) {
    busy = true;
    byId("carve").disabled = true;
    byId("read").disabled = true;
    try {
      return await cashel.run(tool, input);
    } finally {
      busy = false;
      byId("carve").disabled = false;
      byId("read").disabled = false;
    }
  }

  async function readGround() {
    if (busy) return;
    try {
      const ran = await ask("check_river", { profile: true });
      const answer = ran.answer ?? {};
      river = { path: list(answer.path), profile: list(answer.profile), findings: list(answer.findings) };
      byId("found").textContent = answer.summary ?? ran.said;
    } catch (error) {
      river = null;
      byId("found").textContent = error.message;
    }
    drawGround();
    tell();
  }

  async function carve() {
    if (busy) return;
    const input = { ...shape };
    if (river?.path.length >= 2) input.path = river.path;
    note("Carving.");
    try {
      const ran = await ask("carve_river", input);
      cashel.toast(ran.said, "good");
      note("Carved. To change this river, undo it first: carving again digs deeper.");
    } catch (error) {
      note(error.message, "bad");
      return;
    }
    await readGround();
  }

  function takeValues() {
    const kept = cashel.values;
    for (const [key, { start }] of Object.entries(SHAPE)) {
      shape[key] = typeof kept[key] === "number" ? kept[key] : (shape[key] ?? start);
      shape[key] = fitted(key, shape[key]);
    }
  }

  wireBed();
  byId("read").addEventListener("click", readGround);
  byId("carve").addEventListener("click", carve);
  takeValues();
  drawBed();
  cashel.on("size", () => {
    drawBed();
    drawGround();
  });
  cashel.on("values", () => {
    if (held) return;
    takeValues();
    drawBed();
  });
  cashel.ready.then(() => {
    takeValues();
    drawBed();
    if (cashel.game) readGround();
    else byId("found").textContent = "Open a game to read its ground.";
  });
})();
