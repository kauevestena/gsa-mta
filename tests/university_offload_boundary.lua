local root = assert(arg[1])
for _, m in ipairs({'codec', 'science', 'camera', 'platform', 'quality', 'facades',
    'story_images', 'story_survey', 'story_bundle', 'sidewalk'}) do dofile(root..'/core/'..m..'.lua') end
local J = GSA.codec
local key = 'gsa.university.commission.loop_b_3.v1'
local handlers, chat = {}, {}
local policy, writes = 'normal', 0
local function person()
    return {x=20,y=40,z=2,account={['gsa.optional_sidewalk.loop_b_3.v1']='independent practice',
        ['gsa.story.hist03.survey.v1']='independent story', ['gsa.fleet.v1']='independent fleet'}}
end
local p, another = person(), person()
local guest = person()
guest.account.guest = true
local initial = J.encode(p.account)
-- Engine hash double: stable, content-sensitive markers; the native smoke
-- separately exercises MTA's real SHA-256 implementation.
function hash(algorithm, bytes)
    assert(algorithm=='sha256')
    local sum=0
    for i=1,#bytes do sum=(sum*131+bytes:byte(i)) % 2147483647 end
    return string.rep(string.format('%08x',sum),8)
end
function addCommandHandler(n,cb) handlers[n]=cb end
function isElement(e) return type(e)=='table' end
function getElementType(e) return e.type or 'player' end
function getPlayerAccount(e) return e.account end
function isGuestAccount(e) return e.guest or false end
function getAccountData(ac,k) return ac[k] or false end
function setAccountData(ac,k,v)
    assert(k == key)
    if policy == 'deny' then return false end
    if policy == 'pretend' then return true end
    ac[k]=v
    writes = writes+1
    return true
end
function outputChatBox(s,e)
    assert(#s < 256 and (e == p or e == another or e == guest))
    chat[#chat+1]={s,e}
end
function getElementPosition(e) return e.x,e.y,e.z end
function getElementDimension(e) return e.dimension or 0 end
function getElementInterior(e) return e.interior or 0 end
function isPedDead(e) return e.dead or false end
function getPedOccupiedVehicle(e) return e.vehicle or false end
function isPedOnGround(e) return not e.airborne end
function getElementVelocity() return 0,0,0 end

dofile(root..'/server/optional_sidewalk.lua')
dofile(root..'/server/university_commission.lua')
local function action(actor,verb,found,option)
    local before=#chat
    handlers.gsauniversity(actor,'gsauniversity',verb,option)
    if not found then assert(#chat==before); return end
    local success=false
    for n=before+1,#chat do
        assert(chat[n][2]==actor,'unexpected recipient')
        success=success or chat[n][1]:find(found,1,true)
    end
    assert(success, found)
end
local function snap() return J.decode(p.account[key]) end
local function desk() p.x,p.y,p.z=20,40,2 end
local function expose(i,pass,expect)
    p.x,p.y=18+i*25,40+2*(pass-1)
    action(p,'capture',expect or 'saved.')
end

action(false,'accept')
action({type='console'},'accept')
action(guest,'accept','Log in')
action(p,nil,'optional sidewalk commission')
assert(writes == 0)
action(p,'accept','Commission accepted')
local first=p.account[key]
action(p,'accept','already accepted')
action(p,'offload','No field exposures')
action(p,'review','Offload first')
action(another,'review','Accept this commission')
assert(p.account[key] == first and writes==1)
p.dimension=1
expose(5,1,'world where')
p.dimension=0
expose(6,1,'not assigned')
assert(p.account[key] == first)
expose(5,1,'/gsauniversity capture')
expose(5,2)
action(p,'offload','Field desk at the setup point')
action(p,'review','Field desk at the setup point')
assert(snap().protected==nil)
desk()
action(p,'offload','Protected copy verified')
local weak=snap().protected
action(p,'review','Redact the field batch')
action(p,'redact','Field copies redacted')
action(p,'review','Redact the field batch') -- live masks cannot change protected copy
assert(snap().protected==weak)
action(p,'offload','Protected copy verified')
local short=snap().protected
action(p,'review','all assigned segments')
for _,i in ipairs({7,8}) do expose(i,1);expose(i,2) end
expose(0,1)
expose(0,2)
desk()
action(p,'redact','Offload to change the protected batch')
action(p,'review','all assigned segments') -- complete field batch still ignored
local ready=p.account[key]
for _,failure in ipairs({'deny','pretend'}) do
    policy=failure
    action(p,'offload','not verified')
    assert(p.account[key]==ready and snap().protected==short)
    action(p,'review','all assigned segments')
end
policy='normal'
action(p,'offload','Offload is not Office approval')
local after=p.account[key]
action(p,'offload','already protected')
action(p,'review','relative RMSE 0.000 m')
action(p,'review','No payout or story credit')
assert(p.account[key]==after)
local previous=p
p={x=18,y=40,z=2,account=previous.account}
action(p,'status','Protected exposures: 8; field exposures: 8.')
action(p,'review','review passed')
assert(p.account[key]==after and another.account[key]==nil)
local corrupt=snap()
local corrupt_evidence=J.decode(corrupt.protected)
corrupt_evidence.exposures[1].position[2] = 2
corrupt.protected=J.encode(corrupt_evidence)
p.account[key]=J.encode(corrupt)
local bad=p.account[key]
action(p,'review','Could not verify')
assert(p.account[key]==bad)
corrupt.protected_sha=hash('sha256',corrupt.protected)
p.account[key]=J.encode(corrupt)
action(p,'review','Could not verify') -- even a valid checksum must match the collected prefix
p.account[key]=after
action(p,'cancel','cancel confirm')
assert(p.account[key]==after)
action(p,'cancel','Commission cleared','confirm')
p.account[key]=nil
assert(J.encode(p.account)==initial)
print('GSA_MTA_UNIVERSITY_PROTECTED_OFFLOAD_PASS field isolation, readback, rework, reload and no payout')
