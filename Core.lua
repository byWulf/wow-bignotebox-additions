-- Extensions for BigNoteBox, one file each:
--   Coins.lua       {money:12g45s} -> colored numbers with the game's coins
--   Checkboxes.lua  [ ] and [x] at the start of a line -> clickable boxes
--   TaskSync.lua    a task in BigNoteBox for every typed checkbox
--   Conditions.lua  {if:quest:123} behind a checkbox -> it ticks by itself
--   Badge.lua       number of open checkboxes on minimized stickies and in the
--                   file view
--   Tables.lua      table lines -> an empty space in the text, and a real
--                   table of frames placed over it
--
-- BigNoteBox draws a rich note by turning its text into html
-- (BigNoteBox.AdvancedMode.ToHTML) for a SimpleHTML frame. The text
-- extensions work by wrapping that function here. Without this addon a note shows the
-- text as typed.

local _, ns = ...
local AM = BigNoteBox and BigNoteBox.AdvancedMode

if not (AM and AM.ToHTML and AM.ApplyFontsToRenderFrame and AM.CreateRenderFrame) then
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100BigNoteBox Additions:|r this version of BigNoteBox is not supported.")
    return
end

ns.AM = AM
ns.ToHTML = AM.ToHTML   -- BigNoteBox's own

-- {code} text stays as typed: -> text without it, function that puts it back
function ns.ProtectCode(text)
    if not AM.ProtectCode then return text, function(t) return t end end
    local protected, restore = AM.ProtectCode(text)
    return protected, function(t)
        return (restore(t, function(inner) return "{code}" .. inner .. "{/code}" end))
    end
end

function AM.ToHTML(text, size, width, ...)
    if type(text) ~= "string" or text == "" then return ns.ToHTML(text, size, width, ...) end
    local restore, found
    text, restore = ns.ProtectCode(text)
    text = ns.RenderCoins(text)
    text = ns.RenderCheckboxes(text, size)
    text, found = ns.ExtractTables(text, restore)
    local html = ns.ToHTML(restore(text), size, width, ...)
    if found then html = ns.ReserveSpace(html, width) end
    return html
end
