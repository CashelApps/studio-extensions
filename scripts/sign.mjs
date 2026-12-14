import { createPrivateKey, createPublicKey, sign, verify } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import assert from "node:assert/strict";

const source = readFileSync(process.argv[2], "utf8");
const { sourceCommit, schemaVersion } = JSON.parse(source);
assert.equal(schemaVersion, 1);
assert.equal(sourceCommit, process.env.GITHUB_SHA);
assert.equal(process.env.GITHUB_REF, "refs/heads/main");
const key = createPrivateKey({
  key: Buffer.from(process.env.DIRECTORY_SIGNING_KEY, "base64"),
  type: "pkcs8", format: "der"
});
const pub = createPublicKey(key);
assert.equal(pub.asymmetricKeyType, "ed25519");
assert.equal(pub.export({ type: "spki", format: "der" }).subarray(-32).toString("hex"),
  readFileSync("catalog-key.hex", "utf8").trim());
const signature = sign(null, Buffer.from(source), key);
assert(verify(null, Buffer.from(source), pub, signature));
const result = JSON.stringify({payload:source, signature:signature.toString("hex")}) + "\n";
assert(Buffer.byteLength(result) <= 2 * 1024 * 1024);
writeFileSync(process.argv[3], result);
