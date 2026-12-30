# AGENTS.md

## Language

All documentation in this repository (README, AGENTS.md, code comments, commit messages) is written in **English**.

## Project

WoW addon `BigNoteBoxAdditions` ("BigNoteBox Additions"): extends the rich notes of BigNoteBox. WoW Forever only (interface `16001`), requires `BigNoteBox`. `BigNoteBoxAdditionsDB` only remembers per character when bosses and NPCs were defeated. Every extension is a file of its own; fixes for bugs of BigNoteBox itself do not belong here.

- `Core.lua`: wraps `BigNoteBox.AdvancedMode.ToHTML`, which turns a note's text into html, and runs the text extensions. Leaves `{code}` text alone.
- `Coins.lua`: `{money:12g45s6c}` and `{money:12.45}` to colored numbers with coin icons.
- `Checkboxes.lua`: typed `[ ]` / `[x]` (links `bnbacheck:<number>`; a click changes the note's text) and task checkboxes `{link*cntask:<noteID>:<taskID>*[ ]}`, which other addons can write into a note.
- `TaskSync.lua`: keeps one BigNoteBox task per typed checkbox. `note.additionsBoxes` stores the boxes as last synced; whichever side changed since then wins.
- `Conditions.lua`: `{if:quest:123 or item:5:20}` behind a checkbox ticks and unticks it. A check returns true, false or nil (cannot be told, leave the box). Kills are events: they only tick, and only if newer than the task's last reset. `/bnbadditions` lists IDs.
- `Badge.lua`: bubble with the number of open checkboxes on minimized stickies and the file view's tiles. Wraps `BNB.StackRaise` so that the bubbles lie over all minimized stickies, but under open stickies and windows in front of them.
- `Tables.lua`: Markdown tables, or lines like `¦ a ¦ b ¦`. The text gets an empty image as a placeholder, and a table of frames is placed over it; each cell is a BigNoteBox render frame.
- `Media/`: checkbox, bubble and placeholder textures

BigNoteBox has no official extension API, so this uses internal functions (built for 2.2.0). BigNoteBox is GPLv3; never copy code from it.

## Installed copies

The addon is installed as a plain copy (not a clone) in:

- `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\BigNoteBoxAdditions`

After changing the `.toc`, `.lua` or `Media` files, copy them there. The folder name must stay `BigNoteBoxAdditions`.

## Testing

There is no automated test setup in this repository. Changes are verified in game with `/reload` (new files need a client restart): a rich note with a table, coins and checkboxes in the main window and as a sticky, scrolled and resized; ticks in the text and in the task list must follow each other.

## Releasing

Published on CurseForge as project `1905437` (https://www.curseforge.com/wow/addons/bignotebox-additions) and as GitHub releases. Releases are built by `.github/workflows/release.yml` with the BigWigs packager (`.pkgmeta` sets the folder name, leaves out `AGENTS.md`/`CLAUDE.md` and declares BigNoteBox, CurseForge slug `bignotebox`, as required dependency):

1. Commit and push the changes to `main`.
2. Tag and push: `git tag -a vX.Y.Z -m "X.Y.Z"` and `git push origin vX.Y.Z` (semantic versioning).
3. The workflow packages the addon, replaces `@project-version@` in the TOC with the tag, uploads the zip to CurseForge (project ID from `X-Curse-Project-ID` in the TOC, game version from the interface, WoW Forever) and creates the GitHub release. The changelog is generated from the commit messages since the previous tag.

The CurseForge upload needs the repository secret `CF_API_TOKEN` (a CurseForge author API token). "Run workflow" on the Actions tab builds the package as an artifact without uploading. Never edit `## Version` in the TOC by hand; installed dev copies show `@project-version@`.
