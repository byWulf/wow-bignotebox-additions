-- The number of open checkboxes at the top right corner of a note's icon, as
-- on a phone's apps: on minimized stickies and in the main window's file view.
-- Hidden at 0.

local ADDON, ns = ...
if not ns.AM then return end

local BNB = BigNoteBox
local Task, SN = BNB.Task, BNB.Sticky
if not BNB.RegisterMessage then return end

local TEXTURE = "Interface\\AddOns\\" .. ADDON .. "\\Media\\badge"
local TEXT_COLOR = { 1, 1, 1 }
local LEVEL = 12   -- frame levels above the host: over the icon's border and markers

local function CountOpen(note)
    local n = 0
    local tasks = {}
    if Task and BNB.TasksEnabled and BNB.TasksEnabled() then
        for _, task in ipairs(note.tasks or {}) do
            tasks[task.id] = true
            if not task.completed then n = n + 1 end
        end
    end
    -- Typed boxes without a task: tasks are switched off, or it was deleted
    if type(note.body) == "string" and note.richMode ~= false and note.body:find("%[ %]") then
        local entries = note.additionsBoxes or {}
        for i, box in ipairs(ns.ReadCheckboxes(note.body)) do
            if not box.done and not (entries[i] and entries[i].id and tasks[entries[i].id]) then n = n + 1 end
        end
    end
    return n
end
ns.CountOpen = CountOpen

local badges = {}   -- [frame the icon is on] = badge

local function GetBadge(host, anchor)
    local badge = badges[host]
    if badge then return badge end
    badge = CreateFrame("Frame", nil, host)
    badge:EnableMouse(false)
    local circle = badge:CreateTexture(nil, "ARTWORK")
    circle:SetTexture(TEXTURE)
    circle:SetAllPoints()
    badge.text = badge:CreateFontString(nil, "OVERLAY")
    badge.text:SetPoint("CENTER", 0, 0)
    badges[host] = badge
    return badge
end

-- room = how far it may stick out at the top before something cuts it off
local function SetBadge(host, anchor, note, iconSize, room)
    local open = note and CountOpen(note) or 0
    if open == 0 then
        if badges[host] then badges[host]:Hide() end
        return false
    end
    local badge = GetBadge(host, anchor)
    local size = math.max(12, math.min(22, math.floor(iconSize * 0.45 + 0.5)))
    local text = open > 99 and "99+" or tostring(open)
    badge.noteID = note.id
    badge:SetSize(size, size)
    badge:ClearAllPoints()
    badge:SetPoint("CENTER", anchor, "TOPRIGHT", -1, math.min(-1, (room or size) - size / 2))
    badge:SetFrameLevel(host:GetFrameLevel() + LEVEL)
    badge.text:SetFont(STANDARD_TEXT_FONT, math.floor(size * (#text > 2 and 0.45 or 0.62) + 0.5), "")
    badge.text:SetTextColor(unpack(TEXT_COLOR))
    badge.text:SetText(text)
    badge:Show()
    return true
end

--------------------------------------------------------------------------------
-- Minimized stickies
--------------------------------------------------------------------------------
local openFrames = SN and SN._kit and SN._kit.openFrames

-- Order of the badges. BigNoteBox gives every window, open sticky and minimized
-- sticky a band of frame levels of its own (UI/WindowStack.lua), so the icon of
-- one minimized sticky covered the badge of its neighbor. The badges go over
-- the highest minimized sticky instead, but stay under a window or an open
-- sticky that is in front of their own icon. They become children of that
-- highest one: the game also ranks a clicked window by a raised level, which
-- its children share and which no frame level of another window's child beats.
local windows = {}   -- [stacked frame that is no minimized sticky] = true
local watched = {}   -- [stacked frame] = true, once its closing is noticed

local isTile = {}    -- [minimized sticky] = true, also after its note was closed

local function MiniTiles()
    local list = {}
    for _, sticky in pairs(openFrames or {}) do
        local tile = sticky._miniTile
        if tile then
            isTile[tile] = true
            if tile:IsVisible() then list[#list + 1] = tile end
        end
    end
    return list
end

local function Overlap(a, b)
    local ax, ay, aw, ah = a:GetScaledRect()
    local bx, by, bw, bh = b:GetScaledRect()
    if not (ax and bx) then return false end
    return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah
end

local function Attach(badge, tile)
    if badge:GetParent() ~= tile then badge:SetParent(tile) end
    badge:SetFrameLevel(tile:GetFrameLevel() + LEVEL)
end

local function PlaceBadges()
    local list = MiniTiles()
    for tile in pairs(isTile) do   -- hidden: takes its badge along
        if badges[tile] and not tile:IsVisible() then Attach(badges[tile], tile) end
    end
    for _, tile in ipairs(list) do
        local badge = badges[tile]
        if badge and badge:IsShown() then
            local strata, own = tile:GetFrameStrata(), tile:GetFrameLevel()
            local limit = math.huge
            for window in pairs(windows) do
                local level = window:GetFrameLevel()
                if level > own and level < limit and window:IsVisible()
                    and window:GetFrameStrata() == strata and Overlap(badge, window) then
                    limit = level
                end
            end
            local top, topLevel = tile, own
            for _, other in ipairs(list) do
                local level = other:GetFrameLevel()
                if level > topLevel and level < limit and other:GetFrameStrata() == strata then
                    top, topLevel = other, level
                end
            end
            Attach(badge, top)
        end
    end
end

if BNB.StackRaise then
    local StackRaise = BNB.StackRaise   -- BigNoteBox always calls it through BNB
    function BNB.StackRaise(top, ...)
        MiniTiles()   -- notices new ones
        if top and not isTile[top] then windows[top] = true end
        if top and not watched[top] then
            watched[top] = true
            -- A closed window no longer holds badges down, a closed minimized
            -- sticky no longer carries any. A child of its own, as a later
            -- SetScript on the window would drop a hook
            CreateFrame("Frame", nil, top):SetScript("OnHide", PlaceBadges)
        end
        for tile in pairs(isTile) do
            -- BigNoteBox measures how far the children reach up: reserve the
            -- room for badges, also while this one has none
            if not tile._bnbaRoom then tile._bnbaRoom = CreateFrame("Frame", nil, tile) end
            tile._bnbaRoom:SetFrameLevel(tile:GetFrameLevel() + LEVEL)
            if badges[tile] then Attach(badges[tile], tile) end
        end
        StackRaise(top, ...)
        PlaceBadges()
    end
end

local function UpdateSticky(noteID)
    local sticky = openFrames and openFrames[noteID]
    local tile = sticky and sticky._miniTile
    if not (tile and sticky._minimized) then return end
    SetBadge(tile, tile, BNB.GetNote(noteID), tile:GetWidth())
    -- At the edge of the screen the badge moves inwards, also while dragging
    if badges[tile] then badges[tile]:SetClampedToScreen(true) end
    if BNB.StackRaise then PlaceBadges() end
end

if openFrames and SN.SetMinimized then
    hooksecurefunc(SN, "SetMinimized", function(noteID) UpdateSticky(noteID) end)
end

--------------------------------------------------------------------------------
-- File view
--------------------------------------------------------------------------------
local tiles = {}

local function UpdateTile(tile)
    local note = tile._noteID and BNB.GetNote(tile._noteID)
    local size = tile._iconSize or tile._icon:GetWidth()
    -- The scroll area cuts off what is above the first row
    local inList = tile._icon:GetPoint(1) == "LEFT"
    local room = inList and math.max(0, (tile:GetHeight() - size) / 2) or 6
    local shown = SetBadge(tile, tile._icon, note, size, room)
    -- The favorite star has the same corner: it moves down to the free right
    -- side. In the list views it is at the end of the row anyway
    local star = tile._mFav
    if not star then return end
    local point, relative, relativePoint, x, y = star:GetPoint(1)
    if shown and point == "TOPRIGHT" then
        tile._bnbaStar = { point, relative, relativePoint, x, y }
        star:ClearAllPoints()
        star:SetPoint("RIGHT", relative, "RIGHT", x, 0)
    elseif not shown and point == "RIGHT" and tile._bnbaStar and relative == tile._bnbaStar[2] then
        star:ClearAllPoints()
        star:SetPoint(unpack(tile._bnbaStar))
    end
end

if BNB.PaintNoteIcon then
    hooksecurefunc(BNB, "PaintNoteIcon", function(host, icon)
        if not (host and host._folderTex and host._icon == icon) then return end   -- only the file view's tiles
        if not tiles[host] then
            tiles[host] = true
            -- The tile is used again for a folder
            hooksecurefunc(icon, "Hide", function()
                if badges[host] then badges[host]:Hide() end
            end)
        end
        -- A frame later: the view places its markers after the icon
        C_Timer.After(0, function() if icon:IsShown() then UpdateTile(host) end end)
    end)
end

--------------------------------------------------------------------------------
-- Changes
--------------------------------------------------------------------------------
local function Update(_, noteID)
    if not noteID then return end
    C_Timer.After(0, function()
        UpdateSticky(noteID)
        for tile in pairs(tiles) do
            if tile._noteID == noteID and tile:IsShown() then UpdateTile(tile) end
        end
    end)
end
BNB.RegisterMessage(ADDON .. "Badge", "TasksChanged", Update)
BNB.RegisterMessage(ADDON .. "Badge", "NoteChanged", Update)
