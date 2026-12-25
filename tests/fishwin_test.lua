-- Offline check of the row of buttons in the cast bar: BuffIcons.lua (UpdateQuickBar), and of the caught list: CatchList.lua (CatchRows, CatchCells)
local dir = arg[1]
local function Sub()
    local o = { vals = {} }
    local function Setter(k) return function(_, v) o.vals[k] = v end end
    o.SetTexture, o.SetDesaturated, o.SetAlpha, o.SetText = Setter("tex"), Setter("desat"), Setter("alpha"), Setter("text")
    return o
end
local function Row()
    local none = { }
    function none:SetShown(v) self.shown = v end
    return { icon = Sub(), time = Sub(), count = Sub(), none = none }
end
local function UseRow()
    local none, sweep = {}, { set = nil }
    function none:SetShown(v) self.shown = v end
    function sweep:SetCooldown(s, d) self.set = { s, d } end
    function sweep:Clear() self.set = nil end
    local shown = true
    return { icon = Sub(), count = Sub(), none = none, cooldown = sweep, SetShown = function(_, v) shown = v end, Show = function() shown = true end,
        IsShown = function() return shown end, IsShownNow = function() return shown end }
end
local bag = { [6529] = 3, [4594] = 2 }
C_Item = { GetItemIconByID = function(id) return "icon" .. id end }
local foodLeft, foodBonus, eating, pole = nil, nil, false, true
local info = { [13758] = { "Raw Redgill", nil, 1, nil, nil, nil, nil, nil, nil, "rg" }, [6291] = { "Raw Brilliant Smallfish", nil, 1, nil, nil, nil, nil, nil, nil, "bs" } }
C_Container = { GetItemCooldown = function() end }
C_Spell = { GetSpellCooldown = function() end }
local ns = { boxes = { Is = function(id) return id == 5000 end },
    rod = { Held = function() return pole end }, supply = { Plan = function() return { lure = 6529, newLure = 6529, food = bag[4594] > 0 and 4594 or nil } end, RefreshLure = function() end, Eating = function() return eating end, FoodTimer = function() return foodLeft, foodBonus end}, worth = { Each = function(id) return ({ [13758] = 12345, [6291] = 250, [4000] = 5 })[id] or 0 end },
    ItemCount = function(id) return bag[id] or 0 end,
    Duration = function(s) return math.floor(s) .. "s" end,
    GetItemInfo = function(id) local i = info[id]; if i then return unpack(i, 1, 10) end end,
    ItemLink = function() end,
    Shorten = function(s) return s end,
}
ns.db = {}
ns.ItemIcon = nil -- CatchList.lua defines it
local function Lit() local t = {}; function t:SetShown(v) self.shown = v end; return t end
local quick = { SetShown = function(self, v) self.on = v end, IsShown = function(self) return self.on end }
for _, key in ipairs({ "auto", "walk", "mount" }) do
    local b = UseRow(); b.auto, b.active = Lit(), Lit(); quick[key] = b
end
quick.walk.itemID, quick.walk.fallback = 8827, "fw"
local due, barShown = {}, true
ns.castBar = { Frame = function() return { IsShown = function() return barShown end } end, Due = function(step) return due[step] end, ShortTime = function(s) return s .. "s" end }
ns.On = function() end
GetTime = GetTime or function() return 0 end
ns.OnLogin, ns.OnTick, ns.IsHidden = function() end, function() end, function() return false end
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/CatchList.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Motion.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Data.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/BuffIcons.lua"))("PylosFishing", ns)
local db = ns.db
InCombatLockdown = function() return false end
local function update() ns.UpdateQuickBar(quick); for _, key in ipairs({ "auto", "walk", "mount" }) do local b = quick[key]; b.active.shown, b.icon.vals.desat = b.rimOn, b.grey end end -- faded by AnimateQuick (quick_anim_test)
local rowsOf = ns.CatchRows

barShown = false; update(); assert(quick.on == false and quick.auto.icon.vals.tex == nil, "no bar: no row, nothing drawn"); barShown = true
update()
assert(quick.on, "with the bar")
assert(quick.auto.active.shown and quick.auto.icon.vals.desat == false, "the one switch is on")
assert(quick.walk.icon.vals.desat == true and quick.walk.count.vals.text == "" and quick.walk.none.shown, "no draught: grey, no count, crossed out")
-- the gold rim: the key uses it next / the mount is on
assert(not quick.walk.active.shown, "not due: no rim"); due.walk = true; update(); assert(quick.walk.active.shown, "due: rim")
assert(quick.walk.flashAt ~= nil, "the rim coming on flashes once"); quick.walk.flashAt = nil
update(); assert(quick.walk.flashAt == nil, "no new flash while it stays on"); due = {}; update(); assert(not quick.walk.active.shown, "used: no rim")
IsMounted = function() return true end; update(); assert(quick.mount.active.shown == true, "mounted: rim")
IsMounted = nil; update(); assert(quick.mount.active.shown == false, "on foot: no rim")
-- cooldown sweep: only a real wait counts; hidden values are ignored
C_Container = C_Container or {}; C_Container.GetItemCooldown = function() return 100, 30 end
ns.UpdateQuickBar(quick); assert(quick.walk.cooldown.set and quick.walk.cooldown.set[2] == 30, "draught on cooldown: the sweep runs")
C_Container = C_Container or {}; C_Container.GetItemCooldown = function() return 0, 0 end
ns.UpdateQuickBar(quick); assert(quick.walk.cooldown.set == nil, "ready: no sweep")
C_Container.GetItemCooldown = function() end
-- the draught: how many, the mark while the key drinks it
bag[8827] = 2; db.autoWalk = true; update()
assert(quick.walk.icon.vals.desat == false and quick.walk.count.vals.text == 2 and quick.walk.auto.shown, "in the bags, no effect, auto")
bag[8827] = 0; db.autoWalk = nil; update()
assert(quick.walk.icon.vals.desat and quick.walk.none.shown and not quick.walk.auto.shown, "none left, by hand")
update()
assert(quick.mount.icon.vals.tex == "Interface/Icons/Ability_Mount_RidingHorse", "no mount chosen: the horse icon")
C_MountJournal = { GetMountInfoByID = function() return "Horse", 1, "mounticon" end }; db.mountChoice = 7; ns.UpdateQuickBar(quick)
assert(quick.mount.icon.vals.tex == "mounticon", "chosen mount: its icon"); db.mountChoice = nil; C_MountJournal = nil
-- a travel form as the mount: its icon, a secure macro on the mount buttons (left click only); a mount or none clears it
local attrs, btn = {}, {}
function btn:SetAttribute(k, v) attrs[k] = v end
ns.mountButtons = { btn }
UnitClassBase = function() return "SHAMAN" end; IsPlayerSpell = function(id) return id == 2645 end
C_Spell = { GetSpellCooldown = function() end, GetSpellName = function() return "Ghost Wolf" end, GetSpellTexture = function() return "wolficon" end }
db.mountChoice = "wolf"; ns.UpdateQuickBar(quick)
C_Spell.GetSpellCooldown = function() return { startTime = 5, duration = 20 } end; ns.UpdateQuickBar(quick)
assert(quick.mount.cooldown.set and quick.mount.cooldown.set[2] == 20, "a form on cooldown: the sweep runs"); C_Spell.GetSpellCooldown = function() end
assert(quick.mount.icon.vals.tex == "wolficon", "form: its icon")
assert(attrs.type1 == "macro" and attrs.macrotext1:find("/cast [noform] Ghost Wolf", 1, true) and attrs.type == nil, "form: macro on the left click")
db.mountChoice = "travel"; ns.UpdateQuickBar(quick)
assert(attrs.type1 == nil and ns.MountForm() == nil, "a form of another class: nothing")
db.mountChoice = nil; ns.UpdateQuickBar(quick); assert(attrs.type1 == nil, "no choice: no macro")
UnitClassBase, IsPlayerSpell, C_Spell = nil, nil, nil
db.autoSupplies = false; update()
assert(quick.auto.icon.vals.desat and not quick.auto.active.shown, "switched off: the button is grey"); db.autoSupplies = nil

-- the rows: sorted by the pile's value (price times amount) by default, "count" and "name" on demand
local function ids(rows) local out = {} for _, r in ipairs(rows) do out[#out + 1] = r.id or r.kind end return out end
local function strip(s) return (s:gsub("|T.-|t ?", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
db.catchSort = "price"
local rows, rowOf, total, biggest = rowsOf({ [13758] = 3, [6291] = 12, [999] = 1 })
assert(#rows == 3 and rows[1].id == 13758 and rows[2].id == 6291 and rows[3].id == 999, "sorted by pile value: 37035, 3000, 0")
assert(rows[1].value == 37035 and rows[1].each == 12345 and rows[1].count == 3, "value of the pile")
assert(total == 40035 and biggest == 37035, "total and biggest pile: " .. total .. " " .. biggest)
assert(rowOf[13758] == 1 and rowOf[999] == 3, "row of an item")
do -- opened from the bags, none caught: a row of its own, its contents count
    local list, at, sum = rowsOf({ [6291] = 1 }, { [5000] = { [13758] = 2 } }, { [5000] = 3 }, { [5000] = 7 })
    local box = list[at[5000]]
    assert(box and box.count == 0 and box.bags == 3 and box.value == 2 * 12345 + 7, "a row for the box from the bags")
    assert(strip(select(3, ns.CatchCells(box))) == "3", "how many were opened"); assert(sum == box.value + 250, "in the value: " .. sum)
    assert(rowsOf({ [5000] = 2 }, { [5000] = {} }, { [5000] = 1 })[1].bags == nil, "caught: opened of caught")
end
do -- a fish that also came out of a container above it: the flight goes to its own row
    local list, at = rowsOf({ [13758] = 3, [6291] = 1 }, { [13758] = { [6291] = 2 } }, { [13758] = 1 })
    assert(list[at[6291]].kind == "item", "its own row")
end
local name, value, count = ns.CatchCells(rows[2])
assert(name:find("Brilliant") and count == 12 and value:find("^30") and value:find("s"), "cells: name, value of the pile, count: " .. value)
assert(select(1, ns.CatchCells(rows[3])):find("%.%.%."), "uncached item shows ...")
local many = {}
for i = 1, 20 do many[i] = i end
assert(#rowsOf(many) == 20, "all rows: the window scrolls")
db.catchSort = "count"
assert(rowsOf({ [13758] = 3, [6291] = 12 })[1].id == 6291, "count: biggest pile first")
db.catchSort = "name"
info[4000] = { "Pearl", nil, 2 }
local byName = ids(rowsOf({ [13758] = 3, [6291] = 12, [4000] = 7, [999] = 1 }))
assert(byName[1] == 4000 and byName[2] == 6291 and byName[3] == 13758 and byName[4] == 999, "name: A to Z, uncached last")
db.catchSort = nil

-- groups: fish, containers, other; heads carry count and value; a folded head hides its rows
info[5000] = { "Waterlogged Crate", nil, 1 }
ns.data = { IS_FISH = { [13758] = true, [6291] = true } }
local g = rowsOf({ [13758] = 1, [5000] = 2, [4000] = 3 }, nil, nil, nil, { groups = true })
assert(#g == 6 and g[1].kind == "group" and g[1].key == "fish" and g[2].id == 13758 and g[3].key == "box" and g[4].id == 5000
    and g[5].key == "other" and g[6].id == 4000, "fish, containers, other")
assert(g[1].value == 12345 and g[1].count == 1, "head: sum of its rows")
assert(strip(ns.CatchCells(g[1])):find("Fish"), "head text")
local fold = rowsOf({ [13758] = 1, [5000] = 2 }, nil, nil, nil, { groups = true, collapsed = { ["g:fish"] = true } })
assert(#fold == 3 and fold[1].folded and fold[2].key == "box", "folded head: only the head")
-- no groups: one flat list
assert(#rowsOf({ [13758] = 1, [5000] = 2, [4000] = 3 }, nil, nil, nil, { groups = false }) == 3, "no groups: no heads")

-- a container: what came out follows (collapsible); its value is what came out plus the ones not opened yet
local c = rowsOf({ [5000] = 2, [6291] = 1 }, { [5000] = { [4000] = 3, [13758] = 1 } }, { [5000] = 1 }, { [5000] = 300 })
assert(#c == 5, "crate, two items, coins, fish")
local box
for _, r in ipairs(c) do if r.id == 5000 then box = r end end
-- 1 unopened x 0 + 12345 + 3 x 5 + 300 coins = 12660 (the crate has no price)
assert(box.value == 12660 and box.opened == 1 and box.fold == "minus", "container value: " .. box.value)
local kinds = {}
for _, r in ipairs(c) do kinds[#kinds + 1] = r.kind end
assert(table.concat(kinds, ",") == "item,coins,inner,inner,item", "inner rows and coins under the container: " .. table.concat(kinds, ","))
local n1, _, cnt = ns.CatchCells(box)
assert(cnt == "1/2" and n1:find("%-|r"), "opened of caught, a minus to fold")
local folded = rowsOf({ [5000] = 2 }, { [5000] = { [4000] = 3 } }, { [5000] = 1 }, nil, { collapsed = { [5000] = true } })
assert(#folded == 1 and folded[1].fold == "plus", "collapsed container: its rows are gone")
local innerRow
for _, r in ipairs(c) do if r.kind == "inner" and r.id == 4000 then innerRow = r end end
assert(ns.CatchCells(innerRow):find("^    "), "content indented")
-- the session total is the sum of the rows
local _, _, sum = rowsOf({ [5000] = 2, [6291] = 1 }, { [5000] = { [4000] = 3, [13758] = 1 } }, { [5000] = 1 }, { [5000] = 300 })
assert(sum == 12660 + 250, "total adds up: " .. sum)
-- price sort ranks a container by what came out of it
db.catchSort = "price"
local ranked = rowsOf({ [5000] = 1, [6291] = 1 }, { [5000] = { [13758] = 2 } }, { [5000] = 1 })
assert(ranked[1].id == 5000, "a container worth 24690 ranks first")
-- the price of one: what the rows show, their order and bars; the values below stay those of the pile
local one, _, all, top = rowsOf({ [6291] = 60, [13758] = 1, [5000] = 3 }, { [5000] = { [6291] = 4 } }, { [5000] = 2 }, { [5000] = 100 }, { groups = true, each = true })
local by = {}; for _, r in ipairs(one) do by[r.kind .. (r.id or r.key or "")] = r end
assert(one[1].kind == "group" and one[1].value == 27345 and one[2].id == 13758 and one[3].id == 6291 and one[3].shown == 250 and one[3].value == 15000, "one: 12345 before 250, the head counts all")
assert(by.item5000.shown == 550 and by.inner6291.shown == 250 and by.coins.value == 100 and all == 28445 and top == 12345, "a container: what one opening brought")
assert(strip(select(2, ns.CatchCells(one[3]))) == strip(ns.ShortMoney(250)), "the list says the price of one")
db.catchSort = nil
print("fishwin tests ok")
