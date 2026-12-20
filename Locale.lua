-- Texts: the English text is the key. fm.L(text) gives the text in the player's language; Locales\deDE.lua holds the
-- German ones. What is not translated shows in English. The language follows the game client (deDE: German) unless
-- the option "Language" says otherwise. Translate when a text is shown, not when the file loads: the saved choice is
-- only known after the files ran.
local _, fm = ...

fm.translations = {} -- fm.translations.deDE = { ["English text"] = "Deutscher Text" }

local cached

-- "enUS" or "deDE"
function fm.Language()
    if cached then return cached end
    local choice = fm.db and fm.db.language
    local code
    if choice == "de" then code = "deDE"
    elseif choice == "en" then code = "enUS"
    else code = (GetLocale and GetLocale() == "deDE") and "deDE" or "enUS" end
    if fm.db then cached = code end -- before the saved data is there the answer may change
    return code
end

function fm.ResetLanguage() cached = nil end

function fm.L(text)
    local list = fm.translations[fm.Language()]
    return list and list[text] or text
end

-- a text with %s and %d places
function fm.LF(text, ...)
    return string.format(fm.L(text), ...)
end
