-- List.lua: the one list everything in the journal is made of. A pane shows lines under each other and scrolls by pixels;
-- only the lines in sight have frames, taken from a pool. A page (Book.lua) hands over plain tables, one per line:
--   row:      { name, icon, cells, indent, arrow = "open" | "closed", fold = click on that sign alone, on = chosen, dim, click, tip, water, bonus }
--   head:     { head = text, count = grey behind it, cells, arrow, click, sorted = "up" | "down" }
-- a line may have an id: the lines of a table and of the list beside a page that stand for the same have the same one
-- (Book.lua slides one into the other);
--   tiles:    { tiles = { { value, label, color, click = function, on = chosen, tip }, ... }, short = room left free at the right }
--   title:    { title, sub, icon }          cap:  { cap = small grey line }
--   note:     { note = grey text, wraps }   advice: { advice = gold text with a bar at its left, wraps }
--   gap:      { gap = height }
--   switch:   { switch = { { name, on, click }, ... } }: buttons in a row
--   prizes:   { prizes = { { id, reward, name, icon, got }, ... } }: icons, each with its name
--   pair:     { pair = { lines, lines } }: two columns, both the same width
--   panel:    { panel = { left, right }, top = a line that stays over the left, left = width of that side, of = what they are of, color = its edge, close = function }: a box under a line of cards. That line
--             goes to the top (the first of them stays under what is over it), the box fills the rest, each side scrolls for itself;
--             the lines around it do not scroll until it is gone
--   host:     { host = frame, height, indent }: a frame of the caller, for lines with controls of their own (Settings.lua)
-- cells stand at the right end of a row, the last one outermost: { text, width, color, bar = 0..1 (a bar instead of a
-- text), click, sorted, arrow = true (an arrow behind it) }; `left = true` puts one before the name. `cells` may be a
-- function: it is asked only for rows in sight. Colors are { r, g, b }.
local _, fm = ...
local L, LF = fm.L, fm.LF
local list = {}
fm.list = list

local ROW, HEAD, ICON, FOLD = 26, 24, 20, 14
local TILE, TILE_GAP = 46, 8
local PAD, GAP = 6, 6     -- at both ends of a row; between two cells
local PAIR_GAP = 12
local PANEL = 10          -- from the edge of a panel to its lines, and between its sides
local BAR_ROOM = 14       -- right of the lines, for the scroll bar; always kept free, so nothing moves
local WHEEL = 52          -- pixels per turn of the wheel
local GLIDE = 0.22        -- seconds: lines fold in and out
list.ROW = ROW

local GOLD, GREY, WHITE = { 1, 0.82, 0 }, { 0.6, 0.6, 0.6 }, { 1, 1, 1 }
list.GOLD, list.GREY, list.WHITE = GOLD, GREY, WHITE
list.GREEN, list.ORANGE, list.RED = { 0.25, 1, 0.25 }, { 1, 0.6, 0.2 }, { 1, 0.25, 0.25 }

local HEIGHTS = { row = ROW, head = HEAD, tiles = TILE + 8, title = 52, cap = 20, switch = 32, prizes = 84, check = 54 }

--------------------------------------------------------------------
-- Drawing helpers
--------------------------------------------------------------------

local function Solid(frame, layer, sub, r, g, b, a)
    local t = frame:CreateTexture(nil, layer, nil, sub or 0)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
list.Solid = Solid

local function Text(frame, font, justify)
    local fs = frame:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetWordWrap(false)
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

local function Tint(fs, color) fs:SetTextColor(color[1], color[2], color[3]) end

-- a flat dark box with a thin edge
local function Box(frame)
    local edge = Solid(frame, "BACKGROUND", -2, 0.33, 0.31, 0.28)
    edge:SetAllPoints()
    local fill = Solid(frame, "BACKGROUND", -1, 0.07, 0.07, 0.08)
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    return edge, fill
end
list.Box = Box

-- The game's red button, `b.Mark(true)` = the chosen one: lit, white text. As wide as its text.
function list.Button(parent, text, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetHeight(22)
    b.label = b:GetFontString()
    function b.Mark(on)
        b.on = on and true or false
        b:SetNormalFontObject(on and "GameFontHighlight" or "GameFontNormal")
        if on then b:LockHighlight() else b:UnlockHighlight() end
    end
    function b.Write(what)
        b:SetText(what)
        b.wide = math.ceil(b.label:GetStringWidth() or 60) + 24
        b:SetWidth(b.wide)
    end
    b:SetScript("OnClick", function(self) if self.click then self.click(self) end end)
    b.click = click
    b.Write(text or "")
    return b
end

-- The game's own dropdown. Write(text, menu) sets what it shows; menu(): items = { { key, name, icon, note = grey text behind the
-- name }, ... }, the chosen key, pick(item). A long list stands in columns, all of it in sight.
local IN_COLUMN = 16
function list.Dropdown(parent)
    local b = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    b.resizeToText, b.resizeToTextPadding = true, 44
    b:SetupMenu(function(_, root)
        if not b.menuItems then return end
        local items, chosen, pick = b.menuItems()
        local function On(item) return item.key == chosen end
        for _, item in ipairs(items) do
            root:CreateRadio((item.icon and ("|T%s:16:16|t "):format(item.icon) or "") .. item.name .. (item.note and "  |cff999999" .. item.note .. "|r" or ""), On, pick, item)
        end
        if #items > IN_COLUMN then root:SetGridMode(MenuConstants.VerticalGridDirection, math.ceil(#items / IN_COLUMN)) end
    end)
    function b.Write(text, menu)
        b.menuItems = menu
        b:OverrideText(text)
    end
    return b
end

--------------------------------------------------------------------
-- Rows and heads
--------------------------------------------------------------------

local function CutTexts(row)
    local out = {}
    local function Check(fs)
        if fs and fs:IsShown() and fs.IsTruncated and fs:IsTruncated() then out[#out + 1] = fs:GetText() end
    end
    Check(row.name)
    for _, cell in ipairs(row.cells or {}) do Check(cell.text) end
    return out
end

-- the tooltip of a row: the game's own of an item (tip.item), a water (row.water), a title with lines, or the texts that
-- are cut off
local function RowTip(row)
    local line = row.line
    if not line then return end
    if line.water then return fm.water.Tip(row, "ANCHOR_LEFT", unpack(line.water)) end
    local tip, cut = line.tip, CutTexts(row)
    if not tip and #cut == 0 then return end
    local GameTooltip = fm.Tooltip()
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    if tip and tip.item then
        GameTooltip:SetHyperlink("item:" .. tip.item)
        GameTooltip:Show()
        return
    end
    if tip then GameTooltip:SetText(tip.title, 1, 1, 1) end
    for _, text in ipairs(cut) do
        if not tip or text ~= tip.title then GameTooltip:AddLine(text, 1, 1, 1, true) end
    end
    for _, text in ipairs(tip or {}) do GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end

local function MakeCell(row, i)
    local cell = CreateFrame("Button", nil, row)
    cell:SetHeight(HEAD)
    cell.text = Text(cell, "GameFontHighlight", "RIGHT")
    cell.back = Solid(cell, "BACKGROUND", 0, 0, 0, 0, 0.5)
    cell.back:SetPoint("LEFT")
    cell.back:SetPoint("RIGHT")
    cell.back:SetHeight(9)
    cell.fill = Solid(cell, "ARTWORK", 0, 0.16, 0.47, 0.86)
    cell.fill:SetPoint("LEFT", 1, 0)
    cell.fill:SetHeight(7)
    cell.arrow = cell:CreateTexture(nil, "OVERLAY")
    cell.arrow:SetSize(9, 9)
    cell:SetScript("OnClick", function(self) if self.click then self.click() end end)
    cell:SetScript("OnEnter", function() RowTip(row) end)
    cell:SetScript("OnLeave", function() fm.HideTooltip() end)
    row.cells[i] = cell
    return cell
end

local function MakeRow(pane)
    local row = CreateFrame("Button", nil, pane.canvas)
    row.back = Solid(row, "BACKGROUND", 0, 0.40, 0.29, 0.08, 0.75) -- the chosen one
    row.back:SetAllPoints()
    row.under = Solid(row, "BACKGROUND", 1, 1, 1, 1, 0.06)
    row.under:SetPoint("BOTTOMLEFT")
    row.under:SetPoint("BOTTOMRIGHT")
    row.under:SetHeight(1)
    row:SetHighlightTexture("Interface/Buttons/WHITE8x8", "ADD")
    row.light = row:GetHighlightTexture()
    row.strength = 0.07 -- of the light, set with SetAlpha: that replaces the alpha of a vertex color
    row.sign = row:CreateTexture(nil, "ARTWORK")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    row.name = Text(row)
    row.cells = {}
    row:SetScript("OnClick", function(self)
        local line = self.line
        if not (line and line.click) then return end
        pane.smooth = line.arrow ~= nil and not line.fold -- what a fold changes glides: the pane is drawn again by the click
        line.click(self)
        pane.smooth = nil
    end)
    function row.Fold()
        pane.smooth = true
        row.line.fold()
        pane.smooth = nil
    end
    row:SetScript("OnEnter", RowTip)
    row:SetScript("OnLeave", function() fm.HideTooltip() end)
    return row
end

-- the bar of the game's lists (SkillsHeaderTemplate), as in the fish window; the art keeps its edges at any width
local function MakeHead(pane)
    local row = MakeRow(pane)
    row.back:SetAtlas("common-button-list-collapseExpand")
    row:SetHighlightAtlas("common-button-list-collapseExpand", "ADD")
    row.light, row.strength = row:GetHighlightTexture(), 0.3
    row.sort = row:CreateTexture(nil, "OVERLAY")
    row.sort:SetSize(9, 9)
    row.under:Hide()
    return row
end

-- the arrow of a head the table is sorted by
local function Sorted(tex, way)
    tex:SetAtlas("auctionhouse-ui-sortarrow")
    tex:SetTexCoord(0, 1, way == "up" and 1 or 0, way == "up" and 0 or 1)
end

-- `squeeze`: the row is this much narrower than its table (Book.lua slides a page over it). The cells stay where they were,
-- past its end; `push`: the first one is taken along.
local function DrawRow(row, line, w, squeeze, push)
    row.line = line
    row.back:SetShown((line.head or line.on) and true or false)
    if row.light then row.light:SetAlpha(line.click and row.strength or 0) end
    local x = PAD + (line.indent or 0)
    row.sign:SetShown(line.arrow ~= nil)
    if line.arrow then
        row.sign:SetAtlas(line.arrow == "open" and "common-button-list-minus" or "common-button-list-plus")
        row.sign:SetSize(9, line.arrow == "open" and 3 or 9)
        row.sign:SetPoint("CENTER", row, "LEFT", x + FOLD / 2, 0)
        x = x + FOLD + 4
    end
    if line.fold and not row.folder then
        row.folder = CreateFrame("Button", nil, row)
        row.folder:SetPoint("LEFT")
        row.folder:SetSize(PAD + FOLD + 4, HEAD)
        row.folder:SetScript("OnClick", row.Fold)
    end
    if row.folder then row.folder:SetShown(line.fold ~= nil) end
    local cells = line.cells or {}
    if type(cells) == "function" then cells = cells(line) end
    local color = line.head and GOLD or line.dim and GREY or line.color or WHITE
    local right, taken, before, first = PAD, PAD, {}, 1
    while cells[first] and cells[first].left do first = first + 1 end
    for i = #cells, 1, -1 do
        local c, cell = cells[i], row.cells[i] or MakeCell(row, i)
        cell:ClearAllPoints()
        cell:SetWidth(math.max(1, c.width))
        if c.left then
            before[#before + 1] = i
        else
            local at = right - squeeze
            if i == first then
                if push then at = math.max(at, PAD) end
                taken = math.max(PAD, at + c.width + GAP)
            end
            cell:SetPoint("RIGHT", -at, 0)
            right = right + c.width + GAP
        end
        cell.click = c.click
        cell:EnableMouse(c.click ~= nil)
        cell.back:SetShown(c.bar ~= nil)
        cell.fill:SetShown((c.bar or 0) > 0)
        if (c.bar or 0) > 0 then cell.fill:SetWidth(math.max(1, math.min(1, c.bar) * (c.width - 2))) end
        cell.text:SetShown(c.bar == nil)
        cell.text:ClearAllPoints()
        cell.text:SetPoint("LEFT")
        cell.text:SetPoint("RIGHT", c.arrow and -11 or 0, 0)
        cell.text:SetJustifyH(c.left and "LEFT" or "RIGHT")
        cell.text:SetText(c.text or "")
        Tint(cell.text, line.dim and GREY or c.color or color)
        cell.arrow:SetShown((c.arrow or c.sorted) and true or false)
        if c.arrow or c.sorted then
            if c.arrow then
                cell.arrow:SetAtlas("common-icon-forwardarrow")
                cell.arrow:SetTexCoord(0, 1, 0, 1)
            else
                Sorted(cell.arrow, c.sorted)
            end
            cell.arrow:ClearAllPoints()
            local wide = math.min(c.width, cell.text:GetUnboundedStringWidth() or 0) + 3
            if c.arrow then cell.arrow:SetPoint("RIGHT")
            elseif c.left then cell.arrow:SetPoint("LEFT", wide, 0)
            else cell.arrow:SetPoint("RIGHT", -wide, 0) end -- before the head, which stays over its numbers
        end
        cell:Show()
    end
    for i = #cells + 1, #row.cells do row.cells[i]:Hide() end
    for k = #before, 1, -1 do -- from the left, in their order
        local i = before[k]
        row.cells[i]:SetPoint("LEFT", x, 0)
        x = x + cells[i].width + GAP
    end
    row.icon:SetShown(line.icon ~= nil)
    if line.icon then
        row.icon:SetTexture(line.icon)
        row.icon:SetDesaturated(line.dim and true or false)
        row.icon:SetPoint("LEFT", x, 0)
        x = x + ICON + 6
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", x, 0)
    local room = math.max(10, w - x - taken)
    row.name:SetWidth(room)
    row.name:SetText((line.head or line.name or "") .. (line.count and " |cff999999(" .. line.count .. ")|r" or ""))
    local after = x + math.min(room, row.name:GetUnboundedStringWidth() or room)
    if row.sort then
        row.sort:SetShown(line.sorted ~= nil)
        row.sort:SetPoint("LEFT", after + 3, 0)
        if line.sorted then Sorted(row.sort, line.sorted) end
    end
    Tint(row.name, color)
end

--------------------------------------------------------------------
-- The other lines
--------------------------------------------------------------------

local MAKE, DRAW = { row = MakeRow, head = MakeHead }, { row = DrawRow, head = DrawRow }

function MAKE.tiles(pane)
    local f = CreateFrame("Frame", nil, pane.canvas)
    f.tiles = {}
    return f
end

function DRAW.tiles(f, line, w)
    local n = #line.tiles
    w = w - (line.short or 0)
    local each = (w - (n - 1) * TILE_GAP) / n
    for i = 1, math.max(n, #f.tiles) do
        local t, tile = f.tiles[i], line.tiles[i]
        if tile and not t then
            t = CreateFrame("Button", nil, f)
            t.edge, t.fill = Box(t)
            Solid(t, "HIGHLIGHT", 0, 1, 1, 1, 0.08):SetAllPoints()
            t:SetScript("OnClick", function(self) if self.click then self.click() end end)
            t:SetScript("OnEnter", RowTip)
            t:SetScript("OnLeave", function() fm.HideTooltip() end)
            t.value = Text(t, "GameFontNormalLarge", "CENTER")
            t.label = Text(t, "GameFontHighlightSmall", "CENTER")
            t.value:SetPoint("TOPLEFT", 3, -7); t.value:SetPoint("TOPRIGHT", -3, -7)
            t.label:SetPoint("BOTTOMLEFT", 3, 6); t.label:SetPoint("BOTTOMRIGHT", -3, 6)
            Tint(t.label, GREY)
            f.tiles[i] = t
        end
        if t then t:SetShown(tile ~= nil) end
        if tile then
            t:SetSize(each, TILE)
            t:SetPoint("TOPLEFT", (i - 1) * (each + TILE_GAP), 0)
            t.value:SetText(tile[1])
            Tint(t.value, tile[3] or GOLD)
            t.label:SetText(L(tile[2]))
            t.click, t.line = tile.click, tile
            t:EnableMouse(tile.click ~= nil or tile.tip ~= nil)
            local color = tile.on and (tile[3] or GOLD) or { 0.33, 0.31, 0.28 }
            t.edge:SetColorTexture(color[1], color[2], color[3], 1)
            t.fill:SetColorTexture(color[1] * 0.22, color[2] * 0.22, color[3] * 0.25, 1)
        end
    end
end

function MAKE.title(pane)
    local f = CreateFrame("Frame", nil, pane.canvas)
    f.edge = Solid(f, "BACKGROUND", 0, 0.54, 0.45, 0.25)
    f.edge:SetSize(42, 42)
    f.edge:SetPoint("TOPLEFT", 0, -3)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(40, 40)
    f.icon:SetPoint("CENTER", f.edge)
    f.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    f.title, f.sub = Text(f, "GameFontNormalLarge"), Text(f)
    return f
end

function DRAW.title(f, line, w)
    local x = line.icon and 52 or 0
    f.edge:SetShown(line.icon ~= nil)
    f.icon:SetShown(line.icon ~= nil)
    if line.icon then f.icon:SetTexture(line.icon) end
    f.title:SetPoint("TOPLEFT", x, line.sub and -6 or -16)
    f.title:SetWidth(w - x)
    f.title:SetText(line.title)
    f.sub:SetPoint("TOPLEFT", x, -28)
    f.sub:SetWidth(w - x)
    f.sub:SetText(line.sub or "")
    Tint(f.sub, GREY)
end

local function MakeText(pane)
    local f = CreateFrame("Frame", nil, pane.canvas)
    f.text = Text(f, "GameFontHighlight")
    f.text:SetWordWrap(true)
    f.text:SetSpacing(3)
    f.back = Solid(f, "BACKGROUND", 0, 1, 0.82, 0, 0.10)
    f.back:SetPoint("TOPLEFT")
    f.back:SetPoint("BOTTOMRIGHT", 0, 8)
    f.side = Solid(f, "ARTWORK", 0, 1, 0.82, 0, 1)
    f.side:SetPoint("TOPLEFT")
    f.side:SetPoint("BOTTOMLEFT", 0, 8)
    f.side:SetWidth(3)
    return f
end

local function DrawTextLine(f, line, w)
    f.back:SetShown(line.advice ~= nil)
    f.side:SetShown(line.advice ~= nil)
    local x = line.advice and 13 or 2
    f.text:SetPoint("TOPLEFT", x, line.advice and -7 or line.cap and -3 or -4)
    f.text:SetWidth(w - x - 6)
    f.text:SetText(line.advice or line.note or line.cap)
    Tint(f.text, line.advice and GOLD or GREY)
end
MAKE.text, DRAW.text, MAKE.cap, DRAW.cap = MakeText, DrawTextLine, MakeText, DrawTextLine

function MAKE.switch(pane)
    local f = CreateFrame("Frame", nil, pane.canvas)
    f.buttons = {}
    return f
end

-- buttons beside each other, the first `count` used; returns them (the tool row of the journal uses it too)
function list.Buttons(parent, pool, specs)
    for i = 1, math.max(#pool, #specs) do
        local spec = specs[i]
        if spec and not pool[i] then pool[i] = list.Button(parent) end
        pool[i]:SetShown(spec ~= nil)
        if spec then
            pool[i].click = spec.click
            pool[i].key = spec.key
            pool[i].Write(spec.name)
            pool[i].Mark(spec.on)
        end
    end
    return pool
end

function DRAW.switch(f, line)
    local x = 0
    for i, b in ipairs(list.Buttons(f, f.buttons, line.switch)) do
        if line.switch[i] then
            b:SetPoint("TOPLEFT", x, 0)
            x = x + b.wide + 4
        end
    end
end

-- icons, grey until the item is had (the rare fish of the extravaganza), an equal part of the width each
function MAKE.prizes(pane)
    local f = CreateFrame("Frame", nil, pane.canvas)
    f.prizes = {}
    return f
end

local function MakePrize(f)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(44, 44)
    b.border = Solid(b, "BACKGROUND", 0, 0.95, 0.72, 0.12)
    b.border:SetPoint("TOPLEFT", -2, 2); b.border:SetPoint("BOTTOMRIGHT", 2, -2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    b.name = Text(b, "GameFontHighlight", "CENTER")
    b.name:SetPoint("TOP", b, "BOTTOM", 0, -6)
    b:SetScript("OnEnter", function(self) fm.extra.ShowRareTip(self, self.id, self.reward) end)
    b:SetScript("OnLeave", function() fm.extra.HideRareTip() end)
    return b
end

function DRAW.prizes(f, line, w)
    local each = w / #line.prizes
    for i = 1, math.max(#line.prizes, #f.prizes) do
        local b, p = f.prizes[i], line.prizes[i]
        if p and not b then b = MakePrize(f); f.prizes[i] = b end
        b:SetShown(p ~= nil)
        if p then
            b.id, b.reward = p.id, p.reward
            b:SetPoint("TOP", f, "TOPLEFT", (i - 0.5) * each, -6)
            b.icon:SetTexture(p.icon)
            b.icon:SetDesaturated(not p.got)
            b.icon:SetAlpha(p.got and 1 or 0.5)
            b.border:SetShown(p.got and true or false)
            b.name:SetWidth(each - 8)
            b.name:SetText(p.name)
            Tint(b.name, p.got and WHITE or GREY)
        end
    end
end

--------------------------------------------------------------------
-- The pane
--------------------------------------------------------------------

local function Class(line)
    if line.head then return "head" end
    if line.host then return "host" end
    for _, key in ipairs({ "tiles", "title", "cap", "switch", "prizes", "cards", "check", "panel" }) do
        if line[key] then return key end
    end
    if line.note or line.advice then return "text" end
    return line.gap and "gap" or "row"
end

-- how high a text line is, measured with a text of its own that is never seen
local function TextHeight(pane, line, w)
    local x = line.advice and 13 or 2
    pane.ruler:SetWidth(w - x - 6)
    pane.ruler:SetText(line.advice or line.note)
    return math.ceil(pane.ruler:GetStringHeight() or 14) + (line.advice and 22 or 8)
end

function MAKE.panel(pane)
    local f = CreateFrame("Frame", nil, pane.canvas)
    f.outer, f.edge, f.sides = pane, Box(f), { list.New(f), list.New(f), list.New(f) } -- left, right, what stays over the left
    f.sides[2].bar:SetPoint("TOPRIGHT", -1, -20) -- under the cross
    f.cross = fm.CloseButton(f, function() f.line.close() end)
    return f
end

function DRAW.panel(f, line, w)
    local left, right, top = f.sides[1], f.sides[2], f.sides[3]
    if not f.line or f.line.of ~= line.of then left.offset, right.offset = 0, 0 end
    f.line, f.outer.inner = line, f.sides
    f.edge:SetColorTexture(line.color[1], line.color[2], line.color[3], 1)
    local x, high = 2 * PANEL + line.left, line.high - 2 * PANEL
    local over = line.top and HEAD or 0
    left:Place(PANEL, PANEL + over, line.left, high - over)
    left:Draw(line.panel[1])
    right:Place(x, PANEL, w - x - 2, high) -- its first line leaves the cross room
    right:Draw(line.panel[2])
    top:SetShown(line.top ~= nil)
    top:Place(PANEL, PANEL, line.left, HEAD)
    top:Draw({ line.top })
end

-- the place of every line: { line, class, x, y, w, h }; returns the height of all
local function Layout(pane, lines, x, w, y, out)
    for _, line in ipairs(lines) do
        if line.pair then
            local half = math.floor((w - PAIR_GAP) / 2)
            y = math.max(Layout(pane, line.pair[1], x, half, y, out), Layout(pane, line.pair[2], x + half + PAIR_GAP, half, y, out))
        elseif line.panel then
            local before = out[#out - 1]
            pane.locked = before and before.class == "cards" and out[#out].y or 0
            line.high = pane.high - (y - pane.locked)
            out[#out + 1] = { line = line, class = "panel", x = x, y = y, w = w, h = line.high }
            y = y + line.high
        else
            local class = Class(line)
            local h = line.gap or class == "text" and TextHeight(pane, line, w) or line.height or HEIGHTS[class]
            if class ~= "gap" then out[#out + 1] = { line = line, class = class, x = x, y = y, w = w, h = h } end
            y = y + h
        end
    end
    return y
end

-- What a line is known by in two drawings of a pane, or in a table and the list beside its page: its id or text and the
-- line with an arrow it stands under.
local function Keys(places)
    local keys, seen, above = {}, {}, ""
    for i, at in ipairs(places) do
        local line = at.line
        local key = tostring(line.id or line.head or line.name or line.note or at.class)
        if line.arrow then above = key else key = above .. "\n" .. key end
        seen[key] = (seen[key] or 0) + 1
        keys[i] = seen[key] > 1 and key .. "\n" .. seen[key] or key
    end
    return keys
end

-- The places between two layouts, t = 0: `a`, 1: `b`. A line of both goes from one place to the other, as `b` has it. Lines
-- of only one come out from under the line above them, or go back there: they stand in a slot { y, h } that cuts them.
local function Blend(a, b, t)
    local out, was, stays, gone, keysA, keysB = {}, {}, {}, {}, Keys(a), Keys(b)
    local function Slot(run, above, open)
        if not run then return end
        local first, last = run[1], run[#run]
        local high = last.y + last.h - first.y
        above = above and above.x == first.x and above or nil
        local top = above and above.y + above.h or first.y
        local slot = { y = top, h = high * open }
        for _, at in ipairs(run) do
            out[#out + 1] = { line = at.line, class = at.class, x = at.x, y = top + at.y - first.y - high * (1 - open), w = above and above.w or at.w, h = at.h, slot = slot }
        end
    end
    for _, key in ipairs(keysB) do stays[key] = true end
    local behind = ""
    for i, at in ipairs(a) do
        local key = keysA[i]
        was[key] = at
        if stays[key] then behind = key
        else
            gone[behind] = gone[behind] or {}
            table.insert(gone[behind], at)
        end
    end
    Slot(gone[""], nil, 1 - t)
    local above, run
    for i, at in ipairs(b) do
        local old = was[keysB[i]]
        if old then
            Slot(run, above, t)
            run, above = nil, { line = at.line, class = at.class, x = at.x, y = old.y + (at.y - old.y) * t, w = at.w, h = at.h }
            out[#out + 1] = above
            Slot(gone[keysB[i]], above, 1 - t)
        else
            run = run or {}
            run[#run + 1] = at
        end
    end
    Slot(run, above, t)
    return out
end

local Pane = {}

function Pane:Paint()
    local height, blend = self.high, self.blend
    local total = blend and blend.total or self.total
    self.max = math.max(0, total - height)
    if not blend then self.offset = self.locked or math.max(0, math.min(self.offset, self.max)) end
    self.painted, self.inner = self.offset, nil -- inner: the panes in the panel, when one is drawn
    local taken, hosts, slots, cuts = {}, {}, {}, 0
    -- the frame a line stands in: the canvas, or the slot that cuts it
    local function Holder(slot)
        if not slot then return self.canvas end
        if not slots[slot] then
            cuts = cuts + 1
            local f = self.cuts[cuts]
            if not f then
                f = CreateFrame("Frame", nil, self.canvas)
                f:SetClipsChildren(true)
                self.cuts[cuts] = f
            end
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", 0, -(slot.y - self.offset - self.shift))
            f:SetSize(self.wide, slot.h)
            f:Show()
            slots[slot] = f
        end
        return slots[slot]
    end
    self.shownLines = {}
    for _, at in ipairs(blend or self.places) do
        local y, slot = at.y - self.offset - self.shift, at.slot
        local seen = y < height and y + at.h > 0 and (not slot or slot.h >= 1 and at.y < slot.y + slot.h and at.y + at.h > slot.y)
        if seen and at.class == "host" then
            local f, indent, holder = at.line.host, at.line.indent or 0, Holder(slot)
            if f:GetParent() ~= holder then f:SetParent(holder) end
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", at.x + indent, -y)
            f:SetSize(at.w - indent, at.h)
            f:Show()
            hosts[f] = true
            self.shownLines[#self.shownLines + 1] = f
        elseif seen then
            local pool = self.pool[at.class]
            if not pool then pool = {}; self.pool[at.class] = pool end
            local n = (taken[at.class] or 0) + 1
            taken[at.class] = n
            local f = pool[n]
            if not f then f = MAKE[at.class](self); f.holder = self.canvas; pool[n] = f end
            local holder = Holder(slot)
            if f.holder ~= holder then f:SetParent(holder); f.holder = holder end
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", at.x, -y)
            local w = at.w + ((at.class == "row" or at.class == "head") and 0 or self.squeeze) -- the others do not shrink
            f:SetSize(w, at.h)
            DRAW[at.class](f, at.line, w, self.squeeze, self.push)
            f:Show()
            self.shownLines[#self.shownLines + 1] = f
        end
    end
    -- only the ones not used now are hidden: hiding the one under the mouse would blink its tooltip every second
    for class, pool in pairs(self.pool) do
        for i = (taken[class] or 0) + 1, #pool do pool[i]:Hide() end
    end
    for f in pairs(self.hosts or {}) do if not hosts[f] then f:Hide() end end
    self.hosts = hosts
    for i = cuts + 1, #self.cuts do self.cuts[i]:Hide() end
    local bar = self.bar
    bar:SetShown(self.max > 0 and not self.locked)
    if self.max > 0 and bar.SetVisibleExtentPercentage then
        self.syncing = true -- setting the bar reports a scroll of its own
        bar:SetVisibleExtentPercentage(height / total)
        bar:SetPanExtentPercentage(math.min(1, WHEEL / self.max))
        bar:SetScrollPercentage(math.max(0, math.min(1, self.offset / self.max)))
        self.syncing = false
    end
end

-- Finds the places of these lines, without showing them.
function Pane:Lay(lines)
    self.lines, self.places, self.blend, self.glide, self.locked = lines, {}, nil, nil, nil
    self:SetScript("OnUpdate", nil)
    self.total = Layout(self, lines, 0, self.wide - BAR_ROOM, 0, self.places)
end

-- Shows the lines on their way from another layout, t = 0: still there, 1: in their places.
function Pane:Between(places, total, t)
    self.blend = Blend(places, self.places, t)
    self.blend.total = total + (self.total - total) * t
    self:Paint()
end

local function Glide(self, elapsed)
    local g = self.glide
    g.time = g.time + math.min(elapsed, 0.05)
    local left = 1 - g.time / GLIDE
    if g.to then self.offset = left > 0 and g.to + (g.from - g.to) * left ^ 3 or g.to end
    if left > 0 then return self:Between(g.places, g.total, 1 - left ^ 3) end
    self.blend, self.glide = nil, nil
    self:SetScript("OnUpdate", nil)
    self:Paint()
end

-- Shows these lines. `reveal`: scroll so far that the chosen one (line.on) can be seen. With pane.smooth set by the caller
-- lines that are new or gone since the last drawing glide in and out.
function Pane:Draw(lines, reveal)
    local g = self.smooth and #self.places > 0 and { time = 0, places = self.places, total = self.total, from = self.painted or self.offset } or nil
    self:Lay(lines)
    if reveal then
        for _, at in ipairs(self.places) do
            if at.line.on then
                if at.y < self.offset then self.offset = at.y
                elseif at.y + at.h > self.offset + self.high then self.offset = at.y + at.h - self.high end
                break
            end
        end
    end
    if g and table.concat(Keys(g.places), "\r") ~= table.concat(Keys(self.places), "\r") then
        g.to = self.locked or math.max(0, math.min(self.offset, self.total - self.high))
        self.glide = g
        self:SetScript("OnUpdate", Glide)
        return Glide(self, 0)
    end
    self:Paint()
end

function Pane:Place(x, y, w, h)
    self.wide, self.high = w, h
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", x, -y)
    self:SetSize(w, h)
end

function Pane:ScrollBy(delta)
    if self.locked then return end
    self.offset = math.max(0, math.min(self.offset + delta, self.max or 0))
    if self.glide then self.glide.to = nil end -- the hand goes first
    self:Paint()
end

function list.New(parent)
    local pane = CreateFrame("Frame", nil, parent)
    for name, fn in pairs(Pane) do pane[name] = fn end
    pane.pool, pane.places, pane.shownLines, pane.offset, pane.total, pane.wide, pane.high = {}, {}, {}, 0, 0, 100, 100
    pane.cuts = {}
    pane.squeeze, pane.shift = 0, 0 -- while a page slides over it (Book.lua)
    pane.canvas = CreateFrame("Frame", nil, pane) -- cuts the lines; the bar stands beside it
    pane.canvas:SetPoint("TOPLEFT")
    pane.canvas:SetPoint("BOTTOMRIGHT", -BAR_ROOM, 0)
    pane.canvas:SetClipsChildren(true)
    pane.ruler = Text(pane, "GameFontHighlight")
    pane.ruler:SetWordWrap(true)
    pane.ruler:SetSpacing(3)
    pane.ruler:Hide()
    pane.bar = CreateFrame("EventFrame", nil, pane, "MinimalScrollBar")
    pane.bar:SetPoint("TOPRIGHT", -1, -2)
    pane.bar:SetPoint("BOTTOMRIGHT", -1, 2)
    if ScrollBarMixin then
        pane.bar:RegisterCallback(ScrollBarMixin.Event.OnScroll, function(_, percent)
            if pane.syncing then return end
            pane.offset = math.floor(percent * (pane.max or 0) + 0.5)
            if pane.glide then pane.glide.to = nil end
            pane:Paint()
        end, pane)
    end
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(self, delta) self:ScrollBy(-delta * WHEEL) end)
    return pane
end

list.MAKE, list.DRAW, list.HEIGHTS, list.Text = MAKE, DRAW, HEIGHTS, Text -- further kinds of lines: BookParts.lua

--------------------------------------------------------------------
-- Searching
--------------------------------------------------------------------

-- upper case to lower case, the umlauts and accents of UTF-8 too (string.lower leaves them)
function fm.Fold(text)
    return (text:lower():gsub("\195([\128-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end))
end

-- The items whose name(item) holds the text.
function fm.Found(items, query, name)
    query = fm.Fold(query:match("^%s*(.-)%s*$"))
    if query == "" then return items end
    local out = {}
    for _, item in ipairs(items) do if fm.Fold(name(item)):find(query, 1, true) then out[#out + 1] = item end end
    return out
end

--------------------------------------------------------------------
-- Tables
--------------------------------------------------------------------

local function InOrder(items, columns, state)
    local by, order = columns[state.by] or columns[1], {}
    for i, item in ipairs(items) do order[i] = { item = item, n = i, value = by.get(item) } end
    table.sort(order, function(a, b)
        if a.value ~= b.value then
            if a.value == nil or b.value == nil then return b.value == nil end
            if state.up then return a.value < b.value end
            return a.value > b.value
        end
        return a.n < b.n
    end)
    for i, at in ipairs(order) do order[i] = at.item end
    return order
end

-- A table that can be sorted by its heads. columns: { { name, width (nil: the one that takes the room left, the name of
-- the row), left, get = function(item) -> number or text to sort by (nil: always last), text = function(item) -> text,
-- color }, ... }; state = { by = number of the column, up }, kept by the caller; row(item) -> the line without its cells;
-- beside = true: the same table as the narrow list beside a page
-- (Book.lua): of the columns at the right only the one with `beside = true` is left. again(): draws the page. Returns the lines: the head and one per item. `items` is not changed.
function list.Table(spec)
    local columns, state = spec.columns, spec.state
    local function Shown(column) return column.width and (not spec.beside or column.left or column.beside) end
    local head = { head = "", cells = {} }
    for i, column in ipairs(columns) do
        local function Sort()
            if state.by == i then state.up = not state.up
            else state.by, state.up = i, type(spec.items[1] and column.get(spec.items[1])) == "string" end
            spec.again()
        end
        local sorted = state.by == i and (state.up and "up" or "down") or nil
        if Shown(column) then
            head.cells[#head.cells + 1] = { text = L(column.name), width = column.width, left = column.left, click = Sort, sorted = sorted }
        elseif not column.width then
            head.head, head.click, head.sorted = L(column.name), Sort, sorted
        end
    end
    local lines = { head }
    for _, item in ipairs(InOrder(spec.items, columns, state)) do
        local line = spec.row(item)
        line.cells = function()
            local cells = {}
            for _, column in ipairs(columns) do
                if Shown(column) then
                    local text, color = column.text(item)
                    cells[#cells + 1] = { text = text or "-", width = column.width, left = column.left, color = color or column.color }
                end
            end
            return cells
        end
        lines[#lines + 1] = line
    end
    return lines
end
