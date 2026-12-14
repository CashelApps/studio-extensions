import { createPublicKey, verify } from "node:crypto";
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";

const publicKey = createPublicKey({
  type: "spki", format: "der",
  key: Buffer.from("302a300506032b6570032100" + readFileSync("catalog-key.hex", "utf8").trim(), "hex"),
});
const {payload, signature} = JSON.parse(readFileSync(0, "utf8"));
assert(verify(null, Buffer.from(payload), publicKey, Buffer.from(signature, "hex")));
const {sourceCommit} = JSON.parse(payload);
assert.match(sourceCommit, /^[a-f0-9]{40}$/);
console.log(sourceCommit);
