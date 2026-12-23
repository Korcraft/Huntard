-- Huntard: PetBeasts.lua
-- Which wild beasts teach each pet ability rank, for the Info button in the
-- pet ability reminder list (PetAbilities.lua). The game doesn't tell addons
-- this, so it's a built-in table.
--
-- SOURCE: Petopia Forever, https://www.wow-petopia.com/forever/abilities.php
-- (read 2026-11-30). Petopia says much of its Forever data was gathered in
-- the Beta and is still being updated. Only the abilities Huntard has a
-- family table for so far (Bear: Claw, Bite, Swipe, Dash); Growl comes from
-- the pet trainer.
--
-- Each entry: "Beast name|min level|max level|Zone"

local H = Huntard
H.PetBeasts = H.PetBeasts or {}

H.PetBeasts.DATA = {
	Claw = {
		[1] = {
			"Scorpid Worker|3|3|Durotar", "Scrawny Ursera|3|4|Zephras Isle", "Sarkoth|4|4|Durotar",
			"Ursera Scavenger|4|4|Zephras Isle", "Strigid Owl|5|6|Teldrassil", "Urs'anah|5|5|Zephras Isle",
			"Pygmy Surf Crawler|5|6|Durotar", "Ice Claw Bear|7|8|Dun Morogh", "Highlands Ursera|7|8|Zephras Isle",
			"Black Bear|7|7|Dun Morogh", "Swoop|7|9|Mulgore",
		},
		[2] = {
			"Strigid Hunter|8|9|Teldrassil", "Young Forest Bear|8|9|Elwynn Forest", "Windsong Crawler|8|9|Zephras Isle",
			"Encrusted Surf Crawler|9|10|Durotar", "Venomtail Scorpid|9|10|Durotar", "Matriarch Bristlefur|10|10|Elwynn Forest",
			"Shadowgale Ursera|10|11|Zephras Isle", "Ghostfang|10|10|Dun Morogh", "Death Flayer|11|11|Durotar",
			"Ferocious Grizzled Bear|11|12|Silverpine Forest", "Mangeclaw|11|11|Dun Morogh", "Thistle Bear|11|12|Darkshore",
			"Elmpaw|12|12|Elwynn Forest", "Tide Crawler|12|14|Darkshore", "Bjarn|12|12|Dun Morogh",
		},
		[3] = {
			"Black Bear Patriarch|16|17|Loch Modan", "Shorecrawler|17|18|Westfall", "Ghost Saber|19|20|Darkshore",
			"Clattering Crawler|19|20|Ashenvale", "Den Mother|19|19|Darkshore", "Ol' Sooty|20|20|Loch Modan",
			"Gray Bear|21|22|Hillsbrad Foothills", "Ashenvale Bear|21|22|Ashenvale",
			"Skittering Crustacean|22|23|Blackfathom Deeps (Dungeon)", "Snapping Crustacean|22|23|Blackfathom Deeps (Dungeon)",
		},
		[4] = {
			"Barbed Crustacean|25|26|Blackfathom Deeps (Dungeon)", "Elder Ashenvale Bear|25|26|Ashenvale",
			"Scorpashi Snapper|30|31|Desolace", "Scorpid Reaver|31|32|Thousand Needles",
		},
		[5] = {
			"Scorpashi Lasher|34|35|Desolace", "Vile Sting|35|35|Thousand Needles",
			"Chasm Crawler|36|37|The Drowned City (Dungeon)", "Low Plains Buzzard|37|38|Riverglades",
			"High Plains Buzzard|38|39|Riverglades", "Venomlash Scorpid|39|40|Uldaman (Dungeon)",
		},
		[6] = {
			"Scorpid Hunter|40|41|Tanaris", "Silt Crawler|40|41|Swamp of Sorrows", "Ironfur Bear|41|42|Feralas",
			"Monstrous Crawler|43|44|Swamp of Sorrows", "King Bangalash|43|43|Stranglethorn Vale", "Old Grizzlegut|43|43|Feralas",
		},
		[7] = {
			"Ironfur Patriarch|48|49|Feralas", "Angerclaw Mauler|49|50|Felwood", "Mongress|50|50|Felwood",
			"Ironbeak Hunter|50|51|Felwood", "Clack the Reaver|53|53|Blasted Lands", "Shardtooth Bear|53|54|Winterspring",
			"Winterspring Owl|54|56|Winterspring", "Deathlash Scorpid|54|55|Burning Steppes",
			"Diseased Grizzly|55|56|Western Plaguelands",
		},
		[8] = {
			"Ursius|56|56|Winterspring", "Elder Shardtooth|57|58|Winterspring", "Winterspring Screecher|57|59|Winterspring",
		},
	},
	Bite = {
		[1] = {
			"Juvenile Vuldren|1|1|Zephras Isle", "Ragged Scavenger|2|3|Tirisfal Glades", "Night Web Spider|3|4|Tirisfal Glades",
			"Night Web Matriarch|5|5|Tirisfal Glades", "Githyiss the Vile|5|5|Teldrassil", "Forest Spider|5|6|Elwynn Forest",
			"Prairie Wolf|5|6|Mulgore", "Snow Tracker Wolf|6|7|Dun Morogh", "Vuldren|6|6|Zephras Isle",
			"Prairie Stalker|7|8|Mulgore", "Mother Fang|7|7|Elwynn Forest", "Gray Forest Wolf|7|8|Elwynn Forest",
			"Webwood Venomfang|7|8|Teldrassil", "Winter Wolf|7|8|Dun Morogh", "Ukorsbane|8|8|Durotar",
			"Dreadmaw Crocolisk|9|11|Durotar",
		},
		[2] = {
			"Starving Winter Wolf|8|9|Dun Morogh", "Vulgara the Insatiable|8|8|Zephras Isle",
			"Vicious Night Web Spider|9|10|Tirisfal Glades", "Bloodtalon Matriarch|9|9|Durotar",
			"Prairie Wolf Alpha|9|10|Mulgore", "Prowler|9|10|Elwynn Forest", "Vuldren Alpha|10|10|Zephras Isle",
			"Forest Lurker|10|11|Loch Modan", "Worg|10|11|Silverpine Forest", "Giant Webwood Spider|10|11|Teldrassil",
			"Timber|10|10|Dun Morogh", "Coyote|10|11|Westfall", "Coyote Packleader|11|12|Westfall",
			"Lady Sathrah|12|12|Teldrassil", "Sri'Skulk|13|13|Tirisfal Glades", "Loch Crocolisk|14|15|Loch Modan",
			"Oasis Snapjaw|15|16|The Barrens", "Daggerfang|15|15|Loch Modan", "Tarantula|15|16|Redridge Mountains",
		},
		[3] = {
			"Bloodsnout Worg|16|17|Silverpine Forest", "Deepmoss Creeper|16|17|Stonetalon Mountains",
			"Wood Lurker|17|18|Loch Modan", "Greater Tarantula|19|20|Redridge Mountains", "Ghostpaw Runner|19|20|Ashenvale",
			"Deepmoss Webspinner|19|20|Stonetalon Mountains", "Shanda the Spinner|19|19|Loch Modan",
			"Strider Clutchmother|20|20|Darkshore", "Forest Moss Creeper|20|21|Hillsbrad Foothills",
			"Kresh|20|20|Wailing Caverns (Dungeon)", "Green Recluse|21|22|Duskwood", "Besseleth|21|21|Stonetalon Mountains",
			"Large Loch Crocolisk|22|22|Loch Modan", "Aku'mai Fisher|23|24|Blackfathom Deeps (Dungeon)",
			"Lupos|23|23|Duskwood", "Chatter|23|23|Redridge Mountains", "Creepthess|24|24|Hillsbrad Foothills",
		},
		[4] = {
			"Leech Widow|24|24|Wetlands", "Giant Moss Creeper|24|25|Hillsbrad Foothills", "Black Ravager|24|25|Duskwood",
			"Black Ravager Mastiff|25|26|Duskwood", "Giant Wetlands Crocolisk|25|26|Wetlands",
			"Ghamoo-ra|25|25|Blackfathom Deeps (Dungeon)", "Aku'mai Snapjaw|26|27|Blackfathom Deeps (Dungeon)",
			"Highland Tortoise|26|26|Wetlands", "Elder Moss Creeper|26|27|Hillsbrad Foothills", "Naraxis|27|27|Duskwood",
			"Highland Spider|27|28|Wetlands", "Ghostpaw Alpha|27|28|Ashenvale", "Wildthorn Lurker|28|29|Ashenvale",
			"Snapjaw|30|31|Hillsbrad Foothills", "Cranky Benj|32|32|Alterac Mountains",
		},
		[5] = {
			"Plains Creeper|32|33|Arathi Highlands", "Juvenile Paletusk|33|34|Riverglades",
			"Sparkleshell Snapper|34|35|Thousand Needles", "Drywallow Crocolisk|35|36|Dustwallow Marsh",
			"Darkfang Spider|35|36|Dustwallow Marsh", "Giant Plains Creeper|35|36|Arathi Highlands",
			"Crag Coyote|35|36|Badlands", "Darkfang Lurker|36|37|Dustwallow Marsh", "Plains Coyote|36|37|Riverglades",
			"Mudrock Tortoise|36|37|Dustwallow Marsh", "Drywallow Snapper|37|38|Dustwallow Marsh",
			"Sootfur|38|38|Riverglades", "Mottled Drywallow Crocolisk|38|39|Dustwallow Marsh",
			"Darkfang Creeper|38|39|Dustwallow Marsh", "Plains Prowler|39|40|Riverglades",
		},
		[6] = {
			"Barnabus|38|38|Badlands", "Ripscale|39|39|Dustwallow Marsh", "Drywallow Daggermaw|40|41|Dustwallow Marsh",
			"Longtooth Runner|40|41|Feralas", "Deathstrike Tarantula|40|41|Swamp of Sorrows",
			"Sawtooth Snapper|41|42|Swamp of Sorrows", "Mudrock Snapjaw|41|42|Dustwallow Marsh", "Snarler|42|42|Feralas",
			"Old Cliff Jumper|42|42|The Hinterlands", "Krek the Noxious|42|42|Riverglades", "Ghostmaw|42|42|Riverglades",
			"Deadmire|45|45|Dustwallow Marsh", "Timberweb Recluse|47|48|Azshara", "Felpaw Wolf|47|48|Felwood",
			"Death Howl|49|49|Felwood",
		},
		[7] = {
			"Rekk'tilac|48|48|Searing Gorge", "Saltwater Snapjaw|49|50|The Hinterlands",
			"Cave Creeper|50|52|Blackrock Depths (Dungeon)", "Vilebranch Raiding Wolf|50|51|The Hinterlands",
			"Sewer Beast|50|50|Stormwind City", "Felpaw Ravager|51|52|Felwood", "Ironback|51|51|The Hinterlands",
			"Uhk'loc|52|52|Un'Goro Crater", "Diseased Wolf|53|54|Western Plaguelands",
			"Plague Lurker|54|55|Western Plaguelands",
		},
		[8] = {
			"Bloodaxe Worg|56|57|Blackrock Spire (Dungeon)", "Ghostfang Alpha|56|57|Mount Hyjal",
			"Old Rusthowl|57|58|Mount Hyjal", "Giant Moonstrider|60|60|Moonglade",
		},
	},
	Swipe = {
		[1] = { "Giant Grizzled Bear|12|13|Silverpine Forest", "Mystmane|13|13|Zephras Isle", "Grizzled Black Bear|13|14|Loch Modan" },
		[2] = { "Maddened Rotclaw|25|26|Wetlands", "Elder Gray Bear|25|26|Hillsbrad Foothills" },
		[3] = { "Ironfur Bear|41|42|Feralas", "Grizzled Ironfur Bear|44|45|Feralas" },
		[4] = { "Angerclaw Mauler|49|50|Felwood", "Hyjal Bear|55|56|Mount Hyjal", "Tainted Hyjal Bear|56|57|Mount Hyjal" },
		[5] = { "Ursius|56|56|Winterspring", "Head Scratcher|60|60|Mount Hyjal" },
	},
	Dash = {
		[1] = {
			"Sandstrider|30|31|Desolace", "Kurzen War Tiger|32|33|Stranglethorn Vale", "Stranglethorn Tiger|32|33|Stranglethorn Vale",
			"Bonepaw Hyena|33|35|Desolace", "Scarlet Tracking Hound|33|34|Scarlet Monastery (Dungeon)",
			"Spot|35|35|Dustwallow Marsh", "Crag Coyote|35|36|Badlands", "Swamp Jaguar|36|37|Swamp of Sorrows",
			"Broken Tooth|37|37|Badlands", "Sin'Dall|37|37|Stranglethorn Vale", "Feral Crag Coyote|37|38|Badlands",
			"Magram Bonepaw|37|38|Desolace", "Elder Crag Coyote|39|40|Badlands", "Crazed Sandstrider|39|40|Desolace",
		},
		[2] = {
			"Longtooth Runner|40|41|Feralas", "Ridge Stalker Patriarch|40|41|Badlands", "Bhag'thera|40|40|Stranglethorn Vale",
			"Ombassa|41|41|Riverglades", "Starving Blisterpaw|41|42|Tanaris", "Old Cliff Jumper|42|42|The Hinterlands",
			"Elder Shadowmaw Panther|42|43|Stranglethorn Vale", "Rabid Crag Coyote|42|43|Badlands",
			"Murderous Blisterpaw|43|43|Tanaris", "Blisterpaw Hyena|44|45|Tanaris", "Rabid Blisterpaw|47|48|Tanaris",
			"Silvermane Stalker|47|48|The Hinterlands", "Nightsaber Guardian|57|59|Mount Hyjal",
		},
		[3] = {
			"Grunter|50|50|Blasted Lands", "Vilebranch Raiding Wolf|50|51|The Hinterlands", "Ravage|51|51|Blasted Lands",
			"Scarshield Worg|53|54|Blackrock Spire (Dungeon)", "Blackrock Worg|54|55|Burning Steppes",
			"Bloodaxe Worg|56|57|Blackrock Spire (Dungeon)", "Rak'Shiri|57|57|Winterspring",
			"Frostsaber Huntress|58|59|Winterspring", "Frostsaber Stalker|59|60|Winterspring",
			"Zulian Panther|60|60|Zul'Gurub (Raid)",
		},
	},
}

-- Rare and elite beasts, by name. Petopia Forever marks these in the level
-- text ("43 Rare", "56 Elite", "57-58 Rare Elite"); read 2026-12-23 (the
-- player's ask: rares were offered with no warning that they may not be up).
-- Rares spawn rarely and may be dead or camped; elites are much tougher to
-- tame. Names not in DATA (other ranks/abilities) are harmless.
H.PetBeasts.RARE = {}
for _, name in ipairs({
	-- Bite
	"Timber", "Sri'Skulk", "Kackle", "Shanda the Spinner", "Strider Clutchmother", "Large Loch Crocolisk",
	"Lupos", "Chatter", "Creepthess", "Leech Widow", "Naraxis", "Cranky Benj", "Barnabus", "Ripscale",
	"Snarler", "Old Cliff Jumper", "Death Howl", "Rekk'tilac", "Sewer Beast", "Ironback", "Uhk'loc",
	"Old Rusthowl",
	-- Claw
	"Ghostfang", "Matriarch Bristlefur", "Death Flayer", "Bjarn", "Vile Sting", "Old Grizzlegut",
	"Mongress", "Clack the Reaver",
	-- Swipe
	"Mystmane",
	-- Dash
	"Broken Tooth", "Murderous Blisterpaw", "Grunter", "Ravage", "Rak'Shiri",
}) do H.PetBeasts.RARE[name] = true end

H.PetBeasts.ELITE = {}
for _, name in ipairs({
	"Strider Clutchmother", "Old Rusthowl", -- rare elites
	"Mother Fang", "Ukorsbane", "Vulgara the Insatiable", "Kresh", "Besseleth", "Aku'mai Fisher",
	"Ghamoo-ra", "Aku'mai Snapjaw", "Krek the Noxious", "Vilebranch Raiding Wolf",
	"Elmpaw", "Ol' Sooty", "Skittering Crustacean", "Snapping Crustacean", "Barbed Crustacean",
	"Chasm Crawler", "Venomlash Scorpid", "King Bangalash", "Ursius", "Head Scratcher",
	"Scarlet Tracking Hound", "Bhag'thera", "Ombassa", "Zulian Panther",
}) do H.PetBeasts.ELITE[name] = true end

-- " [Rare]", " [Rare Elite]", " [Elite]" (coloured) or "", for display.
function H.PetBeasts.Tag(name)
	local rare, elite = H.PetBeasts.RARE[name], H.PetBeasts.ELITE[name]
	if rare and elite then return " |cffc0c0ff[Rare Elite]|r" end
	if rare then return " |cffc0c0ff[Rare]|r" end
	if elite then return " |cffffa040[Elite]|r" end
	return ""
end

-- The highest rank of `ability`, up to `maxRank`, that a beast at or below
-- `level` teaches: 0 if none can be tamed yet, nil if the ability has no data
-- here (then the caller doesn't cap it).
function H.PetBeasts.HighestTameable(ability, maxRank, level)
	local ranks = H.PetBeasts.DATA[ability]
	if not ranks then return nil end
	for rank = maxRank, 1, -1 do
		for _, entry in ipairs(ranks[rank] or {}) do
			local minL = tonumber(entry:match("^.-|(%d+)|"))
			if minL and minL <= level then return rank end
		end
	end
	return 0
end

-- ---------------------------------------------------------------------------
-- Closest first
-- ---------------------------------------------------------------------------

local zoneMaps -- zone name -> uiMapID, built once from the game's map tree

local function buildZoneMaps()
	zoneMaps = {}
	if not (C_Map and C_Map.GetMapChildrenInfo) then return end
	local ok, list = pcall(C_Map.GetMapChildrenInfo, 946, nil, true) -- 946 = the whole world
	if not ok or type(list) ~= "table" then
		ok, list = pcall(C_Map.GetMapChildrenInfo, 947, nil, true) -- Azeroth
	end
	if not ok or type(list) ~= "table" then return end
	for _, info in ipairs(list) do
		if info.name and info.mapID and not zoneMaps[info.name] then zoneMaps[info.name] = info.mapID end
	end
end

-- continentID, x, y in world yards for a zone's centre (or the player).
local function worldPos(mapID, x, y)
	if not (mapID and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
	local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
	if not ok or not continent or not pos then return nil end
	local okXY, wx, wy = pcall(function() return pos:GetXY() end)
	if not okXY then return nil end
	return continent, wx, wy
end

local function playerWorldPos()
	local mapID = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	if not mapID then return nil end
	local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
	if not ok or not pos then return nil end
	local x, y = pos:GetXY()
	return worldPos(mapID, x, y)
end

-- Where you are now, for the sort below.
local function here()
	if not zoneMaps then buildZoneMaps() end
	local me = { level = UnitLevel("player"), zone = GetRealZoneText and GetRealZoneText() }
	me.continent, me.x, me.y = playerWorldPos()
	return me
end

-- One data entry as { name, min, max, zone, note, rare, elite, tag, sort }.
-- Sort key: can tame it (beast level <= yours) first; then common before
-- rare (a rare may not be up); then same zone, then same continent by
-- distance, then the rest; then level.
local function describe(entry, me)
	local name, minL, maxL, zone = entry:match("^(.-)|(%d+)|(%d+)|(.+)$")
	minL, maxL = tonumber(minL), tonumber(maxL)
	local plainZone = zone:gsub("%s*%(.-%)$", "")
	local r = { name = name, min = minL, max = maxL, zone = zone }
	local tameable = minL <= me.level
	local group, dist = 3, math.huge
	if plainZone == me.zone then
		group, dist = 0, 0
	elseif me.continent then
		local c, x, y = worldPos(zoneMaps[plainZone], 0.5, 0.5)
		if c and c == me.continent then
			group, dist = 1, math.sqrt((x - me.x) ^ 2 + (y - me.y) ^ 2)
		elseif c then
			group = 2
		end
	end
	if not tameable then r.note = "you need level " .. minL end
	r.rare, r.elite = H.PetBeasts.RARE[name] or false, H.PetBeasts.ELITE[name] or false
	r.tag = H.PetBeasts.Tag(name)
	r.sort = { tameable and 0 or 1, r.rare and 1 or 0, group, dist, minL }
	return r
end

local function closerFirst(a, b)
	for i = 1, 5 do
		if a.sort[i] ~= b.sort[i] then return a.sort[i] < b.sort[i] end
	end
	return a.name < b.name
end

-- The beasts that teach `ability` rank `rank`, closest and tameable first:
-- { name, min, max, zone, note }, at most `limit`.
function H.PetBeasts.Closest(ability, rank, limit)
	local list = H.PetBeasts.DATA[ability] and H.PetBeasts.DATA[ability][rank]
	if not list then return nil end
	local me = here()
	local results = {}
	for _, entry in ipairs(list) do results[#results + 1] = describe(entry, me) end
	table.sort(results, closerFirst)
	local out = {}
	for i = 1, math.min(limit or 3, #results) do out[i] = results[i] end
	return out, #results
end

-- ---------------------------------------------------------------------------
-- One tame, several ranks (the player's ask, 2026-12-23): a beast teaches
-- every ability it knows, so taming one that knows two of the ranks your
-- pets need covers both in one trip.
-- ---------------------------------------------------------------------------

-- `needs` is a list of { ability = "Claw", rank = 3 } (duplicates are fine).
-- Returns the beasts that teach two or more of them, each as Closest's
-- entries plus `teaches` = { "Claw 3", "Swipe 3" } and `covers` =
-- { ["Claw 3"] = true, ... }; tameable first, then most ranks, then
-- closest. All of them,
-- unless `limit` is given.
function H.PetBeasts.Shared(needs, limit)
	local byBeast, order = {}, {}
	local seen = {}
	for _, need in ipairs(needs or {}) do
		local label = need.ability .. " " .. need.rank
		local list = H.PetBeasts.DATA[need.ability] and H.PetBeasts.DATA[need.ability][need.rank]
		if list and not seen[label] then
			seen[label] = true
			for _, entry in ipairs(list) do
				-- The same beast is the same name in the same zone.
				local name, zone = entry:match("^(.-)|%d+|%d+|(.+)$")
				local id = name .. "|" .. zone
				if not byBeast[id] then
					byBeast[id] = { entry = entry, teaches = {}, covers = {} }
					order[#order + 1] = id
				end
				local b = byBeast[id]
				b.teaches[#b.teaches + 1] = label
				b.covers[label] = true
			end
		end
	end

	local me
	local results = {}
	for _, id in ipairs(order) do
		local b = byBeast[id]
		if #b.teaches >= 2 then
			me = me or here()
			local r = describe(b.entry, me)
			r.teaches, r.covers = b.teaches, b.covers
			results[#results + 1] = r
		end
	end
	-- Ones you can tame first, then the most ranks, then closest.
	table.sort(results, function(a, b)
		if a.sort[1] ~= b.sort[1] then return a.sort[1] < b.sort[1] end
		if #a.teaches ~= #b.teaches then return #a.teaches > #b.teaches end
		return closerFirst(a, b)
	end)
	if limit then
		for i = #results, limit + 1, -1 do results[i] = nil end
	end
	return results
end

-- One trip, several ranks (the player's ask, 2026-12-23): even when no single
-- beast teaches two of the ranks, one zone can hold different beasts that
-- teach them (Felwood for most of four ranks), and that zone is worth the
-- longer ride. Only beasts you can tame now count.
-- Returns zones covering two or more of `needs`: { zone, teaches = {labels},
-- covers = {label=true}, beasts = {label = {beast names, common first}},
-- rareOnly = {label=true when only rares there teach it}, sort }. Most ranks
-- from common beasts first (a rank only a rare teaches may not be there when
-- you arrive), then most ranks in all, then closest. Zones are compared as
-- listed (a dungeon counts as its own place, not as the zone it sits in).
function H.PetBeasts.Zones(needs, limit)
	local me = here()
	local byZone, order = {}, {}
	local seen = {}
	for _, need in ipairs(needs or {}) do
		local label = need.ability .. " " .. need.rank
		local list = H.PetBeasts.DATA[need.ability] and H.PetBeasts.DATA[need.ability][need.rank]
		if list and not seen[label] then
			seen[label] = true
			for _, entry in ipairs(list) do
				local r = describe(entry, me)
				if not r.note then -- tameable now
					local z = byZone[r.zone]
					if not z then
						z = { zone = r.zone, teaches = {}, covers = {}, beasts = {}, rareOnly = {}, sort = r.sort }
						byZone[r.zone] = z
						order[#order + 1] = r.zone
					end
					if not z.covers[label] then
						z.covers[label] = true
						z.teaches[#z.teaches + 1] = label
						z.beasts[label] = {}
						z.rareOnly[label] = true
					end
					if r.rare then
						table.insert(z.beasts[label], r.name)
					else
						table.insert(z.beasts[label], 1, r.name) -- common ones first
						z.rareOnly[label] = nil
					end
				end
			end
		end
	end

	local results = {}
	for _, zone in ipairs(order) do
		local z = byZone[zone]
		if #z.teaches >= 2 then
			z.reliable = #z.teaches
			for _ in pairs(z.rareOnly) do z.reliable = z.reliable - 1 end
			results[#results + 1] = z
		end
	end
	table.sort(results, function(a, b)
		if a.reliable ~= b.reliable then return a.reliable > b.reliable end
		if #a.teaches ~= #b.teaches then return #a.teaches > #b.teaches end
		for i = 3, 4 do -- same zone / continent, then distance
			if a.sort[i] ~= b.sort[i] then return a.sort[i] < b.sort[i] end
		end
		return a.zone < b.zone
	end)
	if limit then
		for i = #results, limit + 1, -1 do results[i] = nil end
	end
	return results
end
