-- A table in a note is Markdown's:
--   | Item  | Price |        first row = header
--   |:------|------:|        :--- left, :---: center, ---: right
--   | Cloth | {money:5s} |
-- (WoW stores a typed "|" as "||".) Lines of "¦ a ¦ b ¦" work as well and need
-- no second line; other addons use them to write tables.
--
-- SimpleHTML has no tables. The text gets a marker paragraph (an invisible
-- picture that carries the table's number) and an empty picture as high as the
-- table; the table itself is made of frames over that space. It is placed one
-- frame after each time BigNoteBox has drawn the text, which always ends in
-- SetHeight. A cell is a render frame of BigNoteBox, so links, tooltips and
-- icons work in it as in the text.

local ADDON, ns = ...
local AM = ns.AM
if not AM then return end

local BLANK = "Interface\\AddOns\\" .. ADDON .. "\\Media\\blank"
local PAD_X, PAD_Y = 8, 5
local EDGE = 4             -- kept free at the right edge of the text
local FALLBACK_WIDTH = 400 -- BigNoteBox did not say how wide the text is
local TOLERANCE = 3        -- reserved space may be this much off

local HEADER_COLOR = { 1, 0.82, 0, 0.16 }
local STRIPE_COLOR = { 1, 1, 1, 0.045 }
local LINE_COLOR = { 1, 1, 1, 0.16 }

local ApplyFonts = AM.ApplyFontsToRenderFrame

--------------------------------------------------------------------------------
-- Reading tables
--------------------------------------------------------------------------------
-- The cells of a line, or nil. "||" is a typed pipe, any other "|x" an escape
-- code (color, link, picture) that belongs to the cell.
local function SplitRow(line)
    line = line:match("^%s*(.-)%s*$")
    local sep = line:sub(1, 2)   -- "||" and "¦" are both two bytes long
    if (sep ~= "||" and sep ~= "¦") or #line < 5 then return nil end
    local cells, start, pos = {}, 3, 3
    while pos <= #line do
        local two = line:sub(pos, pos + 1)
        if two == sep then
            cells[#cells + 1] = line:sub(start, pos - 1):match("^%s*(.-)%s*$")
            pos = pos + 2
            start = pos
        elseif two:sub(1, 1) == "|" then
            pos = pos + 2
        else
            pos = pos + 1
        end
    end
    if start <= #line or #cells == 0 then return nil end
    return cells, sep
end

local function ReadAligns(cells)
    local aligns = {}
    for i, cell in ipairs(cells or {}) do
        local left, right = cell:match("^(:?)%-+(:?)$")
        if not left then return nil end
        aligns[i] = right == ":" and (left == ":" and "c" or "r") or "l"
    end
    return cells and aligns
end

local sources, byText = {}, {}   -- every table seen, [id] and [its text] -> id

local function AddSource(rows, aligns)
    local parts = { table.concat(aligns, ",") }
    for _, cells in ipairs(rows) do parts[#parts + 1] = table.concat(cells, "\1") end
    local text = table.concat(parts, "\2")
    local id = byText[text]
    if not id then
        id = #sources + 1
        sources[id] = { rows = rows, aligns = aligns, columns = #rows[1] }
        byText[text] = id
    end
    return id
end

-- Takes the tables out of the note's text and leaves a placeholder paragraph
function ns.ExtractTables(text, restore)
    if not (text:find("¦", 1, true) or text:find("||", 1, true)) then return text end
    local lines = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end

    local out, found = {}, false
    local open            -- the {p} / {h1} block the current line is in
    local reopen = ""     -- the table ended a block that goes on after it
    local i = 1
    while i <= #lines do
        local first, last = i, nil
        local prefix, line = lines[i]:match("^({p:?[clr]?})(.*)$")
        line = line or lines[i]
        local rows, sep = {}, nil
        while line do
            local bare, suffix = line:match("^(.-)({/p})%s*$")
            local cells, s = SplitRow(bare or line)
            if not cells or (sep and s ~= sep) then break end
            rows[#rows + 1], sep, last = cells, s, i
            i = i + 1
            if suffix then last = "closed"; break end
            line = lines[i]
        end
        local aligns = ReadAligns(rows[2])
        if #rows > 0 and (aligns or sep == "¦") then
            if aligns then table.remove(rows, 2) end
            aligns = aligns or {}
            local columns = #rows[1]
            for _, cells in ipairs(rows) do
                for c = 1, columns do cells[c] = restore(cells[c] or "") end
                for c = #cells, columns + 1, -1 do cells[c] = nil end
            end
            for c = 1, columns do aligns[c] = aligns[c] or "l" end
            for c = #aligns, columns + 1, -1 do aligns[c] = nil end
            out[#out + 1] = "{p}@@BNBTABLE" .. AddSource(rows, aligns) .. "@@{/p}"
            found = true
            open = prefix or open
            if last == "closed" then open = nil end
            reopen = open or ""
        else
            i = first
            line = lines[i]
            for close, tag in line:gmatch("{(/?)([hp]%d?:?[clr]?)}") do
                open = close == "" and "{" .. tag .. "}" or nil
            end
            out[#out + 1] = reopen .. line
            reopen = ""
            i = i + 1
        end
    end
    return table.concat(out, "\n"), found
end

--------------------------------------------------------------------------------
-- Measuring
--------------------------------------------------------------------------------
local fontsOf = setmetatable({}, { __mode = "k" })   -- render frame -> { size, look }
local lastFonts = {}
local ours = setmetatable({}, { __mode = "k" })      -- our own render frames

local probe, ruler
local function Probe()
    if not probe then
        -- Shown but out of sight: a hidden frame may not lay its text out
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetSize(10, 10)
        holder:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -2000, 2000)
        holder:SetAlpha(0)
        probe = AM.CreateRenderFrame(nil, holder)
        ours[probe] = true
        probe:SetPoint("TOPLEFT")
        ruler = holder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        ruler:SetWordWrap(false)
    end
    return probe
end

local ENTITIES = { lt = "<", gt = ">", quot = '"', apos = "'", amp = "&" }
local function PlainWidth(html)
    local text = html:gsub("<[^>]+>", ""):gsub("&(%a+);", ENTITIES)
    ruler:SetText(text)
    local full = math.ceil(ruler:GetStringWidth()) + 2
    -- The longest word, which should not be broken; pictures count as one
    local word = 0
    text = text:gsub("|T.-|t", "WW"):gsub("|A.-|a", "WW"):gsub("|H.-|h", ""):gsub("|h", "")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    for w in text:gmatch("[^ ]+") do
        ruler:SetText(w)
        word = math.max(word, math.ceil(ruler:GetStringWidth()) + 2)
    end
    return full, math.min(word, full)
end

local function CellHTML(cell, align, header)
    cell = cell:gsub("{/?[hp]%d?:?[clr]?}", "")
    if cell == "" then return nil end
    if header and not cell:find("{col:", 1, true) then cell = "{col:ffd100}" .. cell .. "{/col}" end
    local html = ns.ToHTML("{p:" .. align .. "}" .. cell .. "{/p}")
    return (html:gsub("<P><br/></P></BODY>", "</BODY>"))   -- the gap after a paragraph
end

-- Column widths for the room there is: every column gets its longest word,
-- what is left goes to the columns by how much more they need
local function FitColumns(full, word, room)
    local sumFull, sumWord = 0, 0
    for c = 1, #full do sumFull, sumWord = sumFull + full[c], sumWord + word[c] end
    local widths = {}
    for c = 1, #full do
        if sumFull <= room then widths[c] = full[c]
        elseif sumWord >= room then widths[c] = math.max(8, math.floor(word[c] * room / sumWord))
        else widths[c] = math.floor(word[c] + (full[c] - word[c]) * (room - sumWord) / (sumFull - sumWord)) end
    end
    return widths
end

-- Everything needed to draw source `id` in a text `width` wide
local function Layout(id, width, fonts)
    local src = sources[id]
    local p = Probe()
    ApplyFonts(p, fonts.size, fonts.look)
    local path, size, flags = p:GetFont("p")
    if not path then path, size, flags = GameFontNormal:GetFont() end

    local html, keys = {}, { width, path, size, flags or "" }
    for r, cells in ipairs(src.rows) do
        html[r] = {}
        for c = 1, src.columns do
            html[r][c] = CellHTML(cells[c], src.aligns[c], r == 1)
            keys[#keys + 1] = html[r][c] or ""
        end
    end
    local key = table.concat(keys, "\1")
    if src.layout and src.layout.key == key then return src.layout end

    ruler:SetFont(path, size, flags or "")
    local full, word = {}, {}
    for c = 1, src.columns do
        full[c], word[c] = 8, 8
        for r = 1, #html do
            if html[r][c] then
                local f, w = PlainWidth(html[r][c])
                full[c], word[c] = math.max(full[c], f), math.max(word[c], w)
            end
        end
    end
    local widths = FitColumns(full, word, width - EDGE - src.columns * PAD_X * 2)

    local cellHeights, rowHeights, height, total = {}, {}, 0, 0
    for r = 1, #html do
        cellHeights[r] = {}
        local rowHeight = size
        for c = 1, src.columns do
            if html[r][c] then
                p:SetWidth(widths[c])
                p:SetHTML(html[r][c])
                cellHeights[r][c] = p:GetContentHeight() or size
                rowHeight = math.max(rowHeight, cellHeights[r][c])
            end
        end
        rowHeights[r] = math.ceil(rowHeight) + PAD_Y * 2
        height = height + rowHeights[r]
    end
    for c = 1, src.columns do total = total + widths[c] + PAD_X * 2 end

    src.layout = {
        key = key, html = html, widths = widths, cellHeights = cellHeights, rowHeights = rowHeights,
        height = height, width = total,
    }
    return src.layout
end

--------------------------------------------------------------------------------
-- The space in the text
--------------------------------------------------------------------------------
-- The table's number and the picture's height are the "texture size" of the
-- marker, which has no effect on a picture that is shown whole
local MARKER = "|T" .. BLANK .. ":1:1:0:0:%d:%d:0:%d:0:%d|t"
local MARKER_FIND = "|T" .. BLANK:gsub("%p", "%%%0") .. ":1:1:0:0:(%d+):(%d+):[%d:]+|t"

local function SpaceHTML(id, height)
    height = math.max(1, math.floor(height + 0.5))
    return MARKER:format(id, height, id, height)
        .. string.format('</P><img src="%s" width="8" height="%d" align="center"/>', BLANK, height)
end
local SPACE_FIND = MARKER_FIND .. '</P><img src="[^"]+" width="8" height="%d+" align="center"/>'

function ns.ReserveSpace(html, width)
    if not width or width < 40 then width = FALLBACK_WIDTH end
    return (html:gsub("@@BNBTABLE(%d+)@@</P>", function(id)
        id = tonumber(id)
        local layout = Layout(id, width, lastFonts)
        return SpaceHTML(id, layout.height - (lastFonts.size or 12))
    end))
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------
local function Region(t, kind, index)
    local r = t[kind][index]
    if not r then
        r = t:CreateTexture(nil, kind == "lines" and "BORDER" or "BACKGROUND")
        t[kind][index] = r
    end
    r:ClearAllPoints()
    r:Show()
    return r
end

local function HideRest(list, from)
    for i = from, #list do list[i]:Hide() end
end

-- What a press in the text around the table does (menu, double click)
local function Forward(cell, script)
    cell:HookScript(script, function(self, ...)
        local text = self._textFrame
        local handler = text and text:GetScript(script)
        if handler then handler(text, ...) end
    end)
end

local function GetCell(t, index, textFrame)
    local cell = t.cells[index]
    if not cell then
        cell = AM.CreateRenderFrame(nil, t)
        ours[cell] = true
        cell._textFrame = textFrame
        ns.HandleCheckboxes(cell, textFrame)
        Forward(cell, "OnMouseDown")
        Forward(cell, "OnMouseUp")
        t.cells[index] = cell
    end
    cell:ClearAllPoints()
    cell:Show()
    return cell
end

local function FillTable(t, textFrame, src, layout, fonts)
    if t.key == layout.key then return end
    t.key = layout.key
    t:SetSize(layout.width, layout.height)

    local px = PixelUtil and PixelUtil.GetNearestPixelSize
        and PixelUtil.GetNearestPixelSize(1, t:GetEffectiveScale(), 1) or 1
    local fills, lines, cells = 0, 0, 0
    local function Line(x, y, w, h)
        lines = lines + 1
        local l = Region(t, "lines", lines)
        l:SetColorTexture(unpack(LINE_COLOR))
        l:SetPoint("TOPLEFT", x, -y)
        l:SetSize(w, h)
    end

    local y = 0
    for r, rowHeight in ipairs(layout.rowHeights) do
        if r == 1 or r % 2 == 1 then
            fills = fills + 1
            local fill = Region(t, "fills", fills)
            fill:SetColorTexture(unpack(r == 1 and HEADER_COLOR or STRIPE_COLOR))
            fill:SetPoint("TOPLEFT", 0, -y)
            fill:SetSize(layout.width, rowHeight)
        end
        Line(0, y, layout.width, px)
        local x = 0
        for c = 1, src.columns do
            local html = layout.html[r][c]
            if html then
                cells = cells + 1
                local cell = GetCell(t, cells, textFrame)
                ApplyFonts(cell, fonts.size, fonts.look)
                cell:SetWidth(layout.widths[c])
                cell:SetPoint("TOPLEFT", x + PAD_X, -(y + (rowHeight - layout.cellHeights[r][c]) / 2))
                cell:SetHTML(html)
                -- Without a link the mouse goes through to the text
                cell:EnableMouse(html:find("<a ", 1, true) ~= nil or html:find("|H", 1, true) ~= nil)
            end
            x = x + layout.widths[c] + PAD_X * 2
        end
        y = y + rowHeight
    end
    Line(0, y - px, layout.width, px)
    local x = 0
    Line(0, 0, px, layout.height)
    for c = 1, src.columns do
        x = x + layout.widths[c] + PAD_X * 2
        Line(x - px, 0, px, layout.height)
    end
    HideRest(t.fills, fills + 1)
    HideRest(t.lines, lines + 1)
    HideRest(t.cells, cells + 1)
end

local function Attach(rf)
    local layer = CreateFrame("Frame", nil, rf)
    layer:SetAllPoints(rf)
    layer:EnableMouse(false)
    local shown = {}
    local pending, retries, fixed = false, 0, 0

    local Queue

    local function Draw()
        if not rf:IsVisible() then return end
        local width = rf:GetWidth() or 0
        local left, top = rf:GetLeft(), rf:GetTop()
        local markers, ready = {}, left ~= nil and top ~= nil
        for _, region in ipairs({ rf:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:IsShown() then
                local id, reserved = (region:GetText() or ""):match(MARKER_FIND)
                if id and sources[tonumber(id)] then
                    markers[#markers + 1] = { id = tonumber(id), reserved = tonumber(reserved), fs = region }
                    if not region:GetTop() then ready = false end
                end
            end
        end
        if #markers > 0 and (not ready or width < 40) then
            -- SimpleHTML has not laid the text out yet
            if retries < 5 then
                retries = retries + 1
                C_Timer.After(0.1, Queue)
            end
            return
        end
        retries = 0

        local fonts = fontsOf[rf] or lastFonts
        local heights, wrong = {}, false
        for _, m in ipairs(markers) do
            m.layout = Layout(m.id, width, fonts)
            heights[m.id] = m.layout.height - (m.fs:GetHeight() or 0)
            if math.abs(heights[m.id] - m.reserved) > TOLERANCE and m.layout.height > (m.fs:GetHeight() or 0) then
                wrong = true
            end
        end
        -- BigNoteBox sometimes sets the note's font after making the html, so
        -- the space was made for another font: put the right heights in
        if wrong and fixed < 2 and rf._bnbHTML then
            fixed = fixed + 1
            local html = rf._bnbHTML:gsub(SPACE_FIND, function(id, old)
                id = tonumber(id)
                return SpaceHTML(id, heights[id] or tonumber(old))
            end)
            getmetatable(rf).__index.SetText(rf, html)
            rf:SetHeight(rf:GetContentHeight())   -- queues the next Draw
            return
        end
        fixed = 0

        layer:SetFrameLevel(rf:GetFrameLevel() + 3)
        for i, m in ipairs(markers) do
            local t = shown[i]
            if not t then
                t = CreateFrame("Frame", nil, layer)
                t:EnableMouse(false)
                t.fills, t.lines, t.cells = {}, {}, {}
                shown[i] = t
            end
            FillTable(t, rf, sources[m.id], m.layout, fonts)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", layer, "TOPLEFT", 0, m.fs:GetTop() - top)
            t:Show()
        end
        HideRest(shown, #markers + 1)
    end

    -- Always a frame later, never inside the client's layout pass
    function Queue()
        if pending then return end
        pending = true
        C_Timer.After(0, function()
            pending = false
            Draw()
        end)
    end
    hooksecurefunc(rf, "SetHeight", Queue)
    hooksecurefunc(rf, "SetWidth", Queue)
    rf:HookScript("OnShow", Queue)
end

-- BigNoteBox sets the fonts of every text it draws, so this sees them all
hooksecurefunc(AM, "ApplyFontsToRenderFrame", function(rf, size, look)
    if not rf or ours[rf] then return end
    if not fontsOf[rf] then
        Attach(rf)
        ns.HandleCheckboxes(rf)
    end
    lastFonts = {
        size = size or BigNoteBoxDB and BigNoteBoxDB.fontSize or BigNoteBox.DEFAULTS.fontSize, look = look,
    }
    fontsOf[rf] = lastFonts
end)
