# BigNoteBox Additions

Adds real tables, clickable checkboxes and colored gold, silver and copper amounts to the rich notes of [BigNoteBox](https://www.curseforge.com/wow/addons/bignotebox).

## Usage

Everything works in rich notes, in the main window's view mode, the preview and stickies. Links, item tooltips, icons and checkboxes work inside table cells as well.

### Tables

Write a table as in Markdown, each row on a line of its own:

```text
| Item       | Amount | Price         |
|:-----------|:------:|--------------:|
| Linen      | 20     | {money:1g5s}  |
| Wool       | 5      | {money:80s}   |
```

- The first row is the header.
- The second row is required and sets the alignment: `:---` left, `:---:` centered, `---:` right.
- Long text wraps inside its cell when the window is narrow.

### Checkboxes

```text
[ ] Buy linen
- [x] Repair gear
```

A box at the start of a line or a table cell can be clicked in the main window's view mode and in stickies. The click changes `[ ]` to `[x]` in the note's text and back, so the state is saved with the note.

Every typed box also becomes a task of the note in BigNoteBox, so it shows up in the task list, the note list's task filter and the stickies' task view (as long as BigNoteBox's Tasks module is on):

- Ticking the box ticks the task and the other way round, daily and weekly resets included. Set the reset on the task as usual.
- A box indented by two or more spaces, on the line right below another box, becomes its sub-task.
- Changing the line's text renames the task, removing the line removes the task.
- Deleting only the task keeps the line and does not bring the task back.

### Money

| Typed | Meaning |
|---|---|
| `{money:12g45s6c}` | 12 gold, 45 silver, 6 copper |
| `{money:12.45}` | 12.45 gold = 12 gold, 45 silver |
| `{money:-30s}` | minus 30 silver |

Without this addon (or for someone you share the note with who does not have it) a note shows the text as typed.

## Requirements

- [BigNoteBox](https://www.curseforge.com/wow/addons/bignotebox) (built for version 2.2.0), with its rich notes module switched on. The task sync also needs its Tasks module.

## Supported game versions

| Version | Interface |
|---|---|
| WoW Forever | 16001 |

Classic Era and other versions are not supported.

## Installation

Install it from [CurseForge](https://www.curseforge.com/wow/addons/bignotebox-additions), e.g. with the CurseForge app.

For a manual installation, note that the folder in your AddOns directory **must** be named `BigNoteBoxAdditions`, otherwise WoW will not load the addon:

```bash
cd "C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns"
git clone https://github.com/byWulf/wow-bignotebox-additions.git BigNoteBoxAdditions
```

Alternatively, download the ZIP from the [releases](https://github.com/byWulf/wow-bignotebox-additions/releases) and extract it into `Interface/AddOns`.

Then `/reload` in game.

## License

MIT, see [LICENSE](LICENSE).
