local resource,path=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/rain_weather_reference.lua')
local J,R=GSA.codec,GSA.rain_weather_reference
local f=assert(io.open(path,'rb'))
local d=J.decode(f:read('*a'));f:close()
assert(d.suite=='hist-08-rain-weather/0.1.0')
assert(d.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#d.acceptance==4 and #d.manual_weather==5)
for _,case in ipairs(d.acceptance) do
    local accepted,wet,intensity=R.start(case.before_s)
    assert(accepted==case.accepted_s and wet and intensity==d.forced_intensity,case.id)
end
for _,case in ipairs(d.manual_weather) do
    local locked,wet,intensity=R.manual(case.mission,case.active,case.now_s,case.expiry_s,
        case.was_raining,case.old_intensity)
    assert(locked==case.locked and wet==case.raining and intensity==case.intensity,case.id)
end
assert(R.start(-1)==nil and R.start(math.huge)==nil)
assert(R.manual('HIST-08',true,math.huge,0,true,.8)==nil)
local handler,chat=nil,{}
local alice,bob,vehicle={kind='player'},{kind='player'},{kind='vehicle'}
function addCommandHandler(n,h) assert(n=='gsarainpractice');handler=h end
function isElement(e) return e==alice or e==bob or e==vehicle end
function getElementType(e) return e.kind end
function outputChatBox(line,owner) assert(#line<256);chat[#chat+1]={line,owner} end
function getTime() error('practice cannot read live time') end
function setWeather() error('practice cannot write world weather') end
function getPlayerAccount() error('practice cannot read an account') end
function setAccountData() error('practice cannot write an account') end
dofile(resource..'/server/rain_practice.lua')
local function run(who,n,want,...)
    local i=#chat+1
    handler(who,'gsarainpractice',...)
    assert(#chat==i-1+n)
    if n>0 then
        assert(chat[i][1]:find(want,1,true),chat[i][1])
        for j=i,#chat do assert(chat[j][2]==who) end
    end
end
run(alice,2,'wait 0 s. Start one second later and wait 23 h 59 min 59 s','weather','start')
run(bob,2,'04:30 exactly: still active. The manual switch is locked','weather','edge')
run(alice,2,'04:30:01: expired.','weather','expired')
run(bob,1,'Use /gsarainpractice weather','weather','edge','extra')
run(vehicle,0,'','weather','edge')
print('GSA_MTA_RAIN_WEATHER_REFERENCE_PRACTICE_PASS 9')
