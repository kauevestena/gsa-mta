local root=assert(arg[1])
for _,name in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','drainage'}) do
    dofile(root..'/core/'..name..'.lua')
end
local J=GSA.codec
local actor={x=100,y=200,z=10,dimension=2,account={['gsa.story.hist02.survey.v1']='unchanged story'}}
local visitor={x=100,y=200,z=10,dimension=2,account={}}
local key='gsa.practice.city_drainage.east_7.v1'
local handlers,notes={},{}
local deny=false
function addCommandHandler(n,f) handlers[n]=f end
function outputChatBox(s,p) notes[#notes+1]={s,p} end
function isElement(p) return type(p)=='table' end
function getElementType(p) return p.type or 'player' end
function isPedDead(p) return p.dead or false end
function isPedOnGround(p) return not p.airborne end
function getPedOccupiedVehicle(p) return p.seated or false end
function getElementDimension(p) return p.dimension end
function getElementInterior(p) return p.interior or 0 end
function getElementPosition(p) return p.x,p.y,p.z end
function getElementVelocity(p) return 0,0,0 end
function getPlayerAccount(p) return p.account end
function isGuestAccount(a) return a.guest or false end
function getAccountData(a,k) return a[k] or false end
function setAccountData(a,k,v)
    assert(k==key or k=='gsa.practice.city_drainage.west_8.v1' or k=='gsa.practice.city_drainage.east_21.v1')
    if deny then return false end
    a[k]=v
    return true
end
function hash(_,bytes)
    local h=0
    for i=1,#bytes do h=(h*131+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',h),8)
end
dofile(root..'/server/drainage_commission_practice.lua')
local function issue(p,seed,verb,phrase,confirm)
    local before=#notes
    handlers.gsacitydrainpractice(p,'gsacitydrainpractice',seed,verb,confirm)
    for i=before+1,#notes do
        assert(notes[i][2]==p,'Wrong recipient')
        if notes[i][1]:find(phrase,1,true) then return end
    end
    error(phrase)
end
local function e(verb,phrase,confirm) issue(actor,'7',verb,phrase,confirm) end
local function position(i,side) actor.x=100+(i-1)*15+(side or 0) end
e('start','Practice route set.')
e('review','Offload first.')
position(10,-2); e('capture','not assigned')
actor.dimension=3
position(7,-2); e('capture','on foot')
actor.dimension=2
for _,i in ipairs({7,9,11,12}) do
    position(i,-2); e('capture','west view saved')
    if i~=12 then position(i,2); e('capture','east view saved') end
end
actor.x=100
e('redact','Field batch redacted')
e('offload','Protected copy verified.')
e('review','Every assigned drain')
position(12,2); e('capture','east view saved')
actor.x=100
e('redact','Field batch redacted')
e('review','Every assigned drain')
local old=actor.account[key]
deny=true; e('offload','Offload not verified'); deny=false
assert(old==actor.account[key])
actor.seated=true; e('offload','field desk on foot'); actor.seated=false
e('offload','Protected copy verified.')
e('review','absolute 3D RMSE')
e('review','No campaign credit')
local final=actor.account[key]
e('offload','already protected')
assert(final==actor.account[key])
issue(visitor,'7','review','Set this practice')
local tampered=J.decode(final)
tampered.sha256=string.rep('0',64)
actor.account[key]=J.encode(tampered)
e('review','could not be verified')
actor.account[key]=final
e('cancel','cancel confirm')
assert(final==actor.account[key])
issue(actor,'8','start','Practice route set.')
assert(final==actor.account[key])
e('cancel','Selected practice cleared','confirm')
assert(not actor.account[key] and actor.account['gsa.practice.city_drainage.west_8.v1'])
issue(actor,'21','start','all 6 assigned drains')
issue(actor,'21','status','0/6 drains')
for i=7,12 do
    position(i,-2); issue(actor,'21','capture','west view saved')
    position(i,2); issue(actor,'21','capture','east view saved')
end
actor.x=100
issue(actor,'21','status','6/6 drains')
issue(actor,'21','redact','Field batch redacted')
issue(actor,'21','offload','Protected copy verified.')
issue(actor,'21','review','6 drains, absolute 3D RMSE')
assert(actor.account['gsa.story.hist02.survey.v1']=='unchanged story')
print('GSA_MTA_DRAINAGE_COMMISSION_PRACTICE_PASS')
