-- Extravaganza.lua keeps one record per Stranglethorn Fishing Extravaganza (the Sunday tournament):
-- Speckled Tastyfish caught, when the 40th was in, whether and when the Master Angler quest was handed in, the rare fish.
-- The journal tab reads it (Journal.lua).
local _, fm = ...
local ex = {}
fm.extra = ex

local TASTY, MACE, NEEDED = 19807, 19808, 40
local WIN_QUEST = 8193
-- rare fish -> { its quest at the Fishbot 5000, what the quest gives }
ex.RARE = {
    { fish = 19803, quest = 8225, reward = 19969 }, -- Brownell's Blue Striped Racer: Nat Pagle's Extreme Anglin' Boots
    { fish = 19805, quest = 8221, reward = 19972 }, -- Keefer's Angelfish: Lucky Fishing Hat
    { fish = 19806, quest = 8224, reward = 19971 }, -- Dezian Queenfish: High Test Eternium Fishing Line
}
ex.TASTY, ex.MACE, ex.NEEDED, ex.MAP = TASTY, MACE, NEEDED, 1434 -- Stranglethorn Vale
local KEEP = 52

-- the day of time t on the server's calendar (the tournament is Sunday there; the PC's date splits a week when local
-- midnight falls into it); the PC's date while the server's offset is not known. Without `format`: the key of a week.
function ex.Day(t, format)
    format = format or "%Y-%m-%d"
    local offset = fm.db and fm.db.serverOffset
    if offset then return date("!" .. format, t + offset) end
    return date(format, t)
end

-- the record of the week of time t, made when asked for
function ex.Week(t, look)
    local all = fm.db.extravaganza
    local key = ex.Day(t)
    local w = all[key]
    if not w and look then return nil end -- only looking: no record made
    if not w then
        w = { day = key, time = t, fish = 0, rares = {}, mace = 0 }
        all[key] = w
        local keys = {}
        for k in pairs(all) do keys[#keys + 1] = k end
        table.sort(keys)
        while #keys > KEEP do all[table.remove(keys, 1)] = nil end
    end
    return w
end

-- weeks, newest first
function ex.Weeks()
    local list = {}
    for _, w in pairs(fm.db.extravaganza or {}) do list[#list + 1] = w end
    table.sort(list, function(a, b) return a.day > b.day end)
    return list
end

-- The server's offset from UTC in seconds, measured from its calendar (whole minutes: rounded to a quarter hour) and kept;
-- daylight saving is not followed, so a past week can be an hour off.
function ex.MeasureOffset()
    local get = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
    local cal = get and get()
    if not (cal and fm.db) then return end
    local now = GetServerTime and GetServerTime() or time()
    local diff = (cal.hour * 3600 + cal.minute * 60 - now % 86400 + 43200) % 86400 - 43200
    fm.db.serverOffset = math.floor(diff / 900 + 0.5) * 900
end

-- 2 pm server time of the day of time t, nil while the offset is not known
function ex.StartOf(t)
    local offset = fm.db.serverOffset
    if not (offset and t) then return nil end
    return math.floor((t + offset) / 86400) * 86400 - offset + 14 * 3600
end

-- Does the tournament run in this zone at time t, or in the `secs` after it? It is two hours long, on Sundays in Stranglethorn Vale.
function ex.Running(map, t, secs)
    local start = map == ex.MAP and ex.StartOf(t)
    if not start or math.floor((t + fm.db.serverOffset) / 86400) % 7 ~= 3 then return false end -- 1 January 1970 was a Thursday
    return t + (secs or 0) >= start and t < start + 2 * 3600
end

-- when counting starts: 2 pm server time of the day, else the first tournament fish
function ex.Base(w) return ex.StartOf(w.first or w.time) or w.first end

-- seconds from the start to the 40th fish and to the hand-in, nil where not known
function ex.Spans(w)
    local base = ex.Base(w)
    if not base then return nil, nil end
    return w.at40 and math.max(0, w.at40 - base) or nil, w.wonAt and math.max(0, w.wonAt - base) or nil
end

local function Count(w, id, qty, t)
    if id == TASTY then
        w.fish = w.fish + qty
        w.first = w.first or t
        if w.fish >= NEEDED and not w.at40 then w.at40 = t end
    elseif id == MACE then
        w.mace = w.mace + qty
    else
        for _, r in ipairs(ex.RARE) do
            if r.fish == id then w.rares[id] = (w.rares[id] or 0) + qty end
        end
    end
end

local function Relevant(id)
    if id == TASTY or id == MACE then return true end
    for _, r in ipairs(ex.RARE) do if r.fish == id then return true end end
end

local function Caught(drops)
    if not fm.db.extravaganza then return end
    local t = time()
    for _, drop in ipairs(drops or {}) do
        if Relevant(drop.id) then Count(ex.Week(t), drop.id, drop.qty or 1, t) end
    end
end

fm.Listen("CATCH", Caught)
fm.Listen("CATCH_MORE", Caught)

fm.On("QUEST_TURNED_IN", function(questID)
    if not fm.db.extravaganza then return end
    if questID == WIN_QUEST then
        local w = ex.Week(time())
        w.wonAt, w.won = time(), true
        return
    end
    for _, r in ipairs(ex.RARE) do
        if r.quest == questID and not fm.db.extraDone[r.fish] then -- only the first hand-in counts: more of the same reward bring nothing
            fm.db.extraDone[r.fish] = true
            ex.Bought(r.reward, 1)
        end
    end
end)

-- The rewards of an event (w.bought = { [item] = amount }): what the winners' coin was spent on (a purchase that costs the
-- Extravagant Extravaganza Coin) and what a rare fish was first handed in for. Noted for the latest event within a week,
-- else for today.
local COIN = 274026

function ex.Bought(item, qty)
    local now = time()
    local w
    for _, week in ipairs(ex.Weeks()) do
        if (week.fish > 0 or week.won) and now - (week.time or 0) < 7 * 86400 then w = week break end
    end
    w = w or ex.Week(now)
    w.bought = w.bought or {}
    w.bought[item] = (w.bought[item] or 0) + (qty or 1)
end

-- the shop slot `index` of the open merchant, bought `qty` times (hooked below)
function ex.Purchase(index, qty)
    if not (GetMerchantItemCostInfo and GetMerchantItemCostItem and GetMerchantItemLink) then return end
    for i = 1, GetMerchantItemCostInfo(index) or 0 do
        local _, _, link = GetMerchantItemCostItem(index, i)
        if fm.LinkID(link) == COIN or (link and link:find("Extravaganza Coin", 1, true)) then
            local item = fm.LinkID(GetMerchantItemLink(index))
            if item then ex.Bought(item, qty or 1) end
            return
        end
    end
end

if hooksecurefunc then pcall(hooksecurefunc, "BuyMerchantItem", function(index, qty) ex.Purchase(index, qty) end) end

-- Everything the rare fish rows need: { { fish, reward, caught, done } ... }
function ex.Rares()
    local out = {}
    for i, r in ipairs(ex.RARE) do
        local caught = 0
        for _, w in pairs(fm.db.extravaganza or {}) do caught = caught + (w.rares[r.fish] or 0) end
        out[i] = { fish = r.fish, reward = r.reward, caught = caught, bag = fm.ItemCount(r.fish),
            done = (fm.db.extraDone and fm.db.extraDone[r.fish]) or fm.ItemCount(r.reward) > 0 }
    end
    return out
end

-- The tooltip of a rare fish with the one of its reward under it, both from one left edge; right of `owner`, moved left only
-- as far as the wider of the two needs to stay on the screen. Used by the window and the journal.
local rewardTip
function ex.ShowRareTip(owner, fish, reward)
    local tip = fm.Tooltip()
    tip:SetOwner(owner, "ANCHOR_NONE")
    tip:SetHyperlink("item:" .. fish)
    tip:Show()
    local width = tip:GetWidth()
    if reward then
        if not rewardTip then
            rewardTip = CreateFrame("GameTooltip", "PylosFishingRewardTooltip", fm.Root(), "GameTooltipTemplate")
            rewardTip:SetFrameStrata("TOOLTIP")
        end
        rewardTip:SetOwner(tip, "ANCHOR_NONE")
        rewardTip:SetHyperlink("item:" .. reward)
        rewardTip:ClearAllPoints()
        rewardTip:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 0, -2)
        rewardTip:Show()
        width = math.max(width, rewardTip:GetWidth())
    end
    local k = tip:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local room = UIParent:GetRight() - owner:GetRight() * owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    tip:ClearAllPoints()
    tip:SetPoint("TOPLEFT", owner, "TOPRIGHT", math.min(0, room - width * k) / k, 0)
end

function ex.HideRareTip()
    fm.HideTooltip()
    if rewardTip then rewardTip:Hide() end
end

fm.OnLogin(ex.MeasureOffset)
