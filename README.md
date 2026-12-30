# Cashel Studio extensions

Find [connectors](connectors), [plugins](plugins) and [skills](skills) for Cashel Studio. To add one of your own, [submit a pull request](CONTRIBUTING.md). The directory is open for submissions while Studio and Marketplace integration is in development.

| Directory | What it contains | Example |
| --- | --- | --- |
| [Connectors](connectors) | Setups for services that give an assistant tools through MCP | [Blender](connectors/blender/connector.json) and [GitHub](connectors/github/connector.json) |
| [Plugins](plugins) | Listings that identify one release of a plugin in its author's repository | [How to publish a plugin](CONTRIBUTING.md#plugins) |
| [Skills](skills) | Written instructions for a task | [Playtest notes](skills/playtest-notes/SKILL.md) |

A listing describes an extension. Adding it and granting access are separate choices. Check the provider, any charges and what data a tool sends. Never post account details or a working key in a contribution.

## How updates work

Each folder has one entry. When a maintainer merges a change, GitHub Actions rebuilds and signs the [directory feed](https://raw.githubusercontent.com/CashelApps/studio-extensions/catalog/catalog.json). The [public verification key](catalog-key.hex) lets a client check the signature. Clients pin that key separately.

For plugins, a review covers the submitted release. The author keeps the package in their own repository. An update needs another pull request. Studio's Marketplace checks still apply before a package can be installed from the Marketplace.

Found a broken entry? [Report it](https://github.com/CashelApps/studio-extensions/issues/new) with the extension ID and steps to reproduce it. Keep sensitive details out of public issues.

## What you may do with it

You may read, use, change and share this directory for free, at home or at work. You may not sell it. What you make with it is yours to sell. The [Cashel Studio Source License](LICENSE) has the terms, and the [notice](NOTICE) says what they cover.

That includes the plugins made by Cashel. You may sell a game that has one in it, but not the plugin, a changed copy of it or another plugin made from it. A service or plugin that an entry points to has its owner's terms.

To add something, read the [contributor agreement](CONTRIBUTING.md#contributor-agreement) first.
