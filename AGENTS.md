# Gem Tycoon (Steal a Gem!)

- Start with git status and docs/README.md. Search by symbol and read only relevant sections. Skip OLD_* unless comparing history.
- ServerScriptService, ReplicatedStorage and StarterPlayerScripts files may sync both ways with Studio. Preserve instance names, paths, data keys and purchase IDs. Check Studio for dependencies outside this checkout.
- Use local tools for source searches and deterministic checks. Use Studio for instance state and runtime tests. Avoid parallel agents unless requested.
- Run node tests/check.cjs after changes. Report what passed and what still needs Studio. Update the relevant docs and CHANGELOG.md for behavior changes.
- Use verified inputs for economy work. Record seed, sample size, uncertainty and exclusions. Keep simulation output outside synced folders.
