local base, fixturePath = assert(arg[1]), assert(arg[2])
dofile(base..'/core/codec.lua')
local f = assert(io.open(fixturePath, 'rb'))
local fixture = assert(GSA.codec.decode(f:read('*a'))); f:close()
local sourceFile = assert(io.open(base..'/client/radio.lua','rb'))
local code = sourceFile:read('*a'); sourceFile:close()
assert(code:find(fixture.off_label.key,1,true))
for _, station in ipairs(fixture.stations) do assert(code:find(station.label.key,1,true)) end
local commands, events, messages = {}, {}, {}
root, localPlayer, resourceRoot = {}, {}, {}
local car = {alive=true}
local occupied, dead, assets = false, false, {}
local started, stopped, checks, active = 0,0,0,nil
local playbackFails, volumeFails = false,false
function addCommandHandler(name,fn) commands[name] = fn end
function addEventHandler(name,target,fn) events[name] = {target=target,fn=fn} end
function outputChatBox(line) messages[#messages+1]=line end
function isElement(element)
    assert(type(element)=='table', 'MTA isElement must only receive a candidate element')
    return element.alive==true
end
function getPedOccupiedVehicle(player) assert(player==localPlayer); return occupied end
function isPedDead(player) assert(player==localPlayer); return dead end
function fileExists(path)
    assert(path:match('^audio/radio/%a+%.ogg$') or path:match('^audio/radio/packaged/%a+%.ogg$'))
    checks=checks+1
    return assets[path] == true
end
function playSound(path,loop)
    assert(not active and assets[path] and loop)
    started=started+1
    if playbackFails then return false end
    active={alive=true,path=path}
    return active
end
function setSoundVolume(element,volume)
    assert(element==active and element.alive and volume>=0 and volume<=1)
    if volumeFails then return false end
    element.volume=volume
    return true
end
function stopSound(element)
    assert(element==active and element.alive)
    stopped=stopped+1
    element.alive=false
    active=nil
    return true
end
local function command(name,arg)
    assert(commands[name])(name,arg)
    return messages[#messages]
end
local function station(arg) return command('gsaradio',arg) end
local function volume(arg) return command('gsaradiovolume',arg) end
local function event(name,expectedTarget,...)
    local entry=assert(events[name])
    assert(entry.target==expectedTarget)
    entry.fn(...)
end
dofile(base..'/client/radio.lua')
event('onClientResourceStart',resourceRoot)
assert(station():find(fixture.off_label.text['pt-BR'],1,true))
assert(volume():find('45%',1,true))
assert(checks==0 and started==0)
for id,label in ipairs(fixture.stations) do
    assert(station('next'):find(label.label.text['pt-BR'],1,true))
end
assert(station('next'):find(fixture.off_label.text['pt-BR'],1,true))
assert(station('prev'):find(fixture.stations[3].label.text['pt-BR'],1,true))
assert(station('1'):find('waiting for vehicle',1,true) and checks==0)
occupied=car
event('onClientPlayerVehicleEnter',localPlayer,car,0)
assert(checks==2 and started==0 and station():find('unavailable',1,true))
local prefix='audio/radio/'
local packaged=prefix..'packaged/'
for _, name in ipairs({'geodesia','multicaminho','onda'}) do assets[packaged..name..'.ogg']=true end
assert(station('1'):find('active',1,true) and active.path==packaged..'geodesia.ogg')
station('2');assert(active.path==packaged..'multicaminho.ogg')
station('3');assert(active.path==packaged..'onda.ogg')
station('off');assert(not active)
for _, name in ipairs({'geodesia','multicaminho','onda'}) do assets[prefix..name..'.ogg']=true end

playbackFails=true
local attempts=started
assert(station('1'):find('unavailable',1,true) and not active and started==attempts+1)
playbackFails=false
assert(station('1'):find('active',1,true) and active.path==prefix..'geodesia.ogg' and active.volume==0.45)
local first=active
volume('75')
assert(active==first and first.volume==0.75)
for _, invalid in ipairs({'-1','101','NaN','1.5','inf','https://example.com/music.ogg'}) do
    assert(volume(invalid):find('Usage',1,true) and first.volume==0.75)
end
assert(station('https://example.com/music.ogg'):find('Usage',1,true) and active==first)
station('2')
assert(not first.alive and active.path==prefix..'multicaminho.ogg' and active.volume==0.75)
station('next')
assert(active.path==prefix..'onda.ogg')
volume('0')
assert(not active and volume():find('0%%') and station():find('Onda Portadora',1,true))
volume('100')
assert(active and active.volume==1)
station('off')
assert(not active)
station('1')
assert(active and active.volume==1)
occupied=false
event('onClientPlayerVehicleExit',localPlayer,car,0)
assert(not active and station():find('waiting for vehicle',1,true))
occupied=car
event('onClientPlayerVehicleEnter',localPlayer,car,0)
assert(active)
event('onClientPlayerWasted',localPlayer)
assert(not active)
event('onClientPlayerVehicleEnter',localPlayer,car,0)
assert(active)
source=car
event('onClientElementDestroy',root)
assert(not active)
event('onClientPlayerVehicleEnter',localPlayer,car,0)
assert(active)
volumeFails=true
volume('45')
assert(not active)
volumeFails=false
volume('45')
assert(active)
event('onClientResourceStop',resourceRoot)
assert(not active)
print('GSA_MTA_PACKAGED_RADIO_SELECTION_PASS 3')
print(('GSA_MTA_LOCAL_RADIO_PASS (%d mocked playback attempts, %d releases; no real audio)'):format(started,stopped))
