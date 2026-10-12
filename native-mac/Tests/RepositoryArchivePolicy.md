# Local archive policy (2026-10-12)

User-approved archive root: `/Users/monarch/Documents/Seqra-项目归档/native-audit-2026-10-12`.

Each `RepositoryArchive-*.json` records the original repository path, byte count and SHA256. The same relative path exists below the archive root. All copies were hash-verified before source removal. Git history is untouched; this reduces future checkout/increment growth, **not historical .git size**. Reopening old preview links may require resolving them through this inventory.

- AI tools: 95 files, 1,950,635 bytes. Skills are no longer part of the shipped product tree; reinstall/use them from the tool's own home if needed.
- Large previews: 25 tracked files at least 1 MiB, 73,745,739 bytes. Small tracked previews and editable SVG/HTML/Markdown stay in Git. New rendered binary previews are ignored. SHA256 inventories stay tracked.
- Legacy widget: archived separately with its two build/check scripts; no native-mac production reference existed. No history rewriting.

## Future verification evidence

`docs/verification/` currently has 198 tracked files, 24,091,070 bytes on this main-derived branch. No existing verification evidence was moved. For future increments, keep one small Markdown acceptance report per release (commands, exact outcome, limitations, artifact hash and archive path); put full build logs, xcresult bundles, screenshots/videos and binary packages in the external archive. Retain one current baseline screenshot only when needed for review. Do not add hundreds of raw output files or copies of source. Archive reports must distinguish automated evidence from manual/device checks.

Before moving more files, produce a new explicit inventory. This local archive has no off-device backup guarantee; existing Git history remains a recovery source for previously tracked files.
