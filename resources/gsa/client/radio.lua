-- Local GSA vehicle music only. No stock-radio, network, or career changes.
-- Project-authored recordings are packaged locally; optional owner-supplied overrides remain separate.
local stations = {
    [0] = {key='radio.station.off', label='Rádio Desligado'},
    {key='radio.station.geodesia', label='Geodésia FM', path='audio/radio/geodesia.ogg', packaged='audio/radio/packaged/geodesia.ogg'},
    {key='radio.station.multicaminho', label='Rádio Multicaminho', path='audio/radio/multicaminho.ogg', packaged='audio/radio/packaged/multicaminho.ogg'},
    {key='radio.station.onda', label='Onda Portadora', path='audio/radio/onda.ogg', packaged='audio/radio/packaged/onda.ogg'}
}
local station, volume = 0, 45
local vehicle, sound

local function live(element)
    return element and isElement(element)
end

local function stop()
    local previous = sound
    sound = nil
    if live(previous) then stopSound(previous) end
end

local function update()
    if not live(vehicle) or station == 0 or volume == 0 then
        stop()
        return
    end
    if live(sound) then
        if not setSoundVolume(sound, volume/100) then stop() end
        return
    end
    local selected = stations[station]
    -- An explicitly supplied override takes priority. If present but
    -- invalid, stay silent rather than secretly substituting a recording.
    local path = selected.path
    if not fileExists(path) then
        path = selected.packaged
        if not fileExists(path) then return end
    end
    local started = playSound(path, true)
    if not live(started) then return end
    sound = started
    if not setSoundVolume(sound, volume/100) then stop() end
end

local function report()
    local status = 'silent'
    if station ~= 0 and volume ~= 0 then
        if not live(vehicle) then status = 'waiting for vehicle'
        elseif live(sound) then status = 'local track active'
        else status = 'local track unavailable; silent' end
    end
    outputChatBox(('GSA radio: %s | Music %d%% | %s'):format(stations[station].label, volume, status))
end

addCommandHandler('gsaradio', function(_, selection)
    if selection == nil then report(); return end
    local nextStation
    if selection == 'next' then nextStation = (station + 1) % 4
    elseif selection == 'prev' then nextStation = (station + 3) % 4
    elseif selection == 'off' then nextStation = 0
    elseif selection:match('^[0-3]$') then nextStation = tonumber(selection)
    else
        outputChatBox('Usage: /gsaradio [next|prev|off|0|1|2|3]')
        return
    end
    if nextStation ~= station then
        stop()
        station = nextStation
    end
    update()
    report()
end)

addCommandHandler('gsaradiovolume', function(_, value)
    if value == nil then report(); return end
    if not value:match('^%d%d?%d?$') or tonumber(value) > 100 then
        outputChatBox('Usage: /gsaradiovolume [0–100]')
        return
    end
    volume = tonumber(value)
    update()
    report()
end)

local function enter(newVehicle)
    if vehicle ~= newVehicle then stop() end
    vehicle = newVehicle
    update()
end

local function leave()
    vehicle = nil
    stop()
end

addEventHandler('onClientResourceStart', resourceRoot, function()
    local occupied = getPedOccupiedVehicle(localPlayer)
    if occupied and not isPedDead(localPlayer) then enter(occupied) end
    outputChatBox('GSA vehicle music: /gsaradio [next|prev|off|0|1|2|3], /gsaradiovolume [0–100]')
end, false)
addEventHandler('onClientPlayerVehicleEnter', localPlayer, enter, false)
addEventHandler('onClientPlayerVehicleExit', localPlayer, leave, false)
addEventHandler('onClientPlayerWasted', localPlayer, leave, false)
addEventHandler('onClientElementDestroy', root, function()
    if source == vehicle then leave()
    elseif source == sound then sound = nil end
end)
addEventHandler('onClientResourceStop', resourceRoot, leave, false)
