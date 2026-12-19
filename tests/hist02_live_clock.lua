local resource = assert(arg[1])
for _, module in ipairs({'codec', 'science', 'platform', 'camera', 'quality', 'facades', 'progression',
    'story_images', 'story_survey', 'story_bundle', 'drainage', 'sidewalk', 'signs',
    'optional_contract_clock', 'drainage_calendar'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end
local J, P = GSA.codec, GSA.progression
local from_key, key = 'gsa.story.hist01.v1', 'gsa.story.hist02.v1'
local function completed()
    return J.encode({schema_version=1, mission_id='HIST-01',variant='ordinary',state='completed'})
end
local user = {account={[from_key]=completed()}}
local legacy = {account={[from_key]=completed(),[key]=J.encode({
    schema_version=1,mission_id='HIST-02',variant='ordinary',state='active'})}}
local calm = {account={[from_key]=completed()}}
local rejected = {account={[from_key]=completed()}}
local guest = {account={guest=true}}
local players = {user,legacy,calm,rejected,guest}
local commands, events, messages = {}, {}, {}
local elapsed, writes, minute_ms = 1000, 0, 1000
local schedule
root, resourceRoot = {}, {}
function addCommandHandler(name, action) commands[name]=action end
function addEventHandler(name, attached, action) events[name]=action end
function isElement(p) return type(p)=='table' and p.account~=nil end
function getElementType(_) return 'player' end
function getPlayerAccount(p) return p.account end
function isGuestAccount(a) return a.guest==true end
function getAccountData(a,k) return a[k] or false end
function setAccountData(a,k,v)
    if a.refuse then return false end
    a[k]=v
    writes=writes+1
    return true
end
function outputChatBox(msg, p) messages[#messages+1]={msg=msg,player=p} end
function getElementsByType(name) assert(name=='player'); return players end
function getTime() return 22,0 end
function getMinuteDuration() return minute_ms end
function getTickCount() return elapsed end
function setWeather() error('Forecast should not change server weather') end
function setWeatherBlended() error('Forecast should not change server weather') end
function setTimer(action, period, repeats)
    assert(period==30000 and repeats==0)
    schedule=action
end
dofile(resource .. '/server/story.lua')
dofile(resource .. '/server/drainage_calendar.lua')
local Story = GSA.story
local forecast = assert(commands.gsadrainclock)
local function clock(user)
    return P.restore(user.account[key]).drainage_calendar
end
local function fire(ev, who)
    source=who
    assert(events[ev])()
    source=nil
end
local old = legacy.account[key]
assert(Story.start(user,'ordinary','HIST-02')=='started')
assert(clock(user).accepted_game_seconds == 79200 and clock(user).elapsed.real_online_ms==0)
assert(Story.start(calm,'calm','HIST-02')=='started' and not clock(calm))
rejected.account.refuse=true
assert(Story.start(rejected,'ordinary','HIST-02')=='save_failed' and not rejected.account[key])
forecast(false)
assert(#messages==0)
forecast(guest)
assert(#messages==1 and messages[1].player==guest)
forecast(legacy)
assert(messages[#messages].player==legacy and legacy.account[key]==old and not clock(legacy))
elapsed=181000
minute_ms=2400
forecast(user)
assert(clock(user).elapsed.real_online_ms==180000 and clock(user).elapsed.minute_ms==1000)
assert(messages[#messages-1].msg:find('now 01:00 (+1d); rain 01:00 (+1d); due 04:00 (+1d); expires 05:30 (+1d)',1,true))
assert(messages[#messages].msg:find('Reference only',1,true))
local before=writes
assert(Story.start(user,'ordinary','HIST-02')=='already_started' and writes==before)
elapsed=182000
fire('onPlayerLogout',user)
assert(clock(user).elapsed.real_online_ms==181000)
elapsed=700000
fire('onPlayerLogin',user)
assert(clock(user).elapsed.real_online_ms==181000)
elapsed=701000
schedule()
assert(clock(user).elapsed.real_online_ms==182000)
local expects=clock(user)
local proposed=GSA.drainage_calendar.sample(expects,0,1)
proposed.elapsed.minute_ms=2000
assert(not Story.storeDrainageCalendar(user.account,expects,proposed))
local save=P.restore(user.account[key])
save.state='completed'
user.account[key]=J.encode(save)
elapsed=702000
fire('onPlayerQuit',user)
assert(P.restore(user.account[key]).state=='completed' and clock(user).elapsed.real_online_ms==182000)
assert(legacy.account[key]==old and not rejected.account[key] and not clock(calm))
print('GSA_MTA_HIST02_FORECAST_SESSION_PASS')
