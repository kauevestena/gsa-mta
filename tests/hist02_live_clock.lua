local resource = assert(arg[1])
for _, module in ipairs({'codec', 'science', 'platform', 'camera', 'quality', 'facades', 'progression',
    'story_images', 'story_survey', 'story_bundle', 'story_photo_custody', 'drainage', 'drainage_story_custody', 'sidewalk', 'signs',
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
local calm = {account={[from_key]=completed()}, pos={0,0,0}, vx=0}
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
    if a.false_ack then return true end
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
local Session, Calendar = GSA.drainage_calendar_session, GSA.drainage_calendar
local seed_timed = Session.seed
-- Exercise already saved forecast-only assignments before new timed acceptances.
Session.seed = function() return Calendar.new(22, 0, minute_ms) end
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
rejected.account.refuse=false
rejected.account.false_ack=true
assert(Story.start(rejected,'ordinary','HIST-02')=='save_failed' and not rejected.account[key])
rejected.account.false_ack=false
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

Session.seed=seed_timed
local timed = {account={[from_key]=completed()}, pos={0,0,0}, vx=0.1}
local old_photos = {account={[from_key]=completed(), [key]=old}, pos={0,0,0}, vx=0}
local bad_clock = {account={[from_key]=completed()}}
minute_ms=0
assert(Story.start(bad_clock,'ordinary','HIST-02')=='save_failed' and not bad_clock.account[key])
minute_ms=1000
elapsed=800000
assert(Story.start(timed,'ordinary','HIST-02')=='started')
assert(clock(timed).version==2 and Session.wet(timed)==false)
function getElementVelocity(p) return p.vx,0,0 end
function getElementDimension(_) return 0 end
function getElementInterior(_) return 0 end
function isPedDead(_) return false end
function getPedOccupiedVehicle(_) return false end
-- Lua 5.1 native runtime and 5.4 CI use the same stub coordinates.
function getElementPosition(p) return p.pos[1],p.pos[2],p.pos[3] end
dofile(resource .. '/server/drainage.lua')
local survey_key='gsa.story.hist02.survey.v1'
local function survey(p) return J.decode(assert(p.account[survey_key])) end
commands.gsadrainsite(timed)
assert(survey(timed).weather_model=='calendar-v1')
timed.pos={-2,0,0}
for i=1,3 do
    commands.gsadraincapture(timed)
    assert(survey(timed).exposures[i].wet_at_capture==false)
end
assert(messages[#messages].msg:find('view saved',1,true))
elapsed=979999
assert(Session.wet(timed)==false)
elapsed=980000
timed.account.refuse=true
local previous = timed.account[survey_key]
commands.gsadraincapture(timed)
assert(timed.account[survey_key]==previous and messages[#messages].msg:find('could not be verified',1,true))
timed.account.refuse=false
timed.account.false_ack=true
local clock_prior=timed.account[key]
commands.gsadraincapture(timed)
assert(timed.account[survey_key]==previous and timed.account[key]==clock_prior and messages[#messages].msg:find('could not be verified',1,true))
timed.account.false_ack=false
commands.gsadraincapture(timed)
assert(survey(timed).exposures[4].wet_at_capture==true and clock(timed).rain_started_online_ms==180000)
assert(messages[#messages].msg:find('Rain blurred',1,true))
local expected=clock(timed)
local changed=assert(Calendar.sample(expected, 0, 1))
changed.rain_started_online_ms=180001
assert(not Story.storeDrainageCalendar(timed.account,expected,changed))
local downgrade=assert(Calendar.sample(expected,0,1))
downgrade.version,downgrade.rain_started_online_ms=1,nil
assert(not Story.storeDrainageCalendar(timed.account,expected,downgrade))
fire('onPlayerLogout',timed)
elapsed=2000000
fire('onPlayerLogin',timed)
assert(Session.wet(timed)==true and clock(timed).elapsed.real_online_ms==180000)
commands.gsadrainexposure(timed,nil,'short')
commands.gsadraincapture(timed)
assert(survey(timed).exposures[5].wet_at_capture==true
    and survey(timed).exposures[5].exposure=='short' and messages[#messages].msg:find('view saved',1,true))
forecast(timed)
assert(messages[#messages].msg:find('Rain counts',1,true) and not messages[#messages].msg:find('uses photos',1,true))
previous=timed.account[survey_key]
elapsed=1999999
commands.gsadraincapture(timed)
assert(timed.account[survey_key]==previous and messages[#messages].msg:find('could not be verified',1,true))
commands.gsadrainsite(old_photos)
old_photos.pos={-2,0,0}
commands.gsadraincapture(old_photos)
commands.gsadraincapture(old_photos)
assert(messages[#messages].msg:find('Rain is starting',1,true))
commands.gsadraincapture(old_photos)
assert(survey(old_photos).weather_model==nil and survey(old_photos).exposures[3].wet_at_capture==nil)
assert(not clock(old_photos))
commands.gsadrainsite(calm)
assert(survey(calm).weather_model==nil and not clock(calm))
do
    local prior=timed.account[key]
    local previous=P.restore(prior)
    local next_clock=assert(Calendar.sample(previous.drainage_calendar,0,1))
    local newer=P.restore(prior); newer.state='completed'
    local replacement=J.encode(newer)
    local read=getAccountData
    local reads=0
    getAccountData=function(account,name)
        if account==timed.account and name==key then
            reads=reads+1
            if reads==2 then account[name]=replacement end
        end
        return read(account,name)
    end
    local before=writes
    assert(not Story.storeDrainageCalendar(timed.account,previous.drainage_calendar,next_clock)
        and timed.account[key]==replacement and writes==before)
    getAccountData=read
    timed.account[key]=prior
end
local active_timed=P.restore(timed.account[key])
local old_timed=active_timed.drainage_calendar
active_timed.state='completed'
timed.account[key]=J.encode(active_timed)
assert(not Story.storeDrainageCalendar(timed.account,old_timed,assert(Calendar.sample(old_timed,0,1))))
print('GSA_MTA_HIST02_TIMED_CAPTURE_COMMAND_PASS')

print('GSA_MTA_HIST02_CLOCK_COMMIT_PASS 3')
