-- Notice.lua: the small windows that come by themselves while you fish: an icon, a title, a line of text, an X, and what
-- the module puts under it. Two places: hanging at the fish window (fm.Hang: the camping window of Camping.lua, the event of
-- ExtraWindow.lua), or at the top of the screen (the pool question of Pools.lua, the news of News.lua).
local _, fm = ...
local WIDTH, PAD, ICON, GAP = 300, 12, 34, 6
fm.NOTICE_W, fm.NOTICE_PAD, fm.NOTICE_GAP = WIDTH, PAD, GAP

-- Gives a frame these parts; f.Write(title, text) fills them and returns how high they are. Without an icon the texts
-- begin at the left edge.
function fm.DressNotice(f, icon, close)
    f:SetWidth(WIDTH)
    local x = icon and PAD + ICON + 10 or PAD
    if icon then
        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetSize(ICON, ICON)
        f.icon:SetPoint("TOPLEFT", PAD, -PAD)
        f.icon:SetTexture(icon)
        f.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    end
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", x, -PAD)
    f.title:SetWidth(WIDTH - x - PAD - 18) -- the X
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
    f.text:SetWidth(WIDTH - x - PAD)
    for _, fs in ipairs({ f.title, f.text }) do fs:SetJustifyH("LEFT"); fs:SetWordWrap(true) end
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetSize(20, 20)
    f.close:SetPoint("TOPRIGHT", -4, -4)
    f.close:SetScript("OnClick", close)
    function f.Write(title, text)
        f.title:SetText(title)
        f.text:SetText(text or "")
        local high = (f.title:GetStringHeight() or 14) + (text and 4 + (f.text:GetStringHeight() or 14) or 0)
        return PAD + math.max(icon and ICON or 0, high)
    end
end

--------------------------------------------------------------------
-- What hangs at the fish window: under it, over it when the screen has no room there. The frames are children of the fish
-- window, so they come, go, fade and scale with it. A frame with a look and a slide of its own (Camping.lua) has:
-- full = its height when it is open, Placed(below) = called when it was placed, tab = its button at the fish window.
--------------------------------------------------------------------

local hung = {} -- { frame, order, secure = holds protected buttons: not moved in a fight }, the nearest one first
local below = true

function fm.Hang(frame, order, secure)
    if not frame.Placed then
        fm.ApplyWindowStyle(frame, 0)
        frame:SetWidth(WIDTH)
        frame:EnableMouse(true)
    end
    hung[#hung + 1] = { frame = frame, order = order, secure = secure }
    table.sort(hung, function(a, b) return a.order < b.order end)
end

function fm.PlaceHung()
    local panel, locked = fm.PanelFrame and fm.PanelFrame(), InCombatLockdown()
    if not panel then return end
    if not locked then
        local need, room = 0, panel:GetBottom()
        for _, h in ipairs(hung) do if h.frame:IsShown() then need = need + (h.frame.full or h.frame:GetHeight()) + GAP end end
        below = not room or room >= need
    end
    local at = panel
    for _, h in ipairs(hung) do
        if h.frame:IsShown() then
            if not (locked and h.secure) then
                h.frame:ClearAllPoints()
                h.frame:SetPoint(below and "TOPLEFT" or "BOTTOMLEFT", at, below and "BOTTOMLEFT" or "TOPLEFT", 0, below and -GAP or GAP)
                if h.frame.Placed then h.frame.Placed(below) end
            end
            at = h.frame
        end
    end
end

function fm.OverHung() -- the mouse is on one of them (Zen.lua)
    for _, h in ipairs(hung) do 
        local tab = h.frame.tab
        if h.frame:IsVisible() and h.frame:IsMouseOver() or tab and tab:IsVisible() and tab:IsMouseOver() then return true end
    end
    return false
end
