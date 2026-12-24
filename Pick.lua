-- Pick.lua: the small window to choose one thing from a list, or to confirm one. It opens at the button that called it,
-- else above the middle of the screen, and closes with the choice, Escape or a click beside it. One at a time.
--   fm.Pick{ title, items = { { key, name, icon, note = grey text at the right, indent, tip (List.lua) }, ... }, chosen = key, pick = function(item), anchor }
--   fm.Ask{ title, text, yes = text of the button, run = function(), anchor }; input = a text to change in place of `text`: run(new text)
local _, fm = ...
local L = fm.L

local WIDTH, PAD, HEAD = 300, 12, 34
local MOST, SEARCH_FROM, SEARCH_H = 12, 12, 28
local GAP = 6
local win, spec

local function Close() if win then win:Hide() end end

local function Choose(item)
    local pick = spec.pick
    Close()
    pick(item)
end

local function Yes()
    local run, text = spec.run, spec.input and win.search:GetText()
    Close()
    run(text)
end

local function DrawList()
    local found, lines = fm.Found(spec.items, win.search:IsShown() and win.search:GetText() or "", function(item) return item.name end), {}
    for i, item in ipairs(found) do
        lines[i] = { name = item.name, icon = item.icon, indent = item.indent, on = item.key == spec.chosen, tip = item.tip, click = function() Choose(item) end,
            cells = item.note and { { text = item.note, width = 90, color = fm.list.GREY } } or nil }
    end
    win.found = found
    if #lines == 0 then lines[1] = { note = L("Nothing found.") } end
    win.list:Draw(lines, win.reveal)
    win.reveal = false
end

local function Build()
    win = fm.NewDialog("PylosFishingPick", fm.RANK_PICK)
    win:SetWidth(WIDTH)
    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.title:SetPoint("TOPLEFT", PAD, -12)
    win.title:SetPoint("TOPRIGHT", -PAD - 20, -12)
    win.title:SetJustifyH("LEFT")
    win.title:SetWordWrap(false)
    fm.CloseButton(win, Close)
    local search = CreateFrame("EditBox", nil, win, "InputBoxTemplate")
    search:SetSize(WIDTH - 2 * PAD - 8, 20)
    search:SetPoint("TOPLEFT", PAD + 6, -HEAD)
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)
    search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    search.hint:SetPoint("LEFT", 2, 0)
    search.hint:SetText(L("Search"))
    search:SetScript("OnTextChanged", function(self)
        self.hint:SetShown((self:GetText() or "") == "" and not (spec and spec.input))
        if not (spec and spec.items) then return end
        win.list.offset = 0
        DrawList()
    end)
    search:SetScript("OnEscapePressed", Close)
    search:SetScript("OnEnterPressed", function()
        if spec.input then Yes() elseif win.found[1] then Choose(win.found[1]) end -- the first hit
    end)
    win.search = search
    win.list = fm.list.New(win)
    win.text = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.text:SetPoint("TOPLEFT", PAD, -HEAD)
    win.text:SetWidth(WIDTH - 2 * PAD)
    win.text:SetJustifyH("LEFT")
    win.text:SetWordWrap(true)
    win.text:SetSpacing(3)
    win.yes = fm.list.Button(win, "", Yes)
    win.no = fm.list.Button(win, L("Cancel"), Close)
    win.no:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    win.yes:SetPoint("RIGHT", win.no, "LEFT", -GAP, 0)
    win:HookScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    win:HookScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN"); search:ClearFocus() end)
    win:SetScript("OnEvent", function(self) -- the button that opened it closes it with its own click
        if not self:IsMouseOver() and not (spec.anchor and spec.anchor:IsMouseOver()) then self:Hide() end
    end)
    win:SetScript("OnUpdate", function(self) if spec.anchor and not spec.anchor:IsVisible() then self:Hide() end end) -- its page was closed
    fm.FadeTogether(function() return win end)
end

local function Show(height)
    win:SetHeight(height)
    win:ClearAllPoints()
    local anchor = spec.anchor
    if anchor then
        local k = anchor:GetEffectiveScale() / fm.Root():GetEffectiveScale()
        win:SetScale(k)
        local under = (anchor:GetBottom() or 0) >= height + 2 * GAP
        win:SetPoint(under and "TOPLEFT" or "BOTTOMLEFT", anchor, under and "BOTTOMLEFT" or "TOPLEFT", 0, under and -GAP - 4 or GAP + 4)
    else
        win:SetScale(1)
        win:SetPoint("CENTER", fm.Root(), "CENTER", 0, 150)
    end
    win:Show()
end

-- a second click on the same button closes it
local function Again(new)
    if win and win:IsShown() and new.anchor and spec.anchor == new.anchor then Close() return true end
    if not win then Build() end
    spec = new
    win.title:SetText(new.title)
    local isList = new.items ~= nil
    win.list:SetShown(isList)
    win.text:SetShown(not isList)
    win.yes:SetShown(not isList)
    win.no:SetShown(not isList)
end

function fm.Pick(new)
    if Again(new) then return end
    local search = #new.items >= SEARCH_FROM
    win.search:SetShown(search)
    win.search:SetText("")
    win.search.hint:SetShown(true)
    local top = HEAD + (search and SEARCH_H or 0)
    local height = math.max(1, math.min(MOST, #new.items)) * fm.list.ROW
    win.list:Place(PAD, top, WIDTH - PAD - 4, height)
    win.list.offset, win.reveal = 0, true
    DrawList()
    Show(top + height + PAD)
    if search then win.search:SetFocus() end
end

function fm.Ask(new)
    if Again(new) then return end
    win.search:SetShown(new.input ~= nil)
    win.search:SetText(new.input or "")
    win.text:SetText(new.text or "")
    win.yes.Write(new.yes)
    Show(math.max(142, HEAD + math.ceil(win.text:GetStringHeight() or 40) + 26 + 3 * PAD))
    if new.input then
        win.search:SetFocus()
        win.search:HighlightText()
    end
end
