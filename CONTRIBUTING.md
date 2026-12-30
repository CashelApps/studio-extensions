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

Reviewers check the publisher, the source diff and the actual package, including dependencies, new permissions and programs the plugin can run. When the Builders GitHub option is available, submit the approved digest from your existing listing. A directory entry alone does not grant Marketplace approval.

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

## Contributor agreement

Sign off each commit with `git commit -s` to certify the [Developer Certificate of Origin 1.1](https://developercertificate.org/) and to accept the terms below.

You keep the copyright in what you send. By signing off a contribution you also agree to these terms:

1. Cashel, the Licensor named in the [licence](LICENSE), may use, copy, change, share, sell and license your contribution, under any terms and anywhere, for free and for good. It may let others do the same, and pass these rights on. This covers any patent of yours that your contribution needs.
2. Everyone else receives your contribution under the terms the [notice](NOTICE) gives for the files you change.
3. You have the right to agree to this. If an employer or anyone else has rights in your work, you have their permission.
4. You give the contribution as it is, with no warranty.

A contribution is what you add to this repository. For a plugin or a connector, that is its entry. Your plugin stays in your own repository under your own licence, and your service keeps its own terms. A skill is added here whole, so the agreement covers all of it.

Cashel needs the first term because the licence stops everyone else from selling these files. If you do not agree, [open an issue](https://github.com/CashelApps/studio-extensions/issues/new) that describes your idea in place of a pull request.
