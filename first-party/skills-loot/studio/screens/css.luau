-- The style sheet every screen of the plugin shares, before a look is put on
-- it: where everything sits and how it moves. Every colour, corner, edge
-- and font is a `--rpg-` variable, which the looks set (`looks.luau`) and a
-- game's own style sheet may set again.
--
-- Sizes are in `em` of one text size worked out from the window's height,
-- so a screen keeps its shape on a laptop, a wide monitor and a TV, and the
-- smallest words can be read from a sofa.
return [==[
.rpg { position: absolute; inset: 0; font-size: clamp(12px, min(2.42vh, 4.4vw), 72px); line-height: 1.3; font-family: var(--rpg-font); color: var(--rpg-ink); }
.rpg-tab, .rpg-key, .rpg-x, .rpg-plus, .rpg-node, .rpg-spot, .rpg-call { margin: 0; padding: 0; border: 0; background: transparent; color: inherit; font-family: inherit; font-size: 1em; line-height: 1.3; text-align: center; cursor: pointer; }
.rpg b { font-weight: var(--rpg-bold); }

.rpg-ic { display: block; width: 1em; height: 1em; color: var(--c, currentColor); }
.rpg-ic .m { fill: currentColor; }
.rpg-ic .d { fill: rgba(0, 0, 0, 0.32); }
.rpg-ic .l { fill: rgba(255, 255, 255, 0.5); }
.rpg-ic .f { fill: rgba(255, 255, 255, 0.16); }
.rpg-ic .a { fill: #d9a94e; }
.rpg-ic .w { fill: #8a5b36; }
.rpg-ic .h { fill: #17110d; }
.rpg-ic .p { fill: #e9d9b4; }
.rpg-ic .n { fill: #6fae52; }
.rpg-ic .g { fill: rgba(210, 230, 245, 0.28); }
.rpg-ic .s, .rpg-ic .t, .rpg-ic .u, .rpg-ic .k { fill: none; stroke: currentColor; }
.rpg-ic .t { stroke: rgba(0, 0, 0, 0.32); }
.rpg-ic .u { stroke: rgba(255, 255, 255, 0.5); }
.rpg-ic .k { stroke: #d9a94e; }
.rpg-ic .e { fill-rule: evenodd; }
.rpg-pic { display: block; width: 78%; height: 78%; object-fit: contain; }

.rpg-title { margin: 0; font-family: var(--rpg-title-font); font-size: 1.5em; line-height: 1.1; color: var(--rpg-title); letter-spacing: var(--rpg-title-space); text-transform: var(--rpg-title-case); font-weight: var(--rpg-title-weight); }
.rpg-head { display: flex; align-items: center; justify-content: space-between; gap: 0.6em; font-family: var(--rpg-title-font); color: var(--rpg-head); letter-spacing: var(--rpg-title-space); text-transform: var(--rpg-title-case); font-weight: var(--rpg-title-weight); }
.rpg-row { flex: 0 0 auto; display: flex; align-items: center; justify-content: space-between; gap: 0.6em; }
.rpg-dim { color: var(--rpg-dim); }
.rpg-good { color: var(--rpg-good); }
.rpg-bad { color: var(--rpg-bad); }
.rpg-fill { flex: 1 1 0; min-width: 0; }
.rpg-line { flex: 0 0 auto; height: var(--rpg-edge-wide); background: var(--rpg-edge); margin: 0.5em 0; }

.rpg-menu { display: flex; align-items: center; justify-content: center; padding: 5vh 5vw; background: var(--rpg-scrim); animation: rpg-in 0.16s ease-out; }
.rpg-win { position: relative; display: flex; flex-direction: column; width: 100%; max-width: 70em; height: 100%; max-height: 37.4em; background: var(--rpg-panel); border: var(--rpg-edge-wide) solid var(--rpg-edge); border-radius: var(--rpg-round); box-shadow: var(--rpg-shadow); animation: rpg-rise 0.22s cubic-bezier(0.2, 0.9, 0.3, 1.05); }
.rpg-top { position: relative; flex: 0 0 auto; display: flex; align-items: center; gap: 0.9em; padding: 0.8em 1.1em 0.7em; }
.rpg-crest { position: relative; flex: 0 0 auto; display: flex; align-items: center; justify-content: center; width: 3.1em; height: 3.1em; background: var(--rpg-slot); border: var(--rpg-edge-wide) solid var(--rpg-accent); border-radius: var(--rpg-round-crest); }
.rpg-crest .rpg-ic { width: 2em; height: 2em; }
.rpg-who { flex: 1 1 0; min-width: 0; display: flex; flex-direction: column; gap: 0.25em; }
.rpg-under { display: flex; align-items: center; gap: 0.7em; white-space: nowrap; }
.rpg-body { position: relative; flex: 1 1 0; min-height: 0; display: flex; gap: 0.9em; padding: 0 1.1em 1.1em; }
.rpg-card { display: flex; flex-direction: column; min-height: 0; min-width: 0; padding: 0.7em 0.8em; background: var(--rpg-card); border: var(--rpg-edge-wide) solid var(--rpg-card-edge); border-radius: var(--rpg-round-small); }
.rpg-scroll { flex: 1 1 0; min-height: 0; overflow-y: auto; }

.rpg-tabs { display: flex; gap: 0.35em; }
.rpg-tab { position: relative; display: flex; align-items: center; flex: 0 0 auto; padding: 0.4em 0.9em; white-space: nowrap; color: var(--rpg-dim); background: var(--rpg-key); border: var(--rpg-edge-wide) solid var(--rpg-key-edge); border-radius: var(--rpg-round-small); font-family: var(--rpg-title-font); letter-spacing: var(--rpg-title-space); text-transform: var(--rpg-title-case); font-weight: var(--rpg-title-weight); transition: color 0.12s, background-color 0.12s, border-color 0.12s; }
.rpg-tab.on, .rpg-tab[selected] { color: var(--rpg-accent-ink); background: var(--rpg-accent); border-color: var(--rpg-accent); }
.rpg-tab .rpg-ic { flex: 0 0 auto; width: 1.15em; height: 1.15em; margin-right: 0.4em; }
.rpg-tab.on .rpg-ic, .rpg-tab[selected] .rpg-ic { color: currentColor; }
.rpg-badge { display: inline-block; min-width: 1.45em; margin-left: 0.45em; padding: 0 0.35em; font-family: var(--rpg-font); line-height: 1.4; letter-spacing: 0; text-transform: none; color: var(--rpg-hot-ink); background: var(--rpg-hot); border-radius: 1em; font-weight: var(--rpg-bold); text-align: center; }
.rpg-purse { display: flex; align-items: center; gap: 0.35em; font-weight: var(--rpg-bold); }
.rpg-purse .rpg-ic { width: 1.3em; height: 1.3em; }
.rpg-key { display: inline-flex; white-space: nowrap; align-items: center; justify-content: center; gap: 0.5em; padding: 0.35em 0.9em; font-family: var(--rpg-font); font-weight: 400; letter-spacing: 0; text-transform: none; color: var(--rpg-ink); background: var(--rpg-key); border: var(--rpg-edge-wide) solid var(--rpg-key-edge); border-radius: var(--rpg-round-small); box-shadow: var(--rpg-key-shadow); transition: transform 0.08s, background-color 0.12s, border-color 0.12s; }
.rpg-key.go { color: var(--rpg-accent-ink); background: var(--rpg-accent); border-color: var(--rpg-accent); font-weight: var(--rpg-bold); }
.rpg-key.off { opacity: 0.45; }
.rpg-x { flex: 0 0 auto; width: 2.4em; height: 2.4em; display: flex; align-items: center; justify-content: center; background: var(--rpg-key); border: var(--rpg-edge-wide) solid var(--rpg-key-edge); border-radius: var(--rpg-round-small); }
.rpg-x svg { width: 1em; height: 1em; }
.rpg-x path { fill: none; stroke: currentColor; stroke-width: 3; stroke-linecap: round; }
.rpg button:hover, .rpg button:focus { border-color: var(--rpg-focus); }
.rpg button:focus { outline: 0.13em solid var(--rpg-focus); outline-offset: 0.08em; }
.rpg button:active { transform: translateY(0.08em); }
.rpg-hint { display: inline-block; min-width: 1.5em; padding: 0 0.3em; border: var(--rpg-edge-wide) solid currentColor; border-radius: 0.3em; text-align: center; opacity: 0.85; }

.rpg-slot { position: relative; width: 3.5em; height: 3.5em; background: var(--rpg-slot); border: var(--rpg-edge-wide) solid var(--rpg-slot-edge); border-radius: var(--rpg-round-slot); box-shadow: var(--rpg-slot-shadow); }
.rpg-slot[over] { border-color: var(--rpg-focus); background: var(--rpg-slot-over); }
.rpg-thing { --r: var(--rpg-slot-edge); --r-a: transparent; position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; border-radius: var(--rpg-round-slot); background: radial-gradient(circle at 50% 115%, var(--r-a), transparent 78%); box-shadow: inset 0 0 0 var(--rpg-edge-wide) var(--r); transition: background-color 0.1s; }
.rpg-thing .rpg-ic { width: 2.5em; height: 2.5em; filter: drop-shadow(0 0.09em 0.07em rgba(0, 0, 0, 0.55)); }
.rpg-thing[dragging] { transform: translate(var(--c-drag-x), var(--c-drag-y)) scale(1.12) rotate(-4deg); background: var(--rpg-slot-over); z-index: 5; }
.rpg-thing:hover, .rpg-thing:focus { background-color: var(--rpg-slot-over); outline: 0.13em solid var(--rpg-focus); }
.rpg-many { position: absolute; right: 0.22em; bottom: 0; font-weight: var(--rpg-bold); color: #ffffff; text-shadow: 0 0.06em 0.12em #000000, 0 0 0.2em #000000; }
.rpg-empty { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; opacity: 0.22; color: var(--rpg-ink); }
.rpg-empty .rpg-ic { --c: currentColor; width: 2em; height: 2em; }
.rpg-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(3.5em, 1fr)); gap: 0.4em; padding: 0.15em; }
.rpg-grid .rpg-slot { width: auto; height: auto; aspect-ratio: 1; }

.rpg-main { display: contents; }
.rpg-self { flex: 0 0 21em; }
.rpg-stats { flex: 1 1 0; min-height: 0; display: flex; flex-direction: column; }
.rpg-bag, .rpg-chest { flex: 1 1 0; }
.rpg-tip { flex: 0 0 18.5em; }
.rpg-tip-in { flex: 1 1 0; min-height: 0; display: flex; flex-direction: column; }
.rpg-tip-none { flex: 1 1 0; display: flex; align-items: center; justify-content: center; padding: 0 1em; text-align: center; }
.rpg-plan { display: grid; grid-template-columns: minmax(0, 1fr) 19.5em; grid-template-rows: minmax(0, 1fr) auto; }
.rpg-plan .rpg-trees { grid-column: 1; grid-row: 1 / 3; }
.rpg-plan .rpg-tip { grid-column: 2; grid-row: 1; }
.rpg-plan .rpg-loadout { grid-column: 2; grid-row: 2; }

.rpg-doll { position: relative; flex: 0 0 auto; display: grid; grid-template-columns: 3.5em minmax(0, 1fr) 3.5em; gap: 0.4em; }
.rpg-doll .rpg-on:nth-child(even) { grid-column: 1; }
.rpg-doll .rpg-on:nth-child(odd) { grid-column: 3; }
.rpg-figure { grid-column: 2; position: relative; display: flex; align-items: center; justify-content: center; min-width: 0; min-height: 11em; overflow: hidden; }
.rpg-figure .rpg-ic { width: 8.5em; height: 8.5em; opacity: 0.9; filter: drop-shadow(0 0.3em 0.3em rgba(0, 0, 0, 0.45)); }
.rpg-figure .rpg-live { position: absolute; inset: 0; width: 100%; height: 100%; }
.rpg-stat { display: flex; align-items: center; gap: 0.5em; min-height: 1.75em; padding: 0.1em 0.3em; border-radius: 0.3em; }
.rpg-stat .rpg-ic { flex: 0 0 auto; width: 1.25em; height: 1.25em; }
.rpg-stat b { font-weight: var(--rpg-bold); }
.rpg-stat:hover, .rpg-stat:focus { background: var(--rpg-slot-over); }
.rpg-plus { flex: 0 0 auto; width: 1.2em; height: 1.2em; font-size: 1.35em; color: var(--rpg-accent-ink); background: var(--rpg-accent); border: var(--rpg-edge-wide) solid transparent; border-radius: var(--rpg-round-small); font-weight: var(--rpg-bold); line-height: 1em; }

.rpg-tip-top { display: flex; align-items: center; gap: 0.7em; }
.rpg-tip-top .rpg-slot { flex: 0 0 auto; }
.rpg-tip-name { font-family: var(--rpg-title-font); font-size: 1.12em; line-height: 1.15; color: var(--r, var(--rpg-title)); font-weight: var(--rpg-bold); }
.rpg-tip-line { display: flex; align-items: flex-start; gap: 0.45em; }
.rpg-tip-line::before { content: ""; flex: 0 0 auto; width: 0.36em; height: 0.36em; margin-top: 0.47em; background: var(--rpg-accent); transform: rotate(45deg); }
.rpg-tip-more { margin-top: 0.35em; color: var(--rpg-dim); font-style: italic; }
.rpg-tip-worth { margin-top: 0.35em; color: var(--rpg-dim); }
.rpg-tip .rpg-head { margin-top: 0.35em; }
.rpg-does { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4em; margin-top: 0.6em; }

.rpg-trees { flex: 1 1 0; }
.rpg-trees .rpg-tabs { flex: 1 1 0; min-width: 0; flex-wrap: wrap; }
.rpg-spend { color: var(--rpg-head); }
.rpg-tree { position: relative; flex: 1 1 0; min-height: 0; overflow: auto; }
.rpg-tree-about { margin: 0; padding: 0.4em 0 0.3em; text-align: center; }
.rpg-board { position: relative; margin: 0 auto; }
.rpg-wires { position: absolute; left: 0; top: 0; width: 100%; height: 100%; }
.rpg-wires path { fill: none; stroke: var(--rpg-wire); stroke-width: 0.16; }
.rpg-wires path.lit { stroke: var(--c); stroke-width: 0.2; }
.rpg-node { position: absolute; width: 3.6em; height: 3.6em; margin: -1.8em 0 0 -1.8em; display: flex; align-items: center; justify-content: center; background: var(--rpg-slot); border: var(--rpg-edge-wide) solid var(--rpg-slot-edge); border-radius: var(--rpg-round-node); box-shadow: var(--rpg-slot-shadow); transition: border-color 0.15s, transform 0.12s; }
.rpg-node .rpg-ic { width: 2.4em; height: 2.4em; margin-top: -0.35em; opacity: 0.35; filter: grayscale(1); transition: opacity 0.2s; }
.rpg-node.can { border-color: var(--rpg-accent); animation: rpg-call 1.6s ease-in-out 3; }
.rpg-node.can .rpg-ic { opacity: 0.8; filter: grayscale(0.35); }
.rpg-node.has { border-color: var(--c); background: var(--rpg-slot-over); }
.rpg-node.has .rpg-ic { opacity: 1; filter: drop-shadow(0 0.09em 0.07em rgba(0, 0, 0, 0.55)); }
.rpg-node:hover { transform: scale(1.06); }
.rpg-held { position: absolute; inset: -0.35em; border-radius: var(--rpg-round-node); opacity: 0; }
.rpg-node[holding] .rpg-held { opacity: 0.65; background: conic-gradient(var(--c) calc(var(--c-hold) * 360deg), transparent calc(var(--c-hold) * 360deg)); }
.rpg-rank { position: absolute; left: 50%; bottom: -0.7em; transform: translateX(-50%); padding: 0 0.4em; color: var(--rpg-ink); background: var(--rpg-tag); border: var(--rpg-edge-wide) solid var(--rpg-slot-edge); border-radius: 0.5em; white-space: nowrap; line-height: 1.25; }
.rpg-node.has .rpg-rank { border-color: var(--c); }
.rpg-node.full .rpg-rank { color: var(--rpg-accent-ink); background: var(--rpg-accent); }

.rpg-loadout { flex: 0 0 auto; gap: 0.5em; }
.rpg-loadout .rpg-hot { padding-top: 0.5em; justify-content: flex-start; flex-wrap: wrap; row-gap: 0.9em; }
.rpg-spares { display: flex; flex-wrap: wrap; gap: 0.4em; min-height: 2.1em; padding: 0.35em; border: var(--rpg-edge-wide) dashed var(--rpg-slot-edge); border-radius: var(--rpg-round-slot); }
.rpg-spare-hint { flex: 1 1 auto; align-self: center; text-align: center; }
.rpg-spares[over] { border-color: var(--rpg-focus); background: var(--rpg-slot-over); }
.rpg-spares .rpg-thing { position: relative; inset: auto; width: 2.9em; height: 2.9em; background: var(--rpg-slot); }
.rpg-spares .rpg-thing .rpg-ic { width: 2.1em; height: 2.1em; }

.rpg-pick { display: flex; flex-wrap: wrap; align-items: stretch; justify-content: center; gap: 1em; margin: 0 1.1em 1.1em; padding: 0.5em 0 0; flex: 0 1 auto; min-height: 0; overflow-y: auto; }
.rpg-class { position: relative; flex: 1 1 14em; max-width: 21em; display: flex; flex-direction: column; align-items: center; gap: 0.5em; padding: 1.1em 1em 1em; background: var(--rpg-card); border: var(--rpg-edge-wide) solid var(--rpg-card-edge); border-radius: var(--rpg-round-small); text-align: center; transition: transform 0.16s, border-color 0.16s; }
.rpg-class:hover { transform: translateY(-0.4em); border-color: var(--c); }
.rpg-class > .rpg-crest { width: 6.4em; height: 6.4em; border-color: var(--c); }
.rpg-class > .rpg-crest .rpg-ic { width: 4.2em; height: 4.2em; }
.rpg-ask { align-items: center; }
.rpg-win-pick { height: auto; max-height: min(37.4em, 90vh); }
.rpg-about { flex: 1 1 auto; }
.rpg-kit { display: flex; justify-content: center; gap: 0.4em; }
.rpg-meters { width: 100%; display: flex; flex-direction: column; gap: 0.2em; }
.rpg-meter { display: flex; align-items: center; gap: 0.5em; }
.rpg-meter span { flex: 0 0 5.2em; text-align: left; color: var(--rpg-dim); }
.rpg-meter div { flex: 1 1 0; height: 0.55em; background: var(--rpg-track); border-radius: var(--rpg-round-bar); overflow: hidden; }
.rpg-meter i { display: block; height: 100%; background: var(--c); border-radius: var(--rpg-round-bar); }

.rpg-hud { --rpg-lift: 0vh; color: var(--rpg-hud-ink); }
.rpg-dock { position: absolute; left: 50%; bottom: calc(4.5vh + var(--rpg-lift)); transform: translateX(-50%); display: flex; align-items: flex-end; gap: 0.7em; }
.rpg-mid { display: flex; flex-direction: column; align-items: stretch; gap: 0.45em; }
.rpg-hot { display: flex; justify-content: center; gap: 0.45em; }
.rpg-spot { position: relative; width: 3.6em; height: 3.6em; display: flex; align-items: center; justify-content: center; background: var(--rpg-hud-slot); border: var(--rpg-edge-wide) solid var(--rpg-hud-edge); border-radius: var(--rpg-round-slot); box-shadow: var(--rpg-hud-shadow); }
.rpg-spot .rpg-ic { width: 2.5em; height: 2.5em; filter: drop-shadow(0 0.08em 0.06em rgba(0, 0, 0, 0.6)); }
.rpg-spot.short .rpg-ic { opacity: 0.35; filter: grayscale(0.8); }
.rpg-spot.ready { animation: rpg-ready 0.35s ease-out; }
.rpg-sweep { position: absolute; inset: 0; border-radius: var(--rpg-round-slot); background: conic-gradient(transparent var(--at), rgba(4, 6, 10, 0.78) var(--at)); }
.rpg-count { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; font-size: 1.35em; font-weight: var(--rpg-bold); color: #ffffff; text-shadow: 0 0 0.25em #000000, 0 0.06em 0.1em #000000; }
.rpg-cap { position: absolute; left: 50%; top: -0.7em; transform: translateX(-50%); min-width: 1.4em; padding: 0 0.3em; color: var(--rpg-hud-ink); background: var(--rpg-tag); border: var(--rpg-edge-wide) solid var(--rpg-hud-edge); border-radius: 0.4em; line-height: 1.2; text-align: center; white-space: nowrap; }

.rpg-gauges { display: flex; gap: 0.45em; }
.rpg-grow { display: flex; align-items: center; gap: 0.4em; }
.rpg-bar { position: relative; height: 1.5em; background: var(--rpg-track); border: var(--rpg-edge-wide) solid var(--rpg-hud-edge); border-radius: var(--rpg-round-bar); box-shadow: var(--rpg-hud-shadow); overflow: hidden; }
.rpg-bar-ghost, .rpg-bar-fill { position: absolute; left: 0; top: 0; bottom: 0; width: var(--f); border-radius: var(--rpg-round-bar); }
.rpg-bar-ghost { background: rgba(255, 255, 255, 0.55); transition: width 0.5s ease-in 0.25s; }
.rpg-bar-fill { background: var(--rpg-bar); transition: width 0.14s ease-out; }
.rpg-bar-n { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; font-weight: var(--rpg-bold); line-height: 1; color: #ffffff; text-shadow: 0 0.05em 0.1em #000000, 0 0 0.25em #000000; }
.rpg-orb { position: relative; flex: 0 0 auto; width: 6.6em; height: 6.6em; }
.rpg-glass { position: absolute; inset: 0.5em; border-radius: 50%; overflow: hidden; background: radial-gradient(circle at 50% 35%, #2a2320, #0b0807 75%); }
.rpg-juice { position: absolute; left: 0; right: 0; bottom: 0; height: var(--f); background: radial-gradient(ellipse 80% 60% at 50% 0, rgba(255, 255, 255, 0.42), transparent), linear-gradient(var(--c), var(--c-deep)); transition: height 0.3s ease-out; }
.rpg-shine { position: absolute; inset: 0.5em; border-radius: 50%; background: radial-gradient(ellipse 34% 22% at 36% 22%, rgba(255, 255, 255, 0.75), transparent), radial-gradient(circle at 50% 50%, transparent 58%, rgba(0, 0, 0, 0.6)); }
.rpg-rim { position: absolute; inset: 0; width: 100%; height: 100%; }
.rpg-orb-n { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; font-size: 1.15em; font-weight: var(--rpg-bold); color: #ffffff; text-shadow: 0 0.06em 0.12em #000000, 0 0 0.3em #000000; }
.rpg-hp { --c: #d5382f; --c-deep: #6b120f; }
.rpg-low { animation: rpg-low 0.8s ease-in-out infinite; }
.rpg-xp { position: relative; height: 0.55em; background: var(--rpg-track); border: var(--rpg-edge-wide) solid var(--rpg-hud-edge); border-radius: var(--rpg-round-bar); overflow: hidden; }
.rpg-xp div { height: 100%; width: var(--f); background: var(--rpg-xp); transition: width 0.4s ease-out; }
.rpg-medal { position: relative; flex: 0 0 auto; box-sizing: border-box; min-width: 2.4em; height: 2.4em; padding: 0 0.3em; display: flex; align-items: center; justify-content: center; font-family: var(--rpg-title-font); font-size: 1.1em; font-weight: var(--rpg-bold); color: var(--rpg-accent-ink); background: var(--rpg-accent); border: var(--rpg-edge-wide) solid var(--rpg-hud-edge); border-radius: var(--rpg-round-crest); }
.rpg-buffs { display: flex; justify-content: center; gap: 0.4em; }
.rpg-buff { position: relative; display: flex; align-items: center; gap: 0.3em; padding: 0.1em 0.5em 0.1em 0.2em; background: var(--rpg-tag); border: var(--rpg-edge-wide) solid var(--c); border-radius: 0.9em; }
.rpg-buff .rpg-ic { width: 1.3em; height: 1.3em; }

.rpg-coin { display: flex; align-items: center; gap: 0.35em; padding: 0 0.8em 0 0.5em; font-weight: var(--rpg-bold); background: var(--rpg-tag); border: var(--rpg-edge-wide) solid var(--rpg-hud-edge); border-radius: var(--rpg-round-slot); }
.rpg-coin .rpg-ic { width: 1.5em; height: 1.5em; }
.rpg-lit { font-weight: var(--rpg-bold); color: #ffffff; text-shadow: 0 0.05em 0.12em #000000, 0 0 0.35em #000000; }
.rpg-calls { position: absolute; right: 4.5vw; bottom: 4.5vh; display: flex; gap: 0.5em; }
.rpg-calls.top_left, .rpg-calls.top_right { bottom: auto; top: 4.5vh; }
.rpg-calls.top_left, .rpg-calls.bottom_left { right: auto; left: 4.5vw; flex-direction: row-reverse; }
.rpg-call { position: relative; width: 3em; height: 3em; display: flex; align-items: center; justify-content: center; background: var(--rpg-hud-slot); border: var(--rpg-edge-wide) solid var(--rpg-hud-edge); border-radius: var(--rpg-round-slot); box-shadow: var(--rpg-hud-shadow); }
.rpg-call .rpg-ic { --c: var(--rpg-hud-ink); width: 1.9em; height: 1.9em; }
.rpg-call .rpg-badge { position: absolute; right: -0.6em; top: -0.7em; margin: 0; }
.rpg-call .rpg-cap { top: auto; bottom: -0.8em; }
.rpg-call.new { animation: rpg-call 1.6s ease-in-out 3; }

.rpg-news { position: absolute; right: 4.5vw; bottom: calc(34vh + var(--rpg-lift)); display: flex; align-items: center; gap: 0.6em; padding: 0.4em 1em 0.4em 0.4em; background: var(--rpg-toast); border: var(--rpg-edge-wide) solid var(--r); border-radius: var(--rpg-round-small); box-shadow: var(--rpg-hud-shadow); animation: rpg-slide 0.28s cubic-bezier(0.2, 0.9, 0.3, 1.1); }
.rpg-news .rpg-thing { position: relative; width: 2.8em; height: 2.8em; }
.rpg-news .rpg-thing .rpg-ic { width: 2em; height: 2em; }
.rpg-news b { color: var(--r); }
.rpg-rose { position: absolute; left: 0; right: 0; top: 17vh; display: flex; flex-direction: column; align-items: center; animation: rpg-rose 3.2s ease-out both; }
.rpg-rose-word { white-space: nowrap; padding: 0 1.2em; font-family: var(--rpg-title-font); font-size: 3em; line-height: 1.15; font-weight: var(--rpg-bold); letter-spacing: 0.12em; color: var(--rpg-rose); text-shadow: 0 0.05em 0.1em rgba(0, 0, 0, 0.8), 0 0 0.6em var(--rpg-rose-glow); }
.rpg-rose-rule { width: 22em; height: 0.12em; background: linear-gradient(90deg, transparent, var(--rpg-rose), transparent); margin: 0.3em 0; animation: rpg-rule 0.6s ease-out both; }
.rpg-rose-more { padding: 0.1em 0.9em; font-weight: var(--rpg-bold); color: #ffffff; text-shadow: 0 0.05em 0.12em #000000, 0 0 0.35em #000000; }

.rpg-pin { position: absolute; left: var(--c-at-x); top: var(--c-at-y); white-space: nowrap; }
.rpg-pin[unseen] { display: none; }
.rpg-hit { transform: translate(-50%, -100%); }
.rpg-hit b { display: block; font-size: 1.15em; font-weight: var(--rpg-bold); color: #ffffff; text-shadow: 0 0.07em 0.02em #000000, 0 0 0.2em #000000; animation: rpg-pop 0.8s ease-out both; }
.rpg-hit.crit b { font-size: 1.75em; color: #ffd54a; }
.rpg-hit.heal b { color: #7df08e; }
.rpg-foe { transform: translate(-50%, -100%); display: flex; align-items: center; gap: 0.3em; }
.rpg-foe b { min-width: 1.5em; padding: 0 0.3em; font-weight: var(--rpg-bold); text-align: center; color: var(--rpg-hud-ink); background: var(--rpg-tag); border: var(--rpg-edge-wide) solid var(--rpg-hud-edge); border-radius: 0.4em; line-height: 1.2; }
.rpg-foe .rpg-bar { width: 5.4em; height: 0.75em; --rpg-bar: linear-gradient(#f0705c, #b02a22); }
.rpg-drop { transform: translate(-50%, -100%); padding: 0.05em 0.6em; font-weight: var(--rpg-bold); color: var(--r); background: var(--rpg-tag); border: var(--rpg-edge-wide) solid var(--r); border-radius: 0.4em; animation: rpg-in 0.3s ease-out; }
.rpg-opens { transform: translate(-50%, -100%); display: flex; align-items: center; gap: 0.5em; padding: 0.1em 0.7em 0.1em 0.3em; font-weight: var(--rpg-bold); color: var(--rpg-hud-ink); background: var(--rpg-tag); border: var(--rpg-edge-wide) solid var(--rpg-hud-edge); border-radius: 0.4em; animation: rpg-in 0.2s ease-out; }
.rpg-opens .rpg-cap { position: static; transform: none; border-color: var(--rpg-accent); }
.rpg-opens.off { opacity: 0.75; }
.rpg-cast { position: absolute; left: 50%; bottom: 24vh; transform: translateX(-50%); width: 14em; text-align: center; }
.rpg-cast .rpg-bar { height: 0.8em; --rpg-bar: var(--rpg-accent); }
.rpg-cast .rpg-bar-fill { transition: none; }

@keyframes rpg-in { from { opacity: 0; } to { opacity: 1; } }
@keyframes rpg-rise { from { opacity: 0; transform: translateY(1.4em) scale(0.985); } to { opacity: 1; transform: translateY(0) scale(1); } }
@keyframes rpg-slide { from { opacity: 0; transform: translateX(3em); } to { opacity: 1; transform: translateX(0); } }
@keyframes rpg-rose { 0% { opacity: 0; transform: scale(1.35); } 9% { opacity: 1; transform: scale(1); } 82% { opacity: 1; transform: scale(1); } 100% { opacity: 0; transform: translateY(-1.2em) scale(1); } }
@keyframes rpg-rule { from { width: 0; } to { width: 22em; } }
@keyframes rpg-pop { 0% { opacity: 0; transform: translateY(0.5em) scale(0.5); } 14% { opacity: 1; transform: translateY(0) scale(1.25); } 26% { transform: translateY(-0.15em) scale(1); } 70% { opacity: 1; transform: translateY(-0.9em) scale(1); } 100% { opacity: 0; transform: translateY(-1.5em) scale(0.95); } }
@keyframes rpg-call { 0% { box-shadow: 0 0 0 0 var(--rpg-focus-soft); } 70% { box-shadow: 0 0 0 0.55em transparent; } 100% { box-shadow: 0 0 0 0.55em transparent; } }
@keyframes rpg-ready { 0% { transform: scale(1.18); } 100% { transform: scale(1); } }
@keyframes rpg-low { 0%, 100% { opacity: 1; } 50% { opacity: 0.55; } }

@media (max-height: 30em) {
  .rpg-class { gap: 0.35em; padding: 0.7em 1em; }
  .rpg-class > .rpg-crest { width: 4.6em; height: 4.6em; }
  .rpg-class > .rpg-crest .rpg-ic { width: 3.1em; height: 3.1em; }
}
@media (orientation: portrait) {
  .rpg-menu { padding: 3vh 4vw; }
  .rpg-win { max-height: 94vh; }
  .rpg-top { flex-wrap: wrap; }
  .rpg-top .rpg-who { flex: 1 1 calc(100% - 7.8em); margin-right: 3.2em; }
  .rpg-top .rpg-x { position: absolute; right: 1.1em; top: 1.1em; }
  .rpg-under { flex-wrap: wrap; column-gap: 0.7em; row-gap: 0.1em; }
  .rpg-body, .rpg-main { display: flex; flex-direction: column; }
  .rpg-main { flex: 1 1 0; min-height: 0; gap: 0.9em; overflow-y: auto; }
  .rpg-main > .rpg-card, .rpg-main .rpg-scroll, .rpg-main .rpg-stats { flex: 0 0 auto; overflow: visible; }
  .rpg-main .rpg-tree { flex: 0 0 auto; }
  .rpg-board { font-size: clamp(0.72em, calc(15em / var(--wide)), 1em); }
  .rpg-self { display: contents; }
  .rpg-doll, .rpg-stats { padding: 0.7em 0.8em; background: var(--rpg-card); border: var(--rpg-edge-wide) solid var(--rpg-card-edge); border-radius: var(--rpg-round-small); }
  .rpg-stats { order: 1; }
  .rpg-stats > .rpg-line { display: none; }
  .rpg-body .rpg-tip { flex: 0 0 10em; }
  .rpg-win-pick .rpg-top { padding: 1.5em 2.6em 0.7em; text-align: center; }
  .rpg-win-pick .rpg-who { margin-right: 0; }
  .rpg-dock { bottom: calc(3vh + var(--rpg-lift)); width: 88vw; flex-wrap: wrap; justify-content: space-between; row-gap: 1em; }
  .rpg-dock .rpg-mid { order: 1; flex: 1 1 100%; }
  .rpg-dock .rpg-hot { flex-wrap: wrap; row-gap: 0.9em; }
  .rpg-orb { width: 4.6em; height: 4.6em; }
  .rpg-spot { width: 3em; height: 3em; }
  .rpg-calls { bottom: auto; top: 4.5vh; }
}
]==]
