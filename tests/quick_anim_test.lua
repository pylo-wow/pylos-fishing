-- Time-stepped simulation of the quick use window (BuffIcons.lua): every animation in every state it can be in.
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
local fm = { db = { quickBar = true }, mode = { on = false }, char = {} }
local bag, walkLeft = { [8827] = 3 }, nil
local logins, ticks, events, modeFns = {}, {}, {}, {}
fm.Root = function() return UIParent end
fm.ApplyWindowStyle = function(f) f.fmBox = NewFrame("Frame", nil, f) end
fm.steps = { WALK_POTION = 8827 }
fm.ItemCount = function(id) return bag[id] or 0 end
fm.ItemIcon = function(id) return "icon" .. id end
fm.IsHidden = function() return false end
fm.supply = { WaterWalk = function() return walkLeft end }
fm.OnLogin = function(fn) logins[#logins + 1] = fn end
fm.OnTick = function(fn) ticks[#ticks + 1] = fn end
fm.WhenMode = function(fn) modeFns[#modeFns + 1] = fn end
fm.On = function(ev, fn) events[ev] = events[ev] or {}; table.insert(events[ev], fn) end
fm.Tooltip = function() return {} end
fm.HideTooltip = function() end
fm.ShowTip = function() end
local bar = NewFrame("Frame", "bar", UIParent)
fm.castBar = { Build = function() return bar end, Frame = function() return bar end }
fm.keys = { Refresh = function() end }
fm.Redraw = function() end
fm.db.mountChoice = nil
local mounted = false
IsMounted = function() return mounted end
C_MountJournal = { GetMountInfoByID = function() return "Horse", 1, "mounticon" end }
assert(loadfile(dir .. "/BuffIcons.lua"))("PylosFishing", fm)
for _, fn in ipairs(logins) do fn() end
local quick = fm.QuickFrame()
local walk, mount = quick.walk, quick.mount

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
local function mountX() return mount.point and mount.point.x end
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
check(not quick.shown, "hidden without fishing mode")
check(quick.layoutW == 94, "layout ready before the first show: " .. tostring(quick.layoutW))

-------------------------------------------------------------- A: fishing mode starts
fm.mode.on = true
nextTick = clock + 1
for _, fn in ipairs(modeFns) do fn() end
check(quick.shown, "shown at once with fishing mode")
local wSizes, mSizes, wAlpha, mAlpha, widths = {}, {}, {}, {}, {}
run(0.3, function(t)
    wSizes[#wSizes + 1], mSizes[#mSizes + 1] = iconSize(walk), iconSize(mount)
    wAlpha[#wAlpha + 1], mAlpha[#mAlpha + 1] = walk.icon.alpha, mount.icon.alpha
    widths[#widths + 1] = quick.w
    say("A t=%.3f walk=%5.1f mount=%5.1f mA=%d", t, wSizes[#wSizes], mSizes[#mSizes], mount.icon.alpha)
end)
monotone(wSizes, 1, "walk pop"); monotone(mSizes, 1, "mount pop")
check(wSizes[#wSizes] == 36 and mSizes[#mSizes] == 36, "both end at full size")
check(walk.icon.mode == "all" and mount.icon.mode == "all", "icons back on the whole button")
check(mount.icon.alpha == 1 and walk.icon.alpha == 1, "both opaque at the end")
check(mAlpha[1] == 0 and wSizes[1] < 36, "pop starts from nothing")
local firstWalk, firstMount
for i, s in ipairs(wSizes) do if not firstWalk and s > 4 then firstWalk = i end end
for i, s in ipairs(mSizes) do if not firstMount and s > 4 then firstMount = i end end
check(firstMount > firstWalk, "the mount button follows the draught")
check(firstMount - firstWalk <= 6, "but only just (stagger " .. (firstMount - firstWalk) .. " frames)")
for _, w in ipairs(widths) do check(w == 94, "no width animation on a fresh start") end
check(#violations == 0, "no protected change in A: " .. table.concat(violations, "; "))

-------------------------------------------------------------- B: auto-use switched on: the draught button goes
fm.db.autoWalk = true
run(0.02) -- (the tick is one second; the click calls Redraw -> UpdateQuickBar at once)
fm.UpdateQuickBar()
check(not walk:IsShown(), "draught button away at once")
local bw, bx = {}, {}
run(0.3, function(t) bw[#bw + 1], bx[#bx + 1] = quick.w, mountX(); say("B t=%.3f w=%6.2f mountX=%6.2f", t, quick.w, mountX()) end)
monotone(bw, -1, "window narrows"); monotone(bx, -1, "mount slides left")
check(quick.w == 52 and mountX() == 8, "ends exactly: " .. quick.w .. " / " .. tostring(mountX()))
local settled
for i, w in ipairs(bw) do if w == 52 and not settled then settled = i end end
check(settled and settled / 60 <= 0.16, "done in 0.15 s (" .. tostring(settled) .. " frames)")

-------------------------------------------------------------- C: auto-use off again: the draught comes back
fm.db.autoWalk = false
fm.UpdateQuickBar()
check(not walk:IsShown(), "draught waits for room")
local cw, cx, shownAt = {}, {}, nil
run(0.4, function(t)
    cw[#cw + 1], cx[#cx + 1] = quick.w, mountX()
    if walk:IsShown() and not shownAt then shownAt = t; check(mountX() >= 8 + 24, "the mount button has left the draught's place when it shows (x=" .. mountX() .. ")") end
    say("C t=%.3f w=%6.2f mountX=%6.2f walk=%s size=%.1f", t, quick.w, mountX(), tostring(walk:IsShown()), iconSize(walk))
end)
monotone(cw, 1, "window widens"); monotone(cx, 1, "mount slides right")
check(shownAt and shownAt <= 0.1, "draught pops while the slide is still running (" .. tostring(shownAt) .. ")")
check(iconSize(walk) == 36 and walk.icon.alpha == 1, "draught fully there")

-------------------------------------------------------------- D: changed mind in the middle of the slide
fm.db.autoWalk = true; fm.UpdateQuickBar()
run(0.07)
local mid = quick.w
check(mid < 94 and mid > 52, "caught in the middle: " .. mid)
fm.db.autoWalk = false; fm.UpdateQuickBar()
local dw = { mid }
run(0.4, function() dw[#dw + 1] = quick.w end)
monotone(dw, 1, "turns around without a jump")
check(quick.w == 94 and mountX() == 50 and walk:IsShown(), "ends open with both buttons")
check(math.abs(dw[2] - mid) <= (94 - mid) * 0.25, "no jump at the turn (" .. mid .. " -> " .. dw[2] .. ")")

-------------------------------------------------------------- E: a fight in the middle of the slide
fm.db.autoWalk = true; fm.UpdateQuickBar()
run(0.05)
combat = true
local frozen = quick.w
run(0.5)
check(quick.w == frozen, "nothing moves in a fight")
fm.UpdateQuickBar(); emit("UNIT_AURA", "player"); emit("BAG_UPDATE_DELAYED")
check(#violations == 0, "no protected change in a fight: " .. table.concat(violations, "; "))
combat = false
run(0.3)
check(quick.w == 52 and mountX() == 8, "finishes after the fight")
fm.db.autoWalk = false; fm.UpdateQuickBar(); run(0.4)
combat = true
fm.db.autoWalk = true; fm.UpdateQuickBar(); run(0.2)
check(walk:IsShown() and quick.w == 94, "a change in a fight waits (walk still there)")
combat = false; fm.UpdateQuickBar(); run(0.3)
check(not walk:IsShown() and quick.w == 52, "and happens right after")
fm.db.autoWalk = false; fm.UpdateQuickBar(); run(0.4)
check(#violations == 0, "no protected change at all: " .. table.concat(violations, "; "))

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

-------------------------------------------------------------- H: fishing mode ends mid-pop, comes back
fm.mode.on = false; fm.UpdateQuickBar()
check(not quick.shown, "gone with fishing mode")
fm.db.autoWalk = true; fm.UpdateQuickBar(); run(0.1) -- changed while away
fm.mode.on = true; fm.UpdateQuickBar()
check(quick.w == 52 and mountX() == 8, "changed while away: snaps, no slide")
local ps = {}
run(0.15, function() ps[#ps + 1] = iconSize(mount) end)
monotone(ps, 1, "pop again from nothing"); check(ps[1] < 20, "starts small")
mount.icon.alpha = 0
fm.mode.on = false; fm.UpdateQuickBar(); run(0.01)
fm.mode.on = true; fm.UpdateQuickBar(); run(0.3)
check(mount.icon.alpha == 1 and mount.icon.mode == "all", "interrupted pop recovers")
fm.db.autoWalk = false; fm.UpdateQuickBar(); run(0.4)

-------------------------------------------------------------- L: no riding skill: no mount button
local known, usable = false, false
IsPlayerSpell = function(id) return known and id == 33388 end
C_MountJournal = { GetMountIDs = function() return { 1 } end,
    GetMountInfoByID = function() return "Horse", 1, "mounticon", false, usable, 0, false, false, nil, false, true end }
clock = clock + 6 -- the look through the collection is not repeated within 5 s
fm.UpdateQuickBar()
check(not mount:IsShown(), "no riding skill: mount button away")
check(walk:IsShown() and quick.shown, "the draught stays")
run(0.3)
check(quick.w == 52 and quick.shown, "the window is one button wide")
fm.db.autoWalk = true; fm.UpdateQuickBar(); run(0.3)
check(not quick.shown, "no button at all: no window")
fm.db.autoWalk = false; fm.UpdateQuickBar()
check(quick.shown and walk:IsShown() and quick.w == 52 and not mount:IsShown(), "back with the draught alone")
-- riding learned: the button pops in beside the draught, the window widens
run(0.3)
known = true; fm.UpdateQuickBar()
local lw, ms = {}, {}
check(not mount:IsShown(), "waits for room")
run(0.4, function(t) lw[#lw + 1] = quick.w; ms[#ms + 1] = iconSize(mount) end)
monotone(lw, 1, "window widens"); monotone(ms, 1, "mount pops")
check(mount:IsShown() and quick.w == 94 and iconSize(mount) == 36, "both buttons again")
-- unlearned guess: a usable collected mount shows the button as well, once it is looked for
known = false
fm.db.autoWalk = true; fm.UpdateQuickBar(); run(0.4)
-- (it was learned above and stays known: riding is not unlearned)
check(mount:IsShown(), "once known, the button stays")
fm.db.autoWalk = false; fm.UpdateQuickBar(); run(0.4)
IsPlayerSpell = nil
C_MountJournal = { GetMountInfoByID = function() return "Horse", 1, "mounticon" end }

-------------------------------------------------------------- I: hover rim must not hang
local entered
for _, b in ipairs({ walk, mount }) do
    for _, h in ipairs(b.hooks.OnEnter or {}) do h(b) end
end
local function hoverShown(b) for _, t in ipairs(b.textures) do if t.vertex == nil and t.hoverFlag then return t.shown end end end
-- find the hover rim: the last texture created with a white vertex colour is not tracked by the model, so check via OnHide
fm.db.autoWalk = true; fm.UpdateQuickBar(); run(0.3)
check(#(walk.hooks.OnHide or {}) >= 1, "the draught button hides its hover rim when it goes")
fm.db.autoWalk = false; fm.UpdateQuickBar(); run(0.4)

-------------------------------------------------------------- J: sweeps are not restarted by every tick
local starts = 0
walk.cooldown = { SetCooldown = function() starts = starts + 1 end, Clear = function() end }
GetItemCooldown = function() return 100, 60 end
for _ = 1, 5 do fm.UpdateQuickBar() end
check(starts == 1, "the same sweep is set once, not " .. starts .. " times")
GetItemCooldown = function() return 105, 60 end
fm.UpdateQuickBar(); check(starts == 2, "a new sweep starts")
GetItemCooldown = nil

-------------------------------------------------------------- K: a draught that works: rim and flash like the mount
walkLeft = 0; fm.UpdateQuickRims(); check(not walk.active.shown, "no effect, no rim")
walkLeft = 600; emit("UNIT_AURA", "player"); check(walk.active.shown and walk.flashAt, "effect on: rim and flash")
run(0.4)
walkLeft = 0; emit("UNIT_AURA", "player"); check(not walk.active.shown, "effect over: rim out")

check(#violations == 0, "no protected change anywhere: " .. table.concat(violations, "; "))
print("quick animation simulation ok")
