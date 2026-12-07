-- Terms of the Russian client for the manual translations in src/Lang/ru/UI.lua, checked by
-- tools/ci/ru-translation.lua. Each rule: a word start that UI.lua must not use (lower case,
-- matched at the start of a word), the game's term, and optional exceptions (Lua patterns on the
-- lower-case text: game names that contain the word).
-- The game's terms are taken from the generated texts (src/Lang/ru/StatDescriptions, Gems.lua,
-- Skills.lua): e.g. "враг" about 3300 times there, "противник" about 60.
return {
	{ avoid = "противник", use = "враг" },
	{ avoid = "миньон", use = "приспешник" },
	{ avoid = "спектр", use = "призрак (Spectre)" },
	{ avoid = "питомец", use = "компаньон (Companion)" },
	{ avoid = "питомц", use = "компаньон (Companion)" },
	{ avoid = "скилл", use = "умение" },
	{ avoid = "навык", use = "умение" },
	{ avoid = "пассивк", use = "пассивное умение" },
	{ avoid = "гем", use = "камень" },
	{ avoid = "заклинани", use = "чары (Spell)" },
	{ avoid = "анойнт", use = "помазание (Anoint)" },
	{ avoid = "аноинт", use = "помазание (Anoint)" },
	{ avoid = "энчант", use = "зачарование (Enchant)" },
	{ avoid = "коррапт", use = "осквернение (Corrupted)" },
	{ avoid = "корруп", use = "осквернение (Corrupted)" },
	{ avoid = "колб", use = "флакон (Flask)" },
	{ avoid = "хп", use = "здоровье (Life)" },
	{ avoid = "дпс", use = "DPS" },
	-- No rule for "жизнь": the stat Life is "здоровье", but game names have "жизнь" too
	-- ("флакон жизни", "Жизнеотвод", "Вечная жизнь"). A rule can list such names in except:
	-- { avoid = "...", use = "...", except = { "вечн[^%s]* жизн" } }
}
