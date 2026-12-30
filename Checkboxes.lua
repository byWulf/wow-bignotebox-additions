-- Two kinds of checkboxes:
--   [ ] text, - [ ] text, | [ ] |        typed at the start of a line or table
--                                        cell; a click changes [ ] to [x] in
--                                        the note's text, and TaskSync.lua
--                                        keeps a task in BigNoteBox for each
--   {link*cntask:<noteID>:<taskID>*[ ]}  tied to a task of BigNoteBox, written
--                                        by other addons
-- "{if:...}" right behind either one ticks it by itself (Conditions.lua) and is
-- not shown.

local ADDON, ns = ...
local AM = ns.AM
if not AM then return end

local BNB = BigNoteBox
local NL, Task = BNB.NoteLinks, BNB.Task
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"

local function Box(link, done, size)
    return string.format("{link*%s*{icon:%s%s:%d}}", link, MEDIA, done and "box_on" or "box_off",
        math.floor((size or 12) * 1.2 + 0.5))
end

--------------------------------------------------------------------------------
-- Typed ones
--------------------------------------------------------------------------------
-- Calls fn(number, mark, dash, label, indented, condition) for every checkbox; what it
-- returns replaces the dash and the box
local function EachCheckbox(text, fn)
    if not text:find("%[[ xX]%]") then return text end
    local n, out = 0, {}
    local below = false   -- the line above is a checkbox, so an indent means "part of it"
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        local start = line:match("^%s*{p:?[clr]?}%s*") or line:match("^%s*")
        local rest = line:sub(#start + 1)
        local sep = rest:sub(1, 2)
        local isBox = false
        if sep == "||" or sep == "¦" then
            local label = rest
            rest = rest:gsub("(" .. sep .. "%s*)%[([ xX])%]()", function(before, mark, pos)
                n = n + 1
                return before .. fn(n, mark, "", label, false, label:match("^%s*{if:([^{}]*)}", pos))
            end)
        else
            local dash = rest:match("^[%-%*]%s+") or rest:match("^•%s*") or ""
            local mark, after = rest:sub(#dash + 1):match("^%[([ xX])%](.*)$")
            if mark and (after == "" or after:find("^[%s{]")) then
                n = n + 1
                rest = fn(n, mark, dash, after, below and start:find("^%s%s") ~= nil,
                    after:match("^%s*{if:([^{}]*)}")) .. after
                isBox = true
            end
        end
        below = isBox
        out[#out + 1] = start .. rest
    end
    return table.concat(out, "\n")
end

-- fn(number, done) -> the new state, or nil to leave the box as it is
function ns.SetCheckboxes(text, fn)
    local restore
    text, restore = ns.ProtectCode(text)
    return restore(EachCheckbox(text, function(n, mark, dash)
        local done = fn(n, mark ~= " ")
        if done ~= nil and done ~= (mark ~= " ") then mark = done and "x" or " " end
        return dash .. "[" .. mark .. "]"
    end))
end

-- What a line says without its markup, as the text of a task
local function PlainLabel(label)
    label = label:gsub("^(¦.*)$", function(row) return (row:gsub("¦", "||")) end)
    if label:sub(1, 2) == "||" then
        local cells = {}
        for cell in (label:sub(3) .. "||"):gmatch("(.-)||") do
            cell = cell:gsub("%[[ xX]%]", ""):match("^%s*(.-)%s*$")
            if cell ~= "" then cells[#cells + 1] = cell end
        end
        label = table.concat(cells, " - ")
    end
    label = label:gsub("{link%*[^*}]+%*([^}]*)}", "%1"):gsub("{money:([^{}]+)}", "%1"):gsub("{[^{}]*}", "")
        :gsub("||", "\1"):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|H.-|h", ""):gsub("|h", "")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]+:", ""):gsub("|r", ""):gsub("\1", "|")
        :gsub("%s+", " ")
    return label:match("^%s*(.-)%s*$")
end

-- -> { { label, done, indented, condition }, ... } in the order of the text
function ns.ReadCheckboxes(text)
    local boxes = {}
    EachCheckbox((ns.ProtectCode(text)), function(n, mark, _, label, indented, condition)
        boxes[n] = {
            label = PlainLabel(label:gsub("@@BNBCODE%d+@@", "")), done = mark ~= " ",
            indented = indented, condition = condition,
        }
        return ""
    end)
    return boxes
end

-- The note a render frame shows, in the main window or a sticky
local function NoteOf(frame)
    if frame == BNB._editorRenderFrame then return BNB._currentNoteID end
    local stickies = BNB.Sticky and BNB.Sticky._kit and BNB.Sticky._kit.openFrames
    for noteID, f in pairs(stickies or {}) do
        if f._richRender == frame then return noteID end
    end
end

local function Redraw(noteID)
    if BNB._currentNoteID == noteID and BNB._editorRichRedraw then BNB._editorRichRedraw() end
    if BNB.Sticky and BNB.Sticky.RefreshBodyLive then BNB.Sticky.RefreshBodyLive(noteID) end
end

-- Typed text that is not saved yet would be lost by SetBody
function ns.SaveTyped(noteID)
    if BNB._currentNoteID == noteID and BNB._dirty and BNB.SaveCurrentNoteQuiet then BNB.SaveCurrentNoteQuiet() end
end

function ns.SetBody(noteID, body)
    BNB.UpdateNote(noteID, { body = body }, { noTouch = true })
    local editor = BNB._editorBody
    if BNB._currentNoteID == noteID and editor and editor.SetRealText then
        -- The main window saves what its edit box holds
        editor:SetRealText(body)
        if BNB.UndoReset then BNB.UndoReset(noteID, body) end
        BNB.Editor.SetDirty(false)
        if BNB.UpdateSaveButtonState then BNB.UpdateSaveButtonState() end
    end
    Redraw(noteID)
end

local function Toggle(noteID, number)
    ns.SaveTyped(noteID)
    if ns.ToggleBoxTask and ns.ToggleBoxTask(noteID, number) then return end
    local note = BNB.GetNote(noteID)
    if not (note and note.body) then return end
    local body = ns.SetCheckboxes(note.body, function(n, done)
        if n == number then return not done end
    end)
    if body ~= note.body then ns.SetBody(noteID, body) end
end

-- Makes the boxes in a render frame clickable; textFrame = the frame of the
-- note's whole text when `frame` is only a table cell
function ns.HandleCheckboxes(frame, textFrame)
    local OnClick = frame:GetScript("OnHyperlinkClick")
    frame:SetScript("OnHyperlinkClick", function(self, link, text, button, ...)
        local number = type(link) == "string" and link:match("^bnbacheck:(%d+)$")
        if not number then
            if OnClick then OnClick(self, link, text, button, ...) end
            return
        end
        local noteID = button == "LeftButton" and NoteOf(textFrame or frame)
        -- A frame later: the text must not be replaced while its click runs
        if noteID then C_Timer.After(0, function() Toggle(noteID, tonumber(number)) end) end
    end)
    -- What an automatic box waits for
    frame:HookScript("OnHyperlinkEnter", function(self, link)
        if type(link) ~= "string" or not ns.ShowConditionTooltip then return end
        local number = link:match("^bnbacheck:(%d+)$")
        local noteID, taskID = link:match("^cntask:([^:]+):(.+)$")
        if number then noteID = NoteOf(textFrame or frame) end
        if noteID then ns.ShowConditionTooltip(self, noteID, taskID or tonumber(number)) end
    end)
end

--------------------------------------------------------------------------------
-- Task ones
--------------------------------------------------------------------------------
local function ParseTaskLink(link)
    if type(link) == "string" then return link:match("^cntask:([^:]+):(.+)$") end
end

if NL and Task then
    local OnClick, OnEnter, LinkMenu = NL.OnClick, NL.OnEnter, NL.LinkMenu
    function NL.OnClick(link, button, ...)
        local noteID, taskID = ParseTaskLink(link)
        if not noteID then return OnClick(link, button, ...) end
        if button == "LeftButton" then Task.ToggleTask(noteID, taskID) end
        return true
    end
    function NL.OnEnter(owner, link, ...)
        if ParseTaskLink(link) then return true end
        return OnEnter(owner, link, ...)
    end
    function NL.LinkMenu(owner, link, ...)
        if ParseTaskLink(link) then return end
        return LinkMenu(owner, link, ...)
    end

    -- A task was ticked, here or in BigNoteBox's own list, or was reset
    BNB.RegisterMessage(ADDON, "TasksChanged", function(_, noteID)
        C_Timer.After(0, function()
            local note = noteID and BNB.GetNote(noteID)
            if note and note.body and note.body:find("cntask:", 1, true) then Redraw(noteID) end
        end)
    end)
end

function ns.RenderCheckboxes(text, size)
    text = EachCheckbox(text, function(n, mark) return Box("bnbacheck:" .. n, mark ~= " ", size) end)
    if Task and text:find("cntask:", 1, true) then
        text = text:gsub("{link%*cntask:([^:*}]+):([^*}]+)%*[^}]*}", function(noteID, taskID)
            local task = Task.FindTask(noteID, taskID)
            -- No such task any more: BigNoteBox can be set to remove finished ones
            return Box("cntask:" .. noteID .. ":" .. taskID, not task or task.completed, size)
        end)
    end
    return (text:gsub("%s?{if:[^{}]*}", ""))
end
