# Submit an extension

Fork this repository, add one folder and open a pull request against `main`. Describe the task, how to try it, who maintains it and what it can access. Only submit material you have permission to publish. Keep private keys, local settings and executable files out of this repository.

## Connectors

Create `connectors/<id>/connector.json`. Use lowercase letters, digits and single dashes, up to 24 characters. New community entries use a hosted HTTPS MCP server. Here is an example with a placeholder address.

```json
{
  "id": "sample-library",
  "title": "Sample Library",
  "about": "Find sound effects by name.",
  "madeBy": "Sample Library community",
  "official": false,
  "needs": "A library account and a read-only token.",
  "link": "https://example.org/docs",
  "setup": {
    "url": "https://example.org/mcp",
    "headers": { "Authorization": "Bearer ${user_config.token}" }
  },
  "fields": [{
    "key": "token",
    "title": "Read-only token",
    "description": "Create a token in your library account.",
    "type": "string",
    "sensitive": true,
    "required": true
  }]
}
```

Set `official` to false. Include a warning for tools that change or delete records. Use the [connector schema](schemas/connector.schema.json) for editor hints. The validator also checks input placeholders. Maintainers manage provider attribution and the existing desktop setups in `curation.json`.

## Plugins

1. Keep the plugin in your own public GitHub repository. Prepare the plugin listing under your Cashel builder handle. Make sure the plugin and its licence allow public downloads.
2. Build the package from the commit you want reviewed. Run `cashel-studio plugin pack . --marketplace` and `cashel-studio plugin check --for-review <file.cashelplugin>`. Link the build instructions and provenance for any compiled parts.
3. Enable [immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases). Upload your package to a draft release, check the tag and publish. The file is public, even if its Marketplace listing is later withdrawn.
4. Create `plugins/<publisher.plugin>/listing.json` using the [listing schema](schemas/plugin-listing.schema.json). Replace all example values with the release's actual values. Use the bare SHA-256, without a prefix.

```json
{
  "id": "example.camera",
  "title": "Camera",
  "about": "Follow a moving character.",
  "version": "1.0.0",
  "listing": "@example/camera",
  "repository": "example/camera",
  "commit": "0123456789abcdef0123456789abcdef01234567",
  "tag": "v1.0.0",
  "asset": "camera.cashelplugin",
  "sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  "bytes": 12345
}
```

Reviewers check the publisher, the source diff and the actual package, including dependencies, new permissions and programs the plugin can run.

### Sending releases to Marketplace

When **Automatic GitHub reviews** is available in [Builders](https://builders.cashel.io/builders/dashboard/add-ons), a listing owner or manager can open **Submit a Version** and link the public repository and exact plugin ID once. Use the same values as `repository` and `id` above. This authorises Marketplace to submit the current and future matching releases on your behalf.

After a listing change merges, [Publish directory](https://github.com/CashelApps/studio-extensions/actions/workflows/publish.yml) checks the release and signs a new directory. Marketplace checks that directory every few minutes. For an eligible linked listing, it verifies the package and opens a pending review. You can follow the version in Builders without submitting the digest again. Installation through Marketplace still requires approval and a Cashel stamp.

If a draft pack or pending review is already open, finish it first. Marketplace checks the current directory entry again on its next pass. Choose **Pause automatic reviews** to stop future imports. Existing reviews and live versions stay in place.

To update a plugin, change its listing in a new pull request. Use a new version and release tag. Explain any new access. Keep the old release available for people using that version. Request a maintainer review before transferring ownership.

## Skills

Add one UTF-8 file at `skills/<id>/SKILL.md`, up to 64 KiB. Use a name up to 64 characters with the same spelling rules as connectors. Include a one-line description and plain instructions. [Playtest notes](skills/playtest-notes/SKILL.md) shows the format.

```markdown
---
name: menu-check
description: Check how a player navigates the game menu with a keyboard.
---

# Menu check

List the focus order and any button the player cannot reach. Say which keys you tried.
```

Keep scripts and other files out of the folder. Reviewers read the entire skill, including links, and check for instructions that request secrets or try to override user choices.

## Checks

From the repository root with Python 3.11 or newer, run

```sh
python3 scripts/catalog.py
python3 -m unittest discover -s scripts
```

The pull request also checks changes to public release packages without executing them. Contributors never edit the generated feed. To withdraw an entry, open a pull request removing its folder and explain why.
