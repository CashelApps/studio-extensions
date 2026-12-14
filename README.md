# Cashel Studio extensions

Find [connectors](connectors), [plugins](plugins) and [skills](skills) for Cashel Studio. To add one of your own, [submit a pull request](CONTRIBUTING.md). The directory is open for submissions while Studio and Marketplace integration is in development.

| Directory | What it contains | Example |
| --- | --- | --- |
| [Connectors](connectors) | Setups for services that give an assistant tools through MCP | [Blender](connectors/blender/connector.json) and [GitHub](connectors/github/connector.json) |
| [Plugins](plugins) | Listings that identify one release of a plugin in its author's repository | [How to publish a plugin](CONTRIBUTING.md#plugins) |
| [Skills](skills) | Written instructions for a task | [Playtest notes](skills/playtest-notes/SKILL.md) |
| [Cashel plugins](first-party) | The editable sources for eight plugins made by Cashel, with their bundled skills | [Camera Kit](first-party/camera-kit) and [Project Health](first-party/project-health) |

The [Cashel plugins](first-party) are available for source review. No Cashel release files or Marketplace approvals are included in this repository. A standalone skill explains a workflow. Installing it alone does not add the tools from a plugin.

A listing describes an extension. Adding it and granting access are separate choices. Check the provider, any charges and what data a tool sends. Never post account details or a working key in a contribution.

## How updates work

Each folder has one entry. When a maintainer merges a change, GitHub Actions rebuilds and signs the [directory feed](https://raw.githubusercontent.com/CashelApps/studio-extensions/catalog/catalog.json). The [public verification key](catalog-key.hex) lets a client check the signature. Clients pin that key separately.

For plugins, a review covers the submitted release. The author keeps the package in their own repository. An update needs another pull request. Studio's Marketplace checks still apply before a package can be installed from the Marketplace.

Found a broken entry? [Report it](https://github.com/CashelApps/studio-extensions/issues/new) with the extension ID and steps to reproduce it. Keep sensitive details out of public issues.
