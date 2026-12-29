-- rtv asks for a map vote, nominate <map> puts a map in it. With ! or / in front too.
local STAY = "Keep playing"
local wants, nominated, options = {}, {}, {}
local cancelVote, coming, change = nil, nil, nil -- a vote that runs; the map that won, until it opens

-- Source Maps, if it is on, has maps too, and builds them itself.
local function Maps()
    local all, more = GetMaps(), CallNative("source-maps.list") or ""
    for map in string.gmatch(more, "[^\n]+") do
        if not table.find(all, map) then
            table.insert(all, map)
        end
    end
    return all
end
local function Current()
    return GetShared("map.name") or GetMap()
end
local function Open(map)
    if table.find(GetMaps(), map) then
        return OpenMap(map)
    end
    return CallNative("source-maps.load", map) ~= nil
end

local function Count(t)
    local n = 0
    for _ in t do
        n += 1
    end
    return n
end
local function Shuffled(list)
    for i = #list, 2, -1 do
        local j = math.random(i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

local function Chosen(winner)
    cancelVote = nil
    wants = {}
    local map = options[winner]
    if not map or map == STAY then
        PrintToAll("Map stays")
        return
    end
    coming = map
    nominated = {}
    PrintToAll("Next map: " .. map)
    change = After(4, function()
        coming = nil
        if not Open(map) then
            PrintToAll("Could not open " .. map)
        end
    end)
end

local function Vote()
    options = {}
    for _, map in nominated do
        if not table.find(options, map) and #options < 6 then
            table.insert(options, map)
        end
    end
    for _, map in Shuffled(Maps()) do
        if #options < (GetSetting("MapsInVote") or 5) and map ~= Current() and not table.find(options, map) then
            table.insert(options, map)
        end
    end
    if #options == 0 then
        PrintToAll("No maps to vote for")
        return
    end
    table.insert(options, STAY)
    cancelVote = StartVote("Next map", options, GetSetting("VoteSeconds") or 20, Chosen)
end

local function Busy(player)
    if cancelVote then
        player:Print("Vote in progress")
    elseif coming then
        player:Print("Map is changing")
    end
    return cancelVote ~= nil or coming ~= nil
end

local function Rtv(player)
    if Busy(player) then
        return
    end
    wants[player.id] = true
    local have, need = Count(wants), (#GetPlayers() + 1) // 2
    if have >= need then
        Vote()
    else
        PrintToAll(`{player.name} wants a map vote ({have}/{need})`)
    end
end
AddCommand("rtv", Rtv, "Vote for a new map")

local function Nominate(player, map)
    if map == Current() then
        player:Print("Already playing " .. map)
        return
    end
    nominated[player.id] = map
    PrintToAll(`{player.name} nominated {map}`)
end

local function Pick(player, args)
    if Busy(player) then
        return
    end
    local found, want = {}, string.lower(args)
    for _, map in Maps() do
        if string.lower(map) == want then
            found = { map }
            break
        end
        if string.find(string.lower(map), want, 1, true) then
            table.insert(found, map)
        end
    end
    if #found == 0 then
        player:Print("No map called " .. args)
    elseif args ~= "" and #found == 1 then
        Nominate(player, found[1])
    else
        player:ShowMenu("Nominate", found, function(choice)
            if choice then
                Nominate(player, found[choice])
            end
        end)
    end
end
AddCommand("nominate", Pick, "nominate [map]")

-- The same words without anything in front.
On("player_say", function(e)
    local word, args = string.match(Trim(e.text), "^(%a+)%s*(.*)$")
    word = string.lower(word or "")
    if not e.player then
        return
    elseif word == "rtv" and args == "" then
        Rtv(e.player)
    elseif word == "nominate" then
        Pick(e.player, args)
    end
end)

OnForward("source-maps.changed", function()
    local maps = Maps()
    local gone = coming ~= nil and not table.find(maps, coming)
    for id, map in nominated do
        if not table.find(maps, map) then
            nominated[id] = nil
        end
    end
    if cancelVote then
        for _, map in options do
            gone = gone or map ~= STAY and not table.find(maps, map)
        end
    end
    if gone then
        if cancelVote then
            cancelVote()
        end
        Cancel(change)
        cancelVote, coming, wants = nil, nil, {}
        PrintToAll("Vote cancelled")
    end
end)
On("player_disconnect", function(e)
    if e.player then
        wants[e.player.id] = nil
        nominated[e.player.id] = nil
    end
end)
