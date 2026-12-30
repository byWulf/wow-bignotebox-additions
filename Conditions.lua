-- Checkboxes that tick themselves: a condition right behind the box
--   [ ] {if:quest:783} A Threat Within
--   [ ] {if:quest:783 or item:2589:20} ...
-- "and" binds tighter than "or"; "not" and ( ) work as well. Conditions, where
-- ID/ID/... means "any of these" and @Set the gear set of that name instead of
-- what is worn:
--   quest:ID               the quest is done
--   kill:NPC               killed by you or your group
--   boss:ENCOUNTER         boss encounter of a dungeon or raid won
--   equipped:ITEM@Set      item worn
--   enchant:SLOT:ID@Set    permanent enchant on the item in that slot; without
--                          SLOT: on any item
--   item:ITEM:COUNT        in the bags; owned:ITEM:COUNT counts the bank too;
--   charges:ITEM:COUNT     in the bags, adding up the charges left on each item
--   rep:FACTION:STANDING:POINTS   at least this far
--   char:NAME              only looked at on this character
-- A value with spaces needs quotes: @"My Set". ="text" at the end names a
-- condition in the tooltip: boss:2801="Darkmaster Gandling".
--
-- A box follows its condition both ways. Kills are events, not states: they
-- tick a box if they are newer than its last reset, and never untick it. What
-- cannot be told right now (set item in the bank, no such set) changes nothing.

local ADDON, ns = ...
if not ns.AM then return end

local BNB = BigNoteBox
local Task = BNB.Task
if not (Task and Task.FindTask and Task.NotifyTasksChanged and BNB.RegisterMessage) then return end

local L = {
    TITLE = "Ticks by itself", OR = "or", AND = "and", NOT = "not",
    quest = "Quest done: %s", kill = "Killed: %s", boss = "Boss defeated: %s", equipped = "Worn: %s",
    equippedSet = "In gear set \"%s\": %s", enchant = "Enchant: %s", enchantSet = "Enchant in gear set \"%s\": %s",
    item = "In your bags: %s", charges = "Charges in your bags: %s", owned = "In your bags or bank: %s", rep = "%s: %s", char = "Only on %s",
    BAD = "This condition cannot be read: %s", UNKNOWN = "cannot be checked right now",
    ENCHANTS = "Enchants on your gear:", SETS = "Gear sets:", BOSSES = "Defeated bosses:", NONE = "none",
}
if GetLocale() == "deDE" then
    L = {
        TITLE = "Hakt sich selbst ab", OR = "oder", AND = "und", NOT = "nicht",
        quest = "Quest erledigt: %s", kill = "Getötet: %s", boss = "Boss besiegt: %s", equipped = "Angelegt: %s",
        equippedSet = "Im Set „%s“: %s", enchant = "Verzauberung: %s", enchantSet = "Verzauberung im Set „%s“: %s",
        item = "In den Taschen: %s", charges = "Aufladungen in den Taschen: %s", owned = "In Taschen oder Bank: %s", rep = "%s: %s", char = "Nur auf %s",
        BAD = "Diese Bedingung ist nicht lesbar: %s", UNKNOWN = "gerade nicht prüfbar",
        ENCHANTS = "Verzauberungen auf deiner Ausrüstung:", SETS = "Ausrüstungssets:", BOSSES = "Besiegte Bosse:", NONE = "keine",
    }
end

local STANDINGS = { "hated", "hostile", "unfriendly", "neutral", "friendly", "honored", "revered", "exalted" }
local SLOTS = {
    head = { 1 }, neck = { 2 }, shoulder = { 3 }, chest = { 5 }, waist = { 6 }, legs = { 7 }, feet = { 8 },
    wrist = { 9 }, hands = { 10 }, finger = { 11, 12 }, trinket = { 13, 14 }, back = { 15 },
    mainhand = { 16 }, offhand = { 17 }, ranged = { 18 },
}
local ALL_SLOTS = {}
for i = 1, 19 do ALL_SLOTS[i] = i end
for i, name in ipairs(STANDINGS) do STANDINGS[name] = i end

--------------------------------------------------------------------------------
-- What is remembered: when something was defeated, per character
--------------------------------------------------------------------------------
local db        -- { npc = { [id] = time }, boss = { [id] = { at, name } }, ignore = { [taskID] = time } }
local ready = false

local function CharNames()
    local name, surname = (UnitNameUnmodified or UnitName)("player")
    local full = surname and surname ~= "" and name .. " " .. surname or name
    return name, full
end

local function LoadDB()
    BigNoteBoxAdditionsDB = BigNoteBoxAdditionsDB or {}
    BigNoteBoxAdditionsDB.chars = BigNoteBoxAdditionsDB.chars or {}
    local _, key = CharNames()
    if GetRealmName and (GetRealmName() or "") ~= "" then key = key .. "-" .. GetRealmName() end
    db = BigNoteBoxAdditionsDB.chars[key] or {}
    BigNoteBoxAdditionsDB.chars[key] = db
    for _, field in ipairs({ "npc", "boss", "ignore" }) do db[field] = db[field] or {} end
end

local npcNames = {}
local function NPCName(id)
    if npcNames[id] then return npcNames[id] end
    local ok, name = pcall(function()
        local data = C_TooltipInfo.GetHyperlink(("unit:Creature-0-0-0-0-%d-0000000000"):format(id))
        local text = data and data.lines and data.lines[1] and data.lines[1].leftText
        return text ~= "" and text or nil
    end)
    npcNames[id] = ok and name or nil
    return npcNames[id]
end

--------------------------------------------------------------------------------
-- Gear
--------------------------------------------------------------------------------
local function SetID(name)
    return C_EquipmentSet and C_EquipmentSet.GetEquipmentSetID(name)
end

local function EnchantOf(link)
    local id = link and link:match("item:%d+:(%-?%d*)")
    return id and (tonumber(id) or 0)
end

-- Enchant on the item in a slot: 0 = none, nil = cannot be told
local function SlotEnchant(slot, locations)
    if not locations then
        if not GetInventoryItemID("player", slot) then return 0 end
        return EnchantOf(GetInventoryItemLink("player", slot))
    end
    local location = locations[slot]
    if location == nil or location == 0 or location == 1 then return 0 end   -- empty or not part of the set
    if location < 0 then return nil end                                      -- missing
    local at
    if EquipmentManager_GetLocationData then
        at = EquipmentManager_GetLocationData(location)
    elseif EquipmentManager_UnpackLocation then
        local isPlayer, isBank, isBags, slotID, bag = EquipmentManager_UnpackLocation(location)
        at = { isPlayer = isPlayer, isBank = isBank, isBags = isBags, slot = slotID, bag = bag }
    end
    if not at then return nil end
    if at.isBags then
        local item = C_Container.GetContainerItemLink(at.bag, at.slot)
        return EnchantOf(item)
    end
    if at.isBank or not at.isPlayer then return nil end
    return EnchantOf(GetInventoryItemLink("player", at.slot))
end

--------------------------------------------------------------------------------
-- The conditions: check(atom, since) -> true / false / nil (cannot be told),
-- time of the event
--------------------------------------------------------------------------------
local function AnyID(atom, fn)
    for _, id in ipairs(atom.ids) do
        if fn(id) then return true end
    end
    return false
end

local function LatestKill(atom, find, since)
    local latest
    for _, id in ipairs(atom.ids) do
        local at = find(id)
        if at and at > since and (not latest or at > latest) then latest = at end
    end
    if latest then return true, latest end
    return nil
end

-- Of all items of an item, owned or charges condition together
local function CountItems(atom)
    local n = 0
    for _, id in ipairs(atom.ids) do
        n = n + (C_Item.GetItemCount(id, atom.kind == "owned", atom.kind == "charges") or 0)
    end
    return n
end

local CHECK = {
    quest = function(atom)
        return AnyID(atom, C_QuestLog.IsQuestFlaggedCompleted)
    end,
    boss = function(atom, since)
        return LatestKill(atom, function(id) return db.boss[id] and db.boss[id].at end, since)
    end,
    kill = function(atom, since)
        return LatestKill(atom, function(id)
            local latest = db.npc[id]
            -- In instances the game only tells the name of a defeated boss
            local name = NPCName(id)
            for _, boss in pairs(db.boss) do
                if name and boss.name == name and boss.at > (latest or 0) then latest = boss.at end
            end
            return latest
        end, since)
    end,
    equipped = function(atom)
        local worn
        if atom.set then
            local setID = SetID(atom.set)
            worn = setID and C_EquipmentSet.GetItemIDs(setID)
            if not worn then return nil end
        end
        for slot = 1, 19 do
            local item
            if worn then item = worn[slot] else item = GetInventoryItemID("player", slot) end
            if item and AnyID(atom, function(id) return id == item end) then return true end
        end
        return false
    end,
    enchant = function(atom)
        local locations
        if atom.set then
            local setID = SetID(atom.set)
            locations = setID and C_EquipmentSet.GetItemLocations(setID)
            if not locations then return nil end
        end
        local result = false
        for _, slot in ipairs(atom.slots) do
            local enchant = SlotEnchant(slot, locations)
            if enchant == nil then
                result = nil
            elseif AnyID(atom, function(id) return id == enchant end) then
                return true
            end
        end
        return result
    end,
    item = function(atom) return CountItems(atom) >= atom.count end,
    rep = function(atom)
        for _, id in ipairs(atom.ids) do
            local data = C_Reputation.GetFactionDataByID(id)
            if not data then return nil end
            if data.reaction > atom.standing then return true end
            if data.reaction == atom.standing
                and data.currentStanding - data.currentReactionThreshold >= atom.points then return true end
        end
        return false
    end,
    char = function() return true end,   -- see Evaluate
}
CHECK.owned, CHECK.charges = CHECK.item, CHECK.item

--------------------------------------------------------------------------------
-- Reading a condition
--------------------------------------------------------------------------------
local function Tokens(text)
    local tokens, pos = {}, 1
    while true do
        pos = text:find("%S", pos)
        if not pos then return tokens end
        local c = text:sub(pos, pos)
        if c == "(" or c == ")" then
            tokens[#tokens + 1], pos = c, pos + 1
        else
            local start, quoted = pos, false
            while pos <= #text do
                c = text:sub(pos, pos)
                if c == '"' then quoted = not quoted
                elseif not quoted and c:find("[%s()]") then break end
                pos = pos + 1
            end
            if quoted then error("quote") end
            tokens[#tokens + 1] = text:sub(start, pos - 1)
        end
    end
end

local function Unquote(s) return s and (s:gsub('"', "")) end

local function ReadIDs(s)
    local ids = {}
    for id in ((s or "") .. "/"):gmatch("([^/]*)/") do
        ids[#ids + 1] = tonumber(id:match("^%d+$")) or error("id")
    end
    return ids
end

local function ReadNumber(s, default)
    if s == nil then return default end
    return tonumber(s:match("^%d+$")) or error("number")
end

local function ReadAtom(token)
    local kind, rest = token:match("^(%a+):(.+)$")
    kind = kind and kind:lower()
    if not CHECK[kind or ""] then error("kind") end
    local atom = { kind = kind }
    local value, label = rest:match("^(.-)=(.+)$")
    if value then rest, atom.label = value, Unquote(label) end
    if kind == "char" then
        atom.name = Unquote(rest)
        return atom
    end
    local before, set = rest:match("^(.-)@(.+)$")
    if before then
        if kind ~= "equipped" and kind ~= "enchant" then error("set") end
        rest, atom.set = before, Unquote(set)
    end
    local parts = { strsplit(":", rest) }
    local max = 1
    if kind == "enchant" then
        atom.slots = ALL_SLOTS
        if #parts == 2 then atom.slots = SLOTS[table.remove(parts, 1):lower()] or error("slot") end
    elseif kind == "item" or kind == "owned" or kind == "charges" then
        max, atom.count = 2, ReadNumber(parts[2], 1)
    elseif kind == "rep" then
        max = 3
        atom.standing = STANDINGS[(parts[2] or ""):lower()] or error("standing")
        atom.points = ReadNumber(parts[3], 0)
    end
    if #parts > max then error("parts") end
    atom.ids = ReadIDs(parts[1])
    return atom
end

local function Parse(text)
    local tokens, pos, atoms = Tokens(text), 1, {}
    local ReadOr
    local function Word() return tokens[pos] and tokens[pos]:lower() end
    local function ReadOne(op)
        if Word() == "not" then
            pos = pos + 1
            return { op = "not", ReadOne("not") }
        end
        local token = tokens[pos] or error("end")
        pos = pos + 1
        if token == "(" then
            local inner = ReadOr(op)
            if tokens[pos] ~= ")" then error(")") end
            pos = pos + 1
            return inner
        end
        local atom = ReadAtom(token)
        atom.joined = #atoms > 0 and op or op == "not" and op or nil   -- the word in front of it, for the tooltip
        atoms[#atoms + 1] = atom
        return atom
    end
    local function Chain(word, read)
        return function(op)
            local node = { op = word, read(op) }
            while Word() == word do
                pos = pos + 1
                node[#node + 1] = read(word)
            end
            return #node == 1 and node[1] or node
        end
    end
    local ReadAnd = Chain("and", ReadOne)
    ReadOr = Chain("or", ReadAnd)
    local tree = ReadOr()
    if tokens[pos] then error("rest") end
    return { tree = tree, atoms = atoms }
end

local parsed = {}
local function Condition(text)
    if parsed[text] == nil then
        local ok, result = pcall(Parse, text)
        parsed[text] = ok and result or false
    end
    return parsed[text]
end

-- Three states: what cannot be told stays that way unless the rest decides
local function Walk(node, since)
    if node.kind then
        local ok, result, at = pcall(CHECK[node.kind], node, since)
        if not ok then return nil end
        return result, at
    end
    if node.op == "not" then
        local result = Walk(node[1], since)
        if result == nil then return nil end
        return not result
    end
    local stop = node.op == "or"   -- the value that decides at once
    local unknown, latest = false, nil
    for _, child in ipairs(node) do
        local result, at = Walk(child, since)
        if result == stop then return result, at end
        if result == nil then unknown = true end
        if at and (not latest or at > latest) then latest = at end
    end
    if unknown then return nil end
    return not stop, latest
end

local function Evaluate(text, since)
    local condition = Condition(text)
    if not condition then return nil end
    local name, full = CharNames()
    for _, atom in ipairs(condition.atoms) do
        if atom.kind == "char" and atom.name ~= name and atom.name ~= full then return nil end
    end
    return Walk(condition.tree, since)
end
ns.EvaluateCondition, ns.ParseCondition = Evaluate, Condition

--------------------------------------------------------------------------------
-- Boxes
--------------------------------------------------------------------------------
-- -> { { condition, done, taskID, number = of a typed box }, ... }
local function BoxesOf(noteID, note)
    local boxes = {}
    local body = note and note.body
    if type(body) ~= "string" or not body:find("{if:", 1, true) then return boxes end
    local typed = ns.ReadCheckboxes(body)
    local entries = note.additionsBoxes or {}
    for i, box in ipairs(typed) do
        if box.condition then
            local entry = #entries == #typed and entries[i]
            local taskID = entry and entry.id and BNB.TasksEnabled() and Task.FindTask(noteID, entry.id) and entry.id
            boxes[#boxes + 1] = { condition = box.condition, done = box.done, taskID = taskID or nil, number = i }
        end
    end
    for id, taskID, condition in (ns.ProtectCode(body))
        :gmatch("{link%*cntask:([^:*}]+):([^*}]+)%*[^}]*}%s*{if:([^{}]*)}") do
        if id == noteID and Task.FindTask(noteID, taskID) then
            boxes[#boxes + 1] = { condition = condition, taskID = taskID }
        end
    end
    return boxes
end

-- Kills before this time do not count for the box any more; also how it resets
local function Since(note, task)
    if not task then return 0 end
    local list = note.taskList or {}
    local reset, every = task.resetType, task.resetEvery
    if reset == nil then reset, every = list.resetType, every or list.resetEvery end
    local now, since = time(), 0
    if reset == "daily" and C_DateAndTime.GetSecondsUntilDailyReset then
        since = now + C_DateAndTime.GetSecondsUntilDailyReset() - 86400
    elseif reset == "weekly" and C_DateAndTime.GetSecondsUntilWeeklyReset then
        since = now + C_DateAndTime.GetSecondsUntilWeeklyReset() - 7 * 86400
    elseif reset == "days" then
        since = now - (every or 1) * 86400
    end
    return math.max(since, task.lastReset or 0, db.ignore[task.id] or 0), reset
end

local function UpdateNote(noteID)
    local note = BNB.GetNote(noteID)
    if not note then return end
    local boxes = BoxesOf(noteID, note)
    if #boxes == 0 then return end

    local automatic, parents, typed = {}, {}, {}
    local changed, anyTyped = false, false
    for _, box in ipairs(boxes) do
        if box.taskID then automatic[box.taskID] = true end
    end
    for _, box in ipairs(boxes) do
        local task = box.taskID and Task.FindTask(noteID, box.taskID)
        local since, reset = Since(note, task)
        local result, at = Evaluate(box.condition, since)
        if task then
            if result ~= nil and result ~= (task.completed or false) then
                task.completed = result
                task.completedAt = result and (reset == "days" and at or time()) or nil
                changed = true
                if task.parentID then parents[task.parentID] = true end
            end
        elseif result ~= nil and result ~= box.done then
            typed[box.number], anyTyped = result, true
        end
    end
    -- As in BigNoteBox: a task is done when all its sub-tasks are
    for parentID in pairs(parents) do
        local parent = Task.FindTask(noteID, parentID)
        if parent and not automatic[parentID] then
            local done = true
            for _, sub in ipairs(Task.GetSubTasks(noteID, parentID)) do done = done and sub.completed or false end
            if done ~= (parent.completed or false) then
                parent.completed, parent.completedAt = done, done and time() or nil
            end
        end
    end
    if changed then
        BNB.UpdateNote(noteID, {}, { noTouch = true })
        Task.NotifyTasksChanged(noteID)
    end
    if anyTyped then
        ns.SaveTyped(noteID)
        note = BNB.GetNote(noteID)
        local body = ns.SetCheckboxes(note.body, function(n) return typed[n] end)
        if body ~= note.body then ns.SetBody(noteID, body) end
    end
end

local watched = {}   -- notes with conditions
local dirty, all, queued = {}, false, false

local function Run()
    queued = false
    if not ready then return end
    local ids = {}
    for noteID in pairs(all and watched or dirty) do ids[#ids + 1] = noteID end
    wipe(dirty)
    all = false
    for _, noteID in ipairs(ids) do UpdateNote(noteID) end
end

local function Queue(noteID)
    if noteID then dirty[noteID] = true else all = true end
    if queued then return end
    queued = true
    -- After TaskSync.lua, and once for a burst of events
    C_Timer.After(0.3, Run)
end

local function Watch(noteID)
    local note = noteID and BNB.GetNote(noteID)
    local has = note and type(note.body) == "string" and note.body:find("{if:", 1, true)
    if noteID then watched[noteID] = has and true or nil end
    if has then Queue(noteID) end
end

-- Unticked by hand: the kill that ticked it does not count any more
local ToggleTask = Task.ToggleTask
function Task.ToggleTask(noteID, ...)
    local done = {}
    if db and watched[noteID] then
        for _, task in ipairs(Task.GetTasks(noteID)) do
            if task.completed then done[#done + 1] = task end
        end
    end
    local result = ToggleTask(noteID, ...)
    for _, task in ipairs(done) do
        if not task.completed then db.ignore[task.id] = time() end
    end
    return result
end

local OWNER = ADDON .. "Conditions"
BNB.RegisterMessage(OWNER, "TasksChanged", function(_, noteID)
    if noteID and watched[noteID] then Queue(noteID) end
end)
BNB.RegisterMessage(OWNER, "NoteChanged", function(_, noteID, fields)
    if fields and fields.body then Watch(noteID) end
end)
BNB.RegisterMessage(OWNER, "NoteCreated", function(_, noteID) Watch(noteID) end)
BNB.RegisterMessage(OWNER, "NoteRestored", function(_, noteID) Watch(noteID) end)

--------------------------------------------------------------------------------
-- Game events
--------------------------------------------------------------------------------
local function Secret(value) return issecretvalue and issecretvalue(value) or false end

local frame = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "PARTY_KILL", "ENCOUNTER_END",
    "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED",
    "BAG_UPDATE_DELAYED", "UPDATE_FACTION",
}) do
    pcall(frame.RegisterEvent, frame, event)   -- not every client knows every one
end

frame:SetScript("OnEvent", function(_, event, a, b, _, _, success)
    if event == "PLAYER_LOGIN" then
        LoadDB()
        -- BigNoteBox, TaskSync.lua and addons that bring notes come first
        C_Timer.After(4, function()
            ready = true
            local ndb = BNB.NotesDB()
            for id in pairs(ndb and ndb.notes or {}) do Watch(id) end
        end)
        return
    end
    if not db then return end
    if event == "ENCOUNTER_END" then
        if Secret(a) or Secret(success) or success ~= 1 then return end
        db.boss[a] = { at = time(), name = not Secret(b) and b or nil }
    elseif event == "PARTY_KILL" then
        if Secret(b) or type(b) ~= "string" then return end
        local id = tonumber(b:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
        if not id then return end
        local used = false
        for noteID in pairs(watched) do
            for _, box in ipairs(BoxesOf(noteID, BNB.GetNote(noteID))) do
                local condition = Condition(box.condition)
                for _, atom in ipairs(condition and condition.atoms or {}) do
                    if atom.kind == "kill" and tContains(atom.ids, id) then used = true end
                end
            end
        end
        if not used then return end
        db.npc[id] = time()
    elseif event == "UNIT_INVENTORY_CHANGED" and a ~= "player" then
        return
    end
    if next(watched) then Queue() end
end)

--------------------------------------------------------------------------------
-- Tooltip
--------------------------------------------------------------------------------
local function Names(atom, nameOf)
    local names = {}
    for i, id in ipairs(atom.ids) do names[i] = nameOf(id) or "#" .. id end
    return table.concat(names, " / ")
end

local function StandingName(n) return _G["FACTION_STANDING_LABEL" .. n] or STANDINGS[n] end

local function ItemName(id) return C_Item.GetItemNameByID(id) end

local function Describe(atom)
    local kind = atom.kind
    if kind == "char" then return L.char:format(atom.name) end
    if kind == "rep" then
        local name = Names(atom, function(id)
            local data = C_Reputation.GetFactionDataByID(id)
            return data and data.name
        end)
        local text = L.rep:format(atom.label or name, StandingName(atom.standing))
        if atom.points > 0 then text = text .. " " .. atom.points end
        local data = #atom.ids == 1 and C_Reputation.GetFactionDataByID(atom.ids[1])
        if data then
            text = text .. (" (%s %d)"):format(StandingName(data.reaction),
                data.currentStanding - data.currentReactionThreshold)
        end
        return text
    end
    local what = atom.label
    if not what and kind == "quest" then
        what = Names(atom, function(id) return C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id) end)
    elseif not what and kind == "kill" then
        what = Names(atom, NPCName)
    elseif not what and kind == "boss" then
        what = Names(atom, function(id) return db.boss[id] and db.boss[id].name end)
    elseif not what and kind == "enchant" then
        what = Names(atom, function() end)
    elseif not what then
        what = Names(atom, ItemName)
    end
    if atom.count and atom.count > 1 then
        what = ("%s (%d/%d)"):format(what, CountItems(atom), atom.count)
    end
    if atom.set then return L[kind .. "Set"]:format(atom.set, what) end
    return L[kind]:format(what)
end

-- which = task id or number of a typed box
function ns.ShowConditionTooltip(owner, noteID, which)
    local note = BNB.GetNote(noteID)
    if not (note and db) then return end
    for _, box in ipairs(BoxesOf(noteID, note)) do
        if box.taskID == which or box.number == which then
            GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
            GameTooltip:AddLine(L.TITLE, 1, 0.82, 0)
            local condition = Condition(box.condition)
            if not condition then
                GameTooltip:AddLine(L.BAD:format(box.condition), 1, 0.4, 0.4, true)
            else
                local since = Since(note, box.taskID and Task.FindTask(noteID, box.taskID))
                local first = true
                for _, atom in ipairs(condition.atoms) do
                    local _, result = pcall(CHECK[atom.kind], atom, since)
                    local ok, text = pcall(Describe, atom)
                    if not ok then text = atom.kind end
                    if atom.kind == "char" then
                        local name, full = CharNames()
                        result = atom.name == name or atom.name == full
                    elseif atom.kind == "kill" or atom.kind == "boss" then
                        result = result == true
                    end
                    if atom.joined and (atom.joined == "not" or not first) then text = L[atom.joined:upper()] .. " " .. text end
                    if atom.kind == "char" and result then
                        text = nil   -- fulfilled, not worth a line
                    else
                        first = false
                    end
                    if not text then   -- nothing to say
                    elseif result == true then
                        GameTooltip:AddLine(text, 0.45, 0.9, 0.45, true)
                    elseif result == false then
                        GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true)
                    else
                        GameTooltip:AddLine(text .. " (" .. L.UNKNOWN .. ")", 0.6, 0.6, 0.6, true)
                    end
                end
            end
            GameTooltip:Show()
            return
        end
    end
end

--------------------------------------------------------------------------------
-- /bnbadditions: the numbers that are hard to look up
--------------------------------------------------------------------------------
SLASH_BIGNOTEBOXADDITIONS1 = "/bnbadditions"
SlashCmdList.BIGNOTEBOXADDITIONS = function()
    local function Print(title, lines)
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. title .. "|r " .. (#lines == 0 and L.NONE or ""))
        for _, line in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage("  " .. line) end
    end
    local enchants, sets, bosses = {}, {}, {}
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        local enchant = EnchantOf(link)
        if enchant and enchant ~= 0 then
            local slotName = slot
            for name, slots in pairs(SLOTS) do
                if tContains(slots, slot) then slotName = name end
            end
            enchants[#enchants + 1] = ("%s  enchant:%s:%d"):format(link, slotName, enchant)
        end
    end
    for _, id in ipairs(C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs() or {}) do
        sets[#sets + 1] = '@"' .. (C_EquipmentSet.GetEquipmentSetInfo(id)) .. '"'
    end
    for id, boss in pairs(db and db.boss or {}) do
        bosses[#bosses + 1] = ("%s  boss:%d  %s"):format(boss.name or "?", id, date("%Y-%m-%d %H:%M", boss.at))
    end
    table.sort(bosses)
    Print(L.ENCHANTS, enchants)
    Print(L.SETS, sets)
    Print(L.BOSSES, bosses)
end
