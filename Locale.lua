-- Texts: the English text is the key. fm.L(text) gives the text in the player's language; Locales\deDE.lua holds the
-- German ones. What is not translated shows in English. The language is the one of the game client (deDE: German).
local _, fm = ...

fm.translations = {} -- fm.translations.deDE = { ["English text"] = "Deutscher Text" }

local language = GetLocale and GetLocale() == "deDE" and "deDE" or "enUS"

function fm.Language() return language end

function fm.L(text)
    local list = fm.translations[language]
    return list and list[text] or text
end

-- a text with %s and %d places
function fm.LF(text, ...)
    return string.format(fm.L(text), ...)
end
