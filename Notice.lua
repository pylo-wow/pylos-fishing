-- The small windows that come by themselves: hanging at the fish window (fm.Hang), or at the top of the screen.
local _, fm = ...
local WIDTH, PAD, ICON, GAP = 300, 12, 34, 12
fm.NOTICE_W, fm.NOTICE_PAD, fm.NOTICE_GAP = WIDTH, PAD, GAP

-- Gives a frame icon, title, text and X; f.Write(title, text) fills them and returns their height.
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
    f.close = fm.CloseButton(f, close)
    function f.Write(title, text)
        f.title:SetText(title)
        f.text:SetText(text or "")
        local high = (f.title:GetStringHeight() or 14) + (text and 4 + (f.text:GetStringHeight() or 14) or 0)
        return PAD + math.max(icon and ICON or 0, high)
    end
end

---------------- what hangs at the fish window
-- Under it, or over it when the screen has no room. A frame with a slide of its own (Camping.lua) has: full = its height when
-- open, Placed(below) = called when placed, tab = its button at the fish window.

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

function fm.OverHung()
    for _, h in ipairs(hung) do 
        local tab = h.frame.tab
        if h.frame:IsVisible() and h.frame:IsMouseOver() or tab and tab:IsVisible() and tab:IsMouseOver() then return true end
    end
    return false
end
