# BigNoteBox Additions

Adds real tables, clickable checkboxes that can tick themselves, and colored gold, silver and copper amounts to the rich notes of [BigNoteBox](https://www.curseforge.com/wow/addons/bignotebox).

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

### Checkboxes that tick themselves

Write a condition right behind the box. It is not shown in the note; hover over the box to see the condition and whether it is met.

```text
[ ] {if:quest:783} A Threat Within
[ ] {if:item:2589:20} 20 linen cloth
[ ] {if:equipped:6256@Fishing and enchant:hands:846@Fishing} Fishing set
| [ ] {if:rep:69:exalted:999} Darnassus | 999/1000 |
```

| Condition | Met when |
|---|---|
| `quest:783` | the quest is done |
| `kill:448` | you or your group killed this NPC (in dungeons and raids only bosses) |
| `boss:2801` | the boss encounter with this ID was won |
| `equipped:6256` | the item is worn |
| `enchant:hands:846` | the item in this slot has this permanent enchant; without a slot any item counts |
| `item:2589:20` | at least 20 of the item are in your bags (without a number: 1) |
| `owned:2589:20` | the same, bank included |
| `charges:20750:15` | the items in your bags have at least 15 charges left in total, e.g. three full wizard oils |
| `rep:69:exalted:999` | the reputation is at least this standing and, optionally, this many points into it |
| `char:Name` | only check the box on this character |

- `@Set` behind `equipped` or `enchant` looks at the gear set of that name instead of what you wear. Names with spaces need quotes: `@"My Set"`.
- `6256/6365` means any of these IDs.
- Combine conditions with `and`, `or`, `not` and parentheses. `and` binds tighter than `or`.
- `="text"` at the end is the name shown in the tooltip: `boss:2801="Darkmaster Gandling"`.
- Slots: `head`, `neck`, `shoulder`, `chest`, `waist`, `legs`, `feet`, `wrist`, `hands`, `finger`, `trinket`, `back`, `mainhand`, `offhand`, `ranged`.
- Standings: `hated`, `hostile`, `unfriendly`, `neutral`, `friendly`, `honored`, `revered`, `exalted`.

The box follows its condition both ways: put on gloves without the enchant and the box is open again. What cannot be checked at the moment (an enchanted set item in the bank, no such gear set) leaves the box as it is.

Kills and bosses count per character from the moment the addon is installed. They tick the box, and the task's daily or weekly reset opens it again. You can also tick these boxes by hand.

`/bnbadditions` lists the enchant IDs of your gear, your gear sets and the encounter IDs of the bosses you defeated. All other IDs are in the address of the thing's page on Wowhead.

### Number of open checkboxes

Minimized stickies and the notes in the main window's file view show a small red bubble with the number of open checkboxes and tasks. It disappears when everything is done.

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
