# Steal a Gem! · Developer guide

The Studio baseline covers 31 scripts across three sync roots. Keep a separate place backup for the map, instance properties and assets. After adding or renaming scripts, verify the paths in Studio and update tests/scripts.json. Script Sync can propagate changes and deletions in both directions. Disconnect it before restoring historical files into the working tree.

## Working locally

From the repository root in PowerShell, run these commands.

~~~powershell
git status -sb
.\run.cmd
.\run.cmd simulate 100000 20261214
~~~

The launcher uses Codex's bundled Node when available, with node on PATH as a fallback. No npm install is needed. The equivalent direct commands are node tests/check.cjs and node simulations/economy.cjs 100000 20261214.

Review git diff, test affected behavior in an isolated Studio copy, then stage just the intended files and commit. Avoid production DataStore writes or real purchases for tests. A local Git checkpoint stays on this PC.

## Find a change

- [Server dependencies and Studio checks](ARCHITECTURE.md)
- [Crates, income, prestige and simulation limits](ECONOMY.md)
- [Purchases and gifting](MONETIZATION.md)
- [Change history](../CHANGELOG.md)

## Codex

Open this folder as a trusted project to load .codex/config.toml. The local default is Luna with medium reasoning and Fast disabled. Use higher reasoning for persistence, concurrency and purchase reviews as needed. Keep tasks scoped to one feature and ask for focused diffs. The model picker or host settings can override defaults.
