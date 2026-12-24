-- Permissive frame objects for offline tests: every method exists and does nothing, except the few that
-- tests want to look at (SetAttribute/GetAttribute, SetScript, Show/Hide/IsShown, SetText).
-- Usage: dofile(dir .. "/frame_stub.lua")() installs CreateFrame, UIParent and WorldFrame as globals.
-- LIVE_FRAMES = LiveFrames() before the first frame: hooks add to the script, Show and Hide run OnShow and OnHide when
-- they change something, sizes, scales and texts are kept.
function LiveFrames()
    local function Set(self, shown)
        shown = shown and true or false
        if self.shown == shown then return end
        self.shown = shown
        local script = self.scripts[shown and "OnShow" or "OnHide"]
        if script then script(self) end
    end
    return {
        HookScript = function(self, event, fn)
            local before = self.scripts[event]
            self.scripts[event] = before and function(...) before(...); fn(...) end or fn
        end,
        Show = function(self) Set(self, true) end, Hide = function(self) Set(self, false) end, SetShown = Set,
        SetSize = function(self, w, h) self.w, self.h = w, h end,
        SetWidth = function(self, w) self.w = w end, SetHeight = function(self, h) self.h = h end,
        GetWidth = function(self) return self.w or 0 end, GetHeight = function(self) return self.h or 0 end,
        SetScale = function(self, k) self.scale = k end, GetScale = function(self) return self.scale or 1 end,
        GetEffectiveScale = function(self) return self.scale or 1 end, GetText = function(self) return self.text end,
    }
end

local function Frame(name)
    local f = { attrs = {}, scripts = {}, shown = false, name = name }
    ALL_FRAMES = ALL_FRAMES or {}
    ALL_FRAMES[#ALL_FRAMES + 1] = f
    return setmetatable(f, { __index = function(t, k)
        if type(k) ~= "string" or not k:match("^%u") then return nil end -- fields (anim, info...) are nil, methods are capitalised
        if k == "SetAttribute" then return function(self, a, v) self.attrs[a] = v end end
        if k == "GetAttribute" then return function(self, a) return self.attrs[a] end end
        if LIVE_FRAMES then local live = LIVE_FRAMES[k]; if live then return live end end
        if k == "SetScript" or k == "HookScript" then return function(self, ev, fn) self.scripts[ev] = fn end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "IsShown" then return function(self) return self.shown end end
        if k == "SetShown" then return function(self, v) self.shown = v and true or false end end
        if k == "SetText" then return function(self, s) self.text = s end end
        if k == "GetFrameLevel" then return function() return 5 end end
        if k == "SetAlpha" then return function(self, a) self.alpha = a end end
        if k == "GetAlpha" then return function(self) return self.alpha end end
        if k == "GetFontString" then return function(self) return self end end -- the text of a button is its own
        if k == "GetStringHeight" then return function() return 12 end end
        if k == "GetStringWidth" or k == "GetUnboundedStringWidth" then return function() return 50 end end
        if k == "CreateFontString" then return function(_, _, _, font) -- the game refuses anything but a name here
            assert(font == nil or type(font) == "string", "CreateFontString: the template is no name")
            return Frame()
        end end
        if k == "CreateTexture" or k == "CreateMaskTexture" then return function() return Frame() end end
        return function() end
    end })
end
-- the parts the game's templates bring with them
local function Bar()
    local bar = Frame()
    bar.Fill = Frame()
    return bar
end
local function Entry(f) f.Content = Frame(); f.Content.Name = Frame(); f.Content.SkillsBar = Bar() end
local TEMPLATES = {
    PortraitFrameTemplate = function(f) f.CloseButton, f.TopTileStreaks, f.Bg = Frame(), Frame(), Frame() end,
    LargeSideTabButtonTemplate = function(f)
        f.Icon, f.Mask, f.Background, f.SelectedTexture, f.TabGlow, f.HighlightTexture = Frame(), Frame(), Frame(), Frame(), Frame(), Frame()
        f.SetCustomOnMouseUpHandler = function(self, fn) self.scripts.OnClick = fn end -- a test "clicks" the tab
    end,
    MinimalSliderWithSteppersTemplate = function(f) -- the game's slider: Init, callbacks, the Slider inside
        f.Slider, f.Back, f.Forward = Frame(), Frame(), Frame()
        f.Init = function(self, value, min, max, steps) self.value, self.min, self.max, self.steps = value, min, max, steps end
        f.callbacks = {}
        f.RegisterCallback = function(self, event, fn, owner) self.callbacks[event] = function(...) return fn(owner, ...) end end
    end,
    WowStyle1DropdownTemplate = function(f) -- the game's dropdown: SetupMenu, GenerateMenu builds the radio entries
        f.SetupMenu = function(self, fn) self.menuFn = fn; self:GenerateMenu() end
        f.OverrideText = function(self, text) self.text = text end
        f.GenerateMenu = function(self)
            self.radios, self.columns = {}, 1
            local function Entry(kind) return function(_, text, isSelected, setSelected, data)
                self.radios[#self.radios + 1] = { text = text, kind = kind, selected = isSelected(data), isSelected = isSelected, pick = function() setSelected(data) end }
            end end
            self.menuFn(self, { SetGridMode = function(_, _, columns) self.columns = columns end, CreateRadio = Entry("radio"), CreateCheckbox = Entry("check") })
        end
        f.Choose = function(self, text) -- opens it and takes the first entry with this text
            self:GenerateMenu()
            for _, r in ipairs(self.radios) do if r.text:find(text, 1, true) then r.pick() return end end
            error("no entry " .. text)
        end
    end,
    SkillsBarTemplate = function(f) f.Fill = Frame() end,
    SkillsHeaderTemplate = function(f) f.Name, f.StateIcon = Frame(), Frame() end,
    SkillsEntryTemplate = Entry,
    SkillsSubHeaderTemplate = function(f) Entry(f); f.ToggleCollapseButton = Frame() end,
}
return function()
    CreateFrame = function(_, name, _, template)
        local f = Frame(name)
        if name then _G["frame_" .. name] = f end
        if TEMPLATES[template] then TEMPLATES[template](f) end
        return f
    end
    UIParent, WorldFrame = Frame("UIParent"), Frame("WorldFrame")
    MenuConstants = { VerticalGridDirection = 1 }
    Menu = { GetManager = function() return { HandleESC = function() return false end } end }
    MinimalSliderWithSteppersMixin = { Event = { OnValueChanged = "OnValueChanged", OnInteractStart = "OnInteractStart", OnInteractEnd = "OnInteractEnd" },
        Label = { Left = 1, Right = 2, Top = 3, Min = 4, Max = 5 } }
    CreateMinimalSliderFormatter = function(_, fn) return fn end
    return Frame
end
