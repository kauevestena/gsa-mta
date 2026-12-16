local root = assert(arg[1])
for _, m in ipairs({'codec', 'science', 'camera', 'platform', 'quality', 'facades',
    'story_images', 'story_survey', 'story_bundle', 'sidewalk', 'progression', 'drainage', 'signs'}) do dofile(root..'/core/'..m..'.lua') end
local J = GSA.codec
local key = 'gsa.university.commission.loop_b_3.v1'
local key7 = 'gsa.university.commission.loop_b_7.v1'
local handlers, chat = {}, {}
local policy, writes = 'normal', 0
local next_read_unverified
local function person()
    return {x=20,y=40,z=2,account={['gsa.optional_sidewalk.loop_b_3.v1']='independent practice',
        ['gsa.story.hist03.survey.v1']='independent story', ['gsa.fleet.v1']='independent fleet'}}
end
local p, another = person(), person()
local at7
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
function getAccountData(ac,k)
    if next_read_unverified==ac and k==key then next_read_unverified=nil; return false end
    return ac[k] or false
end
function setAccountData(ac,k,v)
    assert(k == key or k == key7)
    if policy == 'deny' then return false end
    if policy == 'pretend' then return true end
    ac[k]=v
    writes = writes+1
    if policy == 'commit_uncertain' then next_read_unverified=ac end
    return true
end
function outputChatBox(s,e)
    assert(#s < 256 and (e == p or e == another or e == guest or e == at7))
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
dofile(root..'/server/story.lua')
dofile(root..'/server/story_shop.lua')
local University, Shop = GSA.university_commission, GSA.story_shop
local function action(actor,verb,found,option,seed)
    local before=#chat
    if seed then handlers.gsauniversity(actor,'gsauniversity',seed,verb,option)
    else handlers.gsauniversity(actor,'gsauniversity',verb,option) end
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
action(p,'status','0/3 segments')
action(p,'accept','active University commission',nil,'7')
assert(not p.account[key7])
local first=p.account[key]
action(p,'accept','already accepted')
action(p,'offload','No field exposures')
action(p,'review','Offload first')
action(p,'submit','Offload first')
action(p,'claim','Submit an approved batch')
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
action(p,'submit','Redact the field batch')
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
action(p,'submit','all assigned segments')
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
action(p,'review','MTA quality quote: 295 Coords, 90 XP and 1 University reputation')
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

-- Reload the tested approved draft into a disposable session, preserving the
-- legacy state encoding and independent practice/story/fleet keys.
p=person()
p.account[key]=after
local startWrites=writes
p.x=23
action(p,'submit','Field desk at the setup point')
desk()
p.vehicle=true
action(p,'submit','Field desk at the setup point')
p.vehicle=false
p.dimension=5
action(p,'submit','original dimension and interior')
p.dimension=0
for _,failure in ipairs({'deny','pretend'}) do
    policy=failure
    action(p,'submit','Submission save was not verified')
    assert(p.account[key]==after and writes==startWrites)
end
policy='normal'
action(p,'submit','Submission accepted')
local submitted=p.account[key]
local stored=snap()
assert(submitted~=after and writes==startWrites+1)
assert(stored.protected==J.decode(after).protected and stored.protected_sha==J.decode(after).protected_sha)
assert(stored.submission.offer_id=='proc_calcadas_sidewalks_loop_b_3' and stored.submission.status=='accepted')
assert(stored.submission.protected_sha==stored.protected_sha and stored.submission.review_policy=='mta-sidewalk-inventory-v1')
assert(table.concat(stored.submission.feature_ids,',')=='sidewalk_seg_05,sidewalk_seg_07,sidewalk_seg_08')
assert(stored.submission.check_pairs>=1)
assert(stored.submission.coords==nil and stored.submission.xp==nil)
for _,verb in ipairs({'submit','capture','redact','offload','cancel'}) do
    action(p,verb,'read-only','confirm')
    assert(p.account[key]==submitted and writes==startWrites+1)
end
p={x=20,y=40,z=2,account=p.account}
action(p,'status','Receipt saved')
action(p,'review','No payout or story credit')
action(another,'submit','Accept this commission')
local corrupt_submission=snap()
corrupt_submission.submission.protected_sha=string.rep('0',64)
p.account[key]=J.encode(corrupt_submission)
local tampered=p.account[key]
action(p,'status','Could not verify')
action(p,'cancel','Could not verify','confirm')
assert(p.account[key]==tampered and writes==startWrites+1)
p.account[key]=submitted
print('GSA_MTA_UNIVERSITY_SUBMISSION_PASS verified readback, immutable evidence binding, and no payout on submission')

local beforeAward=assert(Shop.inspect(p))
assert(not beforeAward.eligible and beforeAward.balance==250 and University.earned(p.account).coords==0)
expose(5,1,'read-only')
action(p,'claim','Field desk at the setup point')
desk()
p.vehicle=true
action(p,'claim','Field desk at the setup point')
p.vehicle=false
for _,failure in ipairs({'deny','pretend'}) do
    policy=failure
    action(p,'claim','Career award save was not verified')
    assert(p.account[key]==submitted and writes==startWrites+1 and Shop.inspect(p).balance==250)
end
policy='commit_uncertain'
action(p,'claim','Career award save was not verified')
policy='normal'
local settled=p.account[key]
local newAward=assert(University.earned(p.account))
assert(newAward.coords==295 and newAward.xp==90 and newAward.university_reputation==1)
assert(snap().award.protected_sha==stored.protected_sha and snap().protected==stored.protected)
local afterAward=assert(Shop.inspect(p))
assert(afterAward.balance==545 and not afterAward.eligible and afterAward.price==beforeAward.price)
assert(Shop.buy(p)=='locked')
p={x=20,y=40,z=2,account=p.account}
action(p,'status','Career award recorded: 295 Coords, 90 XP and 1 University reputation')
action(p,'claim','already claimed')
action(p,'cancel','read-only','confirm')
assert(writes==startWrites+2 and p.account[key]==settled and Shop.inspect(p).balance==545)
assert(University.earned(another.account).coords==0 and Shop.inspect(another).balance==250)
local forged=snap()
forged.award.coords=296
p.account[key]=J.encode(forged)
local forged_raw=p.account[key]
assert(not University.earned(p.account) and not Shop.inspect(p))
action(p,'claim','Could not verify')
assert(p.account[key]==forged_raw and writes==startWrites+2)
p.account[key]=nil
assert(J.encode(p.account)==initial)
p.account[key]=submitted
action(p,'claim','Career award recorded: 295 Coords, 90 XP and 1 University reputation')
assert(Shop.inspect(p).balance==545 and writes==startWrites+3)
print('GSA_MTA_UNIVERSITY_CAREER_AWARD_PASS one verified credit, uncertain save recovery, unchanged unlocks and discount')

-- Separate source-bound route adds 06, even though its neighbor shares
-- the other three segments. Two confirmed awards contribute separately.
local prior3=p.account[key]
at7={x=160,y=-30,z=5,account=p.account,dimension=2}
action(at7,'offers','seed 7 also surveys 06')
action(at7,'accept','Loop A bicycle work is not live yet',nil,'2')
action(at7,'accept','Commission accepted',nil,'7')
action(at7,'status','0/4 segments',nil,'7')
local first7=J.decode(at7.account[key7])
assert(first7.field.offer_id=='proc_calcadas_sidewalks_loop_b_7' and first7.field.anchor[1]==160)
local function expose7(segment,pass)
    at7.x,at7.y=158+segment*25,-30+2*(pass-1)
    action(at7,'capture','saved.',nil,'7')
end
for _,i in ipairs({5,7,8,0}) do expose7(i,1);expose7(i,2) end
action(at7,'status','3/4 segments',nil,'7')
local function desk7() at7.x,at7.y,at7.z=160,-30,5 end
desk7()
action(at7,'redact','Field copies redacted',nil,'7')
action(at7,'offload','Protected copy verified',nil,'7')
action(at7,'review','all assigned segments',nil,'7')
action(at7,'submit','all assigned segments',nil,'7')
assert(Shop.inspect(at7).balance==545 and at7.account[key]==prior3)
expose7(6,1);expose7(6,2)
action(at7,'status','4/4 segments',nil,'7')
desk7()
action(at7,'redact','Field copies redacted',nil,'7')
action(at7,'review','all assigned segments',nil,'7')
action(at7,'offload','Protected copy verified',nil,'7')
action(at7,'review','MTA quality quote: 320 Coords, 95 XP and 1 University reputation',nil,'7')
action(at7,'submit','Submission accepted',nil,'7')
assert(Shop.inspect(at7).balance==545)
local official=at7.account[key7]
local wrong_offer=J.decode(official)
wrong_offer.protected=J.decode(prior3).protected
wrong_offer.protected_sha=hash('sha256',wrong_offer.protected)
at7.account[key7]=J.encode(wrong_offer)
action(at7,'claim','Could not verify',nil,'7')
assert(Shop.inspect(at7).balance==545 and at7.account[key]==prior3)
at7.account[key7]=official
action(at7,'claim','Career award recorded: 320 Coords, 95 XP and 1 University reputation',nil,'7')
local receipt7=at7.account[key7]
local portfolio=University.earned(at7.account)
assert(portfolio.coords==615 and portfolio.xp==185 and portfolio.university_reputation==2)
local shop=Shop.inspect(at7)
assert(shop.balance==865 and not shop.eligible and shop.price==beforeAward.price)
at7={x=160,y=-30,z=5,account=at7.account,dimension=2}
action(at7,'claim','already claimed',nil,'7')
action(at7,'cancel','read-only','confirm','7')
assert(at7.account[key7]==receipt7 and at7.account[key]==prior3 and Shop.inspect(at7).balance==865)
assert(not another.account[key7] and Shop.inspect(another).balance==250)
action(another,'accept','Commission accepted',nil,'7')
action(another,'accept','active University commission')
action(another,'cancel','Commission cleared','confirm','7')
action(another,'accept','Commission accepted')
assert(Shop.inspect(another).balance==250 and not another.account[key7])
print('GSA_MTA_UNIVERSITY_LOOP_B7_PASS separate route 05-08, protected receipt, and once-only award')
print('GSA_MTA_UNIVERSITY_PROGRESS_TOTALS_PASS seed 3 uses three, seed 7 uses four')
