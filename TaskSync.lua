-- Keeps one BigNoteBox task for every checkbox typed in a note's text.
--   text changed -> tasks are created, renamed, removed and ticked to match
--   task changed -> [ ] / [x] in the text follows (ticks and resets)
-- note.additionsBoxes lists the text's boxes in order, as last synced:
-- { id = task id, label = its text, done = its state }. An entry whose task is
-- gone was deleted in the task list: its box stays, the task does not return.

local ADDON, ns = ...
if not ns.AM then return end

local BNB = BigNoteBox
local Task = BNB.Task
if not (Task and Task.ToggleTask and Task.NotifyTasksChanged and BNB.TasksEnabled and BNB.RegisterMessage) then return end

local bodyChanged, tasksChanged = {}, {}
local removedDone = {}   -- [task id]: ticked and removed at once by BigNoteBox ("remove finished tasks")

local function TasksByID(note)
    local byID = {}
    for _, task in ipairs(note.tasks or {}) do byID[task.id] = task end
    return byID
end

-- Finds the entry of each box again: first by its text, then a box whose text
-- changed by its place, right after the entry the box above it belongs to
local function Match(boxes, old)
    local entryOf, used = {}, {}
    for i, box in ipairs(boxes) do
        for k, entry in ipairs(old) do
            if not used[k] and entry.id and entry.label == box.label then
                entryOf[i], used[k] = k, true
                break
            end
        end
    end
    for i in ipairs(boxes) do
        if not entryOf[i] then
            local k = (i == 1 and 0 or entryOf[i - 1] or -1) + 1
            if k > 0 and old[k] and not used[k] then entryOf[i], used[k] = k, true end
        end
    end
    return entryOf, used
end

-- The text wins
local function SyncTasks(noteID)
    bodyChanged[noteID] = nil
    local note = BNB.GetNote(noteID)
    if not note then return end
    local old = note.additionsBoxes or {}
    local boxes = ns.ReadCheckboxes(note.body or "")
    if #boxes == 0 and #old == 0 then return end

    local tasks, entryOf, used = TasksByID(note), Match(boxes, old)
    local entries, ours, changed, rebuilt = {}, {}, false, false
    local list = note.taskList or {}
    local parent   -- the task sub-tasks go under
    for i, box in ipairs(boxes) do
        local was = old[entryOf[i]]
        local entry = { id = was and was.id, label = box.label, done = box.done }
        local task = entry.id and tasks[entry.id]
        local reopened = was and was.done and not box.done
        if not task and box.label ~= "" and (not entry.id or reopened) then
            entry.id = "bna-" .. BNB.GenerateID()
            task = {
                id = entry.id, text = box.label, completed = false,
                resetType = list.resetType, resetEvery = list.resetEvery,
            }
            rebuilt = true
        end
        if task then
            if was and was.label ~= box.label and box.label ~= "" then task.text, changed = box.label, true end
            if (task.completed or false) ~= box.done then
                task.completed, task.completedAt, changed = box.done, box.done and time() or nil, true
            end
            local parentID = box.indented and parent or nil
            if task.parentID ~= parentID then task.parentID, rebuilt = parentID, true end
            if not box.indented then parent = task.id end
            ours[#ours + 1] = task
        elseif not box.indented then
            parent = nil
        end
        entries[i] = entry
        if entryOf[i] and i > 1 and entryOf[i - 1] and entryOf[i] < entryOf[i - 1] then rebuilt = true end
    end

    local gone = {}
    for k, entry in ipairs(old) do
        if not used[k] and entry.id and tasks[entry.id] then gone[entry.id], rebuilt = true, true end
    end

    if rebuilt then
        -- The text's tasks in its order, then the ones added in the task list
        local isOurs, others = {}, {}
        for i, task in ipairs(ours) do isOurs[task.id], task.order = true, i end
        for i, task in ipairs(note.tasks or {}) do
            if not isOurs[task.id] and not gone[task.id] then others[#others + 1] = { task = task, place = i } end
        end
        table.sort(others, function(a, b)
            local x, y = a.task.order or 0, b.task.order or 0
            if x ~= y then return x < y end
            return a.place < b.place
        end)
        for _, other in ipairs(others) do
            if gone[other.task.parentID] then other.task.parentID = nil end
            ours[#ours + 1] = other.task
            other.task.order = #ours
        end
        BNB.UpdateNote(noteID, { tasks = ours }, { noTouch = true })
    elseif changed then
        BNB.UpdateNote(noteID, {}, { noTouch = true })
    end
    note.additionsBoxes = #entries > 0 and entries or nil
    if rebuilt or changed then Task.NotifyTasksChanged(noteID) end
end

-- What changed on a task since the last sync wins, for that box only
local function SyncText(noteID)
    tasksChanged[noteID] = nil
    local note = BNB.GetNote(noteID)
    if not note then return end
    local tasks, state, any = TasksByID(note), {}, false
    for _, entry in ipairs(note.additionsBoxes or {}) do
        if entry.id then
            local task = tasks[entry.id]
            local done
            if task then done = task.completed or false
            elseif removedDone[entry.id] then done = true end
            removedDone[entry.id] = nil
            if done ~= nil and done ~= entry.done then state[entry.id], any = done, true end
        end
    end
    if any then ns.SaveTyped(noteID) end
    if bodyChanged[noteID] then SyncTasks(noteID) end
    if not any then return end

    local entries = note.additionsBoxes or {}
    local body = ns.SetCheckboxes(note.body or "", function(n)
        local entry = entries[n]
        if not (entry and entry.id) or state[entry.id] == nil then return nil end
        entry.done = state[entry.id]
        return entry.done
    end)
    if body ~= note.body then ns.SetBody(noteID, body) end
end

local queued = false
local function Run()
    queued = false
    if not BNB.TasksEnabled() then
        wipe(bodyChanged)
        wipe(tasksChanged)
        return
    end
    local ids = {}
    for id in pairs(tasksChanged) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do SyncText(id) end
    ids = {}
    for id in pairs(bodyChanged) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do SyncTasks(id) end
end

-- A frame later: BigNoteBox is still in the middle of its own change
local function Queue(set, noteID)
    if not noteID then return end
    set[noteID] = true
    if queued then return end
    queued = true
    C_Timer.After(0, Run)
end

-- A click on box `number` in the text -> true when its task took it
function ns.ToggleBoxTask(noteID, number)
    if not BNB.TasksEnabled() then return false end
    if tasksChanged[noteID] then SyncText(noteID) end
    SyncTasks(noteID)
    local note = BNB.GetNote(noteID)
    local entry = note and note.additionsBoxes and note.additionsBoxes[number]
    if not (entry and entry.id and Task.FindTask(noteID, entry.id)) then return false end
    Task.ToggleTask(noteID, entry.id)
    return true
end

local ToggleTask = Task.ToggleTask
function Task.ToggleTask(noteID, taskID, ...)
    local open = {}
    for _, task in ipairs(Task.GetTasks(noteID)) do
        if not task.completed then open[#open + 1] = task end
    end
    local result = ToggleTask(noteID, taskID, ...)
    for _, task in ipairs(open) do
        if task.completed and not Task.FindTask(noteID, task.id) then removedDone[task.id] = true end
    end
    return result
end

local OWNER = ADDON .. "TaskSync"
BNB.RegisterMessage(OWNER, "TasksChanged", function(_, noteID) Queue(tasksChanged, noteID) end)
BNB.RegisterMessage(OWNER, "NoteChanged", function(_, noteID, fields)
    if fields and fields.body then Queue(bodyChanged, noteID) end
end)
BNB.RegisterMessage(OWNER, "NoteCreated", function(_, noteID) Queue(bodyChanged, noteID) end)
BNB.RegisterMessage(OWNER, "NoteRestored", function(_, noteID) Queue(bodyChanged, noteID) end)

-- Notes from before this addon, and tasks that were reset at login
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function()
    C_Timer.After(3, function()
        local db = BNB.NotesDB()
        for id, note in pairs(db and db.notes or {}) do
            if note.additionsBoxes then
                Queue(tasksChanged, id)
            elseif type(note.body) == "string" and note.body:find("%[[ xX]%]") then
                Queue(bodyChanged, id)
            end
        end
    end)
end)
