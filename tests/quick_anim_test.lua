-- Time-stepped simulation of the row of buttons in the cast bar (BuffIcons.lua): every animation in every state it can be in.
-- Frames are modelled with what matters here (shown flags and OnShow/OnHide, sizes, anchors, alpha) and one rule of the
-- game: a protected button, and the window that holds it, must not be shown, hidden, moved or resized in a fight.
-- Run with QUICK_TRACE=1 in the environment to print the traces.
local dir = arg[1]
local trace = os.getenv("QUICK_TRACE")
local clock, combat, violations = 0, false, {}
GetTime = function() return clock end
InCombatLockdown = function() return combat end

-------------------------------------------------------------- frame model
local Region, Frame = {}, {}
-- methods (capitalised) that the model does not know do nothing; every other missing field is nil
local function noop(k) if type(k) == "string" and k:match("^%u") then return function() end end end
Region.__index = function(t, k) return Region[k] or noop(k) end
Frame.__index = function(t, k) return Frame[k] or Region[k] or noop(k) end

local function forbid(f, what)
    if combat and (f.protected or f.holdsProtected) then violations[#violations + 1] = what .. " on " .. tostring(f.name or f.kind) end
end

function Region:SetSize(w, h) self.w, self.h = w, h end
function Region:SetAlpha(a) self.alpha = a end
function Region:GetAlpha() return self.alpha end
function Region:SetPoint(p, rel, rp, x, y)
    if type(rel) == "number" then x, y, rel, rp = rel, rp, nil, nil end -- SetPoint("CENTER", x, y) style
    self.mode, self.point = "points", { p = p, x = x or 0, y = y or 0 }
    forbid(self, "SetPoint")
end
function Region:SetAllPoints() self.mode, self.point = "all", nil end
function Region:ClearAllPoints() self.mode, self.point = nil, nil end
function Region:Show() self:SetShown(true) end
function Region:Hide() self:SetShown(false) end
function Region:SetShown(v) self.shown = v and true or false end
function Region:IsShown() return self.shown end

local function fire(f, ev, ...)
    if f.scripts[ev] then f.scripts[ev](f, ...) end
    for _, h in ipairs(f.hooks[ev] or {}) do h(f, ...) end
end
local function visible(f) return f.shown and (not f.parent or visible(f.parent)) end
local function cascade(f, ev)
    for _, c in ipairs(f.children) do
        if c.shown then fire(c, ev); cascade(c, ev) end
    end
end

local function NewFrame(kind, name, parent, template)
    local f = setmetatable({ kind = kind, name = name, parent = parent, children = {}, scripts = {}, hooks = {}, shown = true,
        alpha = 1, w = 0, h = 0, attrs = {}, template = template, textures = {} }, Frame)
    if template and template:find("Secure") then
        f.protected = true
        local p = parent
        while p do p.holdsProtected = true; p = p.parent end
    end
    if parent then table.insert(parent.children, f) end
    return f
end
function Frame:SetSize(w, h) forbid(self, "SetSize"); self.w, self.h = w, h end
function Frame:SetWidth(w) forbid(self, "SetWidth"); self.w = w end
function Frame:GetWidth() return self.w end
function Frame:SetScale(s) forbid(self, "SetScale"); self.scale = s end
function Frame:GetScale() return self.scale or 1 end
function Frame:SetScript(ev, fn) self.scripts[ev] = fn end
function Frame:GetScript(ev) return self.scripts[ev] end
function Frame:HookScript(ev, fn) self.hooks[ev] = self.hooks[ev] or {}; table.insert(self.hooks[ev], fn) end
function Frame:SetAttribute(k, v) self.attrs[k] = v end
function Frame:GetAttribute(k) return self.attrs[k] end
function Frame:IsVisible() return visible(self) end
function Frame:CreateTexture() local t = setmetatable({ shown = true, alpha = 1 }, Region); table.insert(self.textures, t); return t end
function Frame:CreateFontString() return setmetatable({ shown = true }, Region) end
function Frame:SetShown(v)
    v = v and true or false
    if v == self.shown then return end
    forbid(self, v and "Show" or "Hide")
    self.shown = v
    if not self.parent or visible(self.parent) then
        fire(self, v and "OnShow" or "OnHide")
        cascade(self, v and "OnShow" or "OnHide")
    end
end
function Frame:SetPoint(...) Region.SetPoint(self, ...) end
function Frame:IsMouseOver() return self.mouseOver end
function Frame:GetStringWidth() return 50 end

local UIParent = NewFrame("Frame", "UIParent")
CreateFrame = function(kind, name, parent, template) return NewFrame(kind, name, parent or UIParent, template) end

-------------------------------------------------------------- the addon around it
local fm = { L = function(s) return s end, LF = string.format, db = {}, mode = { on = false }, char = {} }
local bag, walkLeft = { [8827] = 3 }, nil
local logins, ticks, events, modeFns = {}, {}, {}, {}
fm.Root = function() return UIParent end
fm.ApplyWindowStyle = function(f) f.fmBox = NewFrame("Frame", nil, f) end
fm.steps = { WALK_POTION = 8827 }
fm.ItemCount = function(id) return bag[id] or 0 end
fm.ItemIcon = function(id) return "icon" .. id end
fm.IsHidden = function() return false end
local used = 0
fm.steps.WhenUsed = function() used = used + 1 end
fm.rod, fm.Duration = { Held = function() return true end }, tostring
fm.supply = { WaterWalk = function() return walkLeft end, RefreshLure = function() end, Plan = function() return { lure = 6529, food = 4594 } end, FoodTimer = function() end, Eating = function() end }
fm.OnLogin = function(fn) logins[#logins + 1] = fn end
fm.OnTick = function(fn) ticks[#ticks + 1] = fn end
fm.WhenMode = function(fn) modeFns[#modeFns + 1] = fn end
fm.On = function(ev, fn) events[ev] = events[ev] or {}; table.insert(events[ev], fn) end
fm.Tooltip = function() return {} end
fm.HideTooltip = function() end
fm.ShowTip = function() end
local bar = NewFrame("Frame", "bar", UIParent)
bar.shown, bar.w = false, 224
function Frame:GetFrameLevel() return 1 end
for _, script in ipairs({ "OnShow", "OnHide" }) do bar:SetScript(script, function() fm.UpdateQuickBar() end) end -- as in Meter.lua
local due = {}
fm.castBar = { Build = function() return bar end, Frame = function() return bar end, Due = function(step) return due[step] end, ShortTime = function(s) return s .. "s" end }
fm.keys = { Refresh = function() end }
fm.Redraw = function() end
fm.db.mountChoice = nil
local mounted = false
IsMounted = function() return mounted end
C_MountJournal = { GetMountInfoByID = function() return "Horse", 1, "mounticon" end }
assert(loadfile(dir .. "/BuffIcons.lua"))("PylosFishing", fm)
for _, fn in ipairs(logins) do fn() end
local quick = fm.QuickFrame()
local lure, walk, mount = quick.lure, quick.walk, quick.mount

-------------------------------------------------------------- simulation helpers
local function emit(ev, ...) for _, fn in ipairs(events[ev] or {}) do fn(...) end end
local nextTick = 1
local function frame(dt) -- one rendered frame
    clock = clock + dt
    if quick.shown and quick.scripts.OnUpdate then quick.scripts.OnUpdate(quick, dt) end
    while clock >= nextTick do nextTick = nextTick + 1; for _, fn in ipairs(ticks) do fn() end end
end
local function run(seconds, each, dt)
    dt = dt or 1 / 60
    local n = math.floor(seconds / dt + 0.5)
    for i = 1, n do frame(dt); if each then each(i * dt) end end
end
local function say(...) if trace then print(string.format(...)) end end
local function check(ok, msg) assert(ok, msg) end
local function monotone(list, dir_, what, slack)
    slack = slack or 1e-9
    for i = 2, #list do
        if dir_ > 0 then check(list[i] >= list[i - 1] - slack, what .. " must not go down at sample " .. i .. ": " .. list[i - 1] .. " -> " .. list[i])
        else check(list[i] <= list[i - 1] + slack, what .. " must not go up at sample " .. i .. ": " .. list[i - 1] .. " -> " .. list[i]) end
    end
end
local function iconSize(b) -- what is seen: nothing while it waits at alpha 0
    if not b.shown or (b.icon.alpha or 1) == 0 then return 0 end
    return b.icon.mode == "all" and 36 or (b.icon.w or 0)
end

-------------------------------------------------------------- 0: before fishing mode
fm.UpdateQuickBar()
check(not quick.shown, "hidden without the bar")
check(lure.point.x == 8 and quick.food.point.x == 49 and quick.auto.point.x == 90 and walk.point.x == 137 and mount.point.x == 178, "every button has its place")

-------------------------------------------------------------- A: the bar opens
nextTick = clock + 1
bar:Show()
check(quick.shown, "shown at once with the bar")
local sizes = { {}, {}, {}, {}, {} }
local buttons = { lure, quick.food, quick.auto, walk, mount }
run(0.4, function() for i, b in ipairs(buttons) do table.insert(sizes[i], iconSize(b)) end end)
local before = 0
for i, b in ipairs(buttons) do
    monotone(sizes[i], 1, "pop " .. i)
    check(sizes[i][1] < 36 and b.icon.mode == "all" and b.icon.alpha == b.alpha, "from nothing to its place " .. i)
    local first; for n, s in ipairs(sizes[i]) do if not first and s > 4 then first = n end end
    check(first > before and first - before <= 4, "one after the other " .. i); before = first
end

-------------------------------------------------------------- B: a lure about to run out blinks
fm.supply.lureSeconds = 60; fm.UpdateQuickBar()
local dim = 0; run(1, function() if lure.icon.alpha < 0.5 then dim = dim + 1 end end); check(dim == 0, "60 s: steady")
fm.supply.lureSeconds = 20; fm.UpdateQuickBar(); run(1, function() if lure.icon.alpha < 0.5 then dim = dim + 1 end end); check(dim > 10, "20 s: blinks")
fm.supply.lureSeconds = nil; fm.UpdateQuickBar(); check(lure.icon.alpha == 1, "over: steady")

-------------------------------------------------------------- C: clicks
check(not lure.scripts.OnClick and not quick.food.scripts.OnClick, "lure and food are only to look at")
quick.auto.scripts.OnClick(quick.auto); check(fm.db.autoSupplies == false and lure.icon.alpha == 0.6 and quick.food.icon.alpha == 0.6, "one button switches both off")
quick.auto.scripts.OnClick(quick.auto); check(fm.db.autoSupplies == true and lure.icon.alpha == 1, "and on")
walk.hooks.PostClick[1](walk, "RightButton"); check(fm.db.autoWalk == true and used == 0, "right click: the key drinks it")
walk.hooks.PostClick[1](walk, "RightButton"); check(fm.db.autoWalk == false, "and no more"); walk.hooks.PostClick[1](walk, "LeftButton"); check(used == 1, "left click: a use")
check(walk.attrs.type1 == "macro" and walk.attrs.type == nil, "only the left click drinks")

-------------------------------------------------------------- E: a fight: the bar goes just before it, nothing is touched during it
bar:Hide(); check(not quick.shown, "gone with the bar")
combat = true
fm.UpdateQuickBar(); emit("UNIT_AURA", "player"); emit("BAG_UPDATE_DELAYED"); fm.PlaceQuickBar(); run(1.5)
combat = false; bar:Show(); run(0.4); check(quick.shown, "back after it")
check(#violations == 0, "no protected change in a fight: " .. table.concat(violations, "; "))

-------------------------------------------------------------- F: the rim lights up (mounting) and goes out
local flashes = {}
local function flashTrace(label, seconds)
    local burst, sizes, alphas, rot = {}, {}, {}, {}
    run(seconds, function(t)
        if mount.burst.shown then burst[#burst + 1] = mount.burst.w; alphas[#alphas + 1] = mount.burst.alpha end
    end)
    return burst, alphas
end
mounted = false; emit("UNIT_AURA", "player")
check(not mount.active.shown and mount.flashAt == nil, "on foot: no rim")
mounted = true; emit("UNIT_AURA", "player")
check(mount.active.shown and mount.flashAt, "mounted: rim and flash")
local sizes, alphas = flashTrace("F", 0.4)
monotone(sizes, 1, "burst grows"); monotone(alphas, -1, "burst fades")
check(#sizes >= 10 and #sizes <= 16, "flash lasts about 0.25 s (" .. #sizes .. " frames)")
check(sizes[1] >= 50 and sizes[#sizes] <= 100, "burst between 50 and 100 px")
check(not mount.burst.shown and not mount.ring.shown, "flash gone afterwards")
emit("UNIT_AURA", "player"); run(0.5)
check(mount.flashAt == nil and not mount.burst.shown, "no second flash while it stays on")
mounted = false; emit("UNIT_AURA", "player")
check(not mount.active.shown and mount.flashAt == nil, "dismounted: rim out, no flash")
mounted = true; emit("UNIT_AURA", "player")
check(mount.flashAt, "mounted again: flashes again")
run(0.4)

-------------------------------------------------------------- G: a form as the mount
fm.db.mountChoice = "wolf"
UnitClassBase = function() return "SHAMAN" end
IsPlayerSpell = function(id) return id == 2645 end
C_Spell = { GetSpellName = function() return "Ghost Wolf" end, GetSpellTexture = function() return "wolficon" end }
local active
GetNumShapeshiftForms = function() return 1 end
GetShapeshiftFormInfo = function() return "i", active, true, 2645 end
mounted = true; active = false; fm.UpdateQuickRims()
check(not mount.active.shown, "mounted on something else, the wolf is not on: no rim")
active = true; fm.UpdateQuickRims()
check(mount.active.shown, "in wolf form: rim")
fm.db.mountChoice = "travel"; UnitClassBase = function() return "DRUID" end
IsPlayerSpell = function(id) return id == 783 end
GetShapeshiftFormInfo = function(i) return "i", true, true, 768 end -- cat form is on
fm.UpdateQuickRims()
check(not mount.active.shown, "another form of the druid does not light the travel form")
fm.db.mountChoice = nil; mounted = false; fm.UpdateQuickRims()
UnitClassBase, IsPlayerSpell, C_Spell, GetNumShapeshiftForms, GetShapeshiftFormInfo = nil, nil, nil, nil, nil
run(0.3)

-------------------------------------------------------------- L: no riding skill: the mount button is grey, in its place
IsPlayerSpell = function() return false end
C_MountJournal = { GetMountIDs = function() return {} end }
clock = clock + 31; fm.UpdateQuickBar(); check(mount:IsShown() and mount.icon.alpha == 0.6, "grey"); IsPlayerSpell = nil
fm.UpdateQuickBar(); check(mount.icon.alpha == 1, "can ride")

-------------------------------------------------------------- J: sweeps are not restarted by every tick
local starts = 0
walk.cooldown = { SetCooldown = function() starts = starts + 1 end, Clear = function() end }
GetItemCooldown = function() return 100, 60 end
for _ = 1, 5 do fm.UpdateQuickBar() end
check(starts == 1, "the same sweep is set once, not " .. starts .. " times")
GetItemCooldown = function() return 105, 60 end
fm.UpdateQuickBar(); check(starts == 2, "a new sweep starts")
GetItemCooldown = nil

-------------------------------------------------------------- K: due: rim and flash like the mount
due.walk = true; fm.UpdateQuickRims(); check(walk.active.shown and walk.flashAt, "due: rim and flash"); run(0.4)
due.walk = nil; fm.UpdateQuickRims(); check(not walk.active.shown, "drunk: rim out")

check(#violations == 0, "no protected change anywhere: " .. table.concat(violations, "; "))
print("quick animation simulation ok")
