-- MapButton.lua: round button on the minimap edge (and an entry in the addon menu) that controls fishing mode.
local _, fm = ...
local L, LF = fm.L, fm.LF
local mapButton = {}
fm.mapButton = mapButton

local ICON = "Interface\\Icons\\Trade_Fishing"
local DEFAULT_ANGLE = 215
local button, dragging

local function tipLines()
    local mode = { L("Not fishing"), 0.7, 0.7, 0.7 }
    if fm.mode.on then mode = { L("Fishing keys are active"), 0.4, 1, 0.4 } end
    local lines = { "Pylos Fishing", mode }
    local s = fm.session
    if s and (s.catches or 0) > 0 then
        local value, perHour = fm.worth.PerHour()
        lines[#lines + 1] = LF("Session: %s", fm.Duration(fm.RealSeconds(s)))
        lines[#lines + 1] = LF("Catches: %s", s.catches)
        lines[#lines + 1] = LF("Value: %s", fm.Money(value))
        lines[#lines + 1] = LF("Per hour: %s", fm.Money(perHour))
    end
    lines[#lines + 1] = "Left: show or hide the window"
    lines[#lines + 1] = "Middle: start or stop fishing"
    lines[#lines + 1] = "Right: options"
    return lines
end

local function showTip(owner)
    fm.ShowTip(owner, "ANCHOR_LEFT", tipLines())
end

local function click(which)
    if which == "LeftButton" then
        fm.SwitchWindow()
    elseif which == "MiddleButton" then
        fm.mode.Toggle()
    elseif which == "RightButton" then
        fm.settings.Toggle()
    end
end

local function place()
    local angle = math.rad(fm.db.mapButtonAngle or DEFAULT_ANGLE)
    local edge = Minimap:GetWidth() / 2 + 5
    button:SetPoint("CENTER", Minimap, "CENTER", edge * math.cos(angle), edge * math.sin(angle))
end

local function follow()
    local scale = Minimap:GetEffectiveScale()
    local mouseX, mouseY = GetCursorPosition()
    local midX, midY = Minimap:GetCenter()
    local angle = math.atan2(mouseY - midY * scale, mouseX - midX * scale)
    fm.db.mapButtonAngle = math.deg(angle) % 360
    place()
end

local function create()
    button = CreateFrame("Button", "PylosFishingMapButton", Minimap)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 5) -- above the other things on the edge
    button:SetSize(32, 32)
    button:RegisterForDrag("LeftButton")
    button:RegisterForClicks("AnyUp")
    -- the layout of the other minimap buttons (LibDBIcon): a dark disc, the icon cut round on it, the metal ring over both
    local ground = button:CreateTexture(nil, "BACKGROUND")
    ground:SetSize(22, 22)
    ground:SetPoint("TOPLEFT", 5, -4)
    ground:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(20, 20)
    button.icon:SetPoint("TOPLEFT", 6, -5)
    button.icon:SetTexture(ICON)
    button.icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    local mask = button:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(button.icon)
    button.icon:AddMaskTexture(mask)
    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:SetScript("OnClick", function(_, which) click(which) end)
    button:SetScript("OnEnter", function(self)
        if not dragging then showTip(self) end
    end)
    button:SetScript("OnLeave", function() fm.HideTooltip() end)
    button:SetScript("OnDragStart", function(self)
        dragging = true
        fm.HideTooltip()
        self:SetScript("OnUpdate", follow)
    end)
    button:SetScript("OnDragStop", function(self)
        dragging = false
        self:SetScript("OnUpdate", nil)
    end)
    place()
end

function mapButton.Refresh()
    if not button then return end
    button:SetShown(fm.db.minimapButton and true or false)
    button.icon:SetDesaturated(not fm.mode.on)
end

fm.OnLogin(function()
    if Minimap then create() end
    if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
        AddonCompartmentFrame:RegisterAddon({
            text = "Pylos Fishing",
            icon = ICON,
            notCheckable = true,
            func = function(_, data)
                click((GetMouseButtonClicked and GetMouseButtonClicked()) or (type(data) == "table" and data.buttonName)
                    or "LeftButton")
            end,
            funcOnEnter = showTip,
            funcOnLeave = function() fm.HideTooltip() end,
        })
    end
    mapButton.Refresh()
end)

fm.WhenMode(function() mapButton.Refresh() end)
