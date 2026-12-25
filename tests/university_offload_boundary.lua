local root = assert(arg[1])
for _, m in ipairs({'codec', 'science', 'camera', 'platform', 'quality', 'facades',
    'story_images', 'story_survey', 'story_bundle', 'story_photo_custody', 'sidewalk', 'progression', 'drainage', 'signs'}) do dofile(root..'/core/'..m..'.lua') end
local J = GSA.codec
local key = 'gsa.university.commission.loop_b_3.v1'
local key7 = 'gsa.university.commission.loop_b_7.v1'
local key2 = 'gsa.university.commission.loop_a_2.v1'
local key8 = 'gsa.university.commission.loop_a_8.v1'
local more = {
    {'1', 'b', {6,7,8}}, {'5', 'b', {5,6,8}}, {'17', 'b', {5,6,7}},
    {'14', 'a', {1,3,4}}, {'32', 'a', {2,3,4}}, {'62', 'a', {1,2,3}},
}
local extra_keys = {}
for _, offer in ipairs(more) do
    offer[4] = string.format('gsa.university.commission.loop_%s_%s.v1', offer[2], offer[1])
    extra_keys[offer[4]] = true
end
local handlers, chat = {}, {}
local policy, writes = 'normal', 0
local story_writes_allowed = false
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
    assert(k == 'gsa.career.city_drainage.v1' or k == key or k == key7 or k == key2 or k == key8 or extra_keys[k]
        or story_writes_allowed and (k == 'gsa.story.hist01.v1' or k == 'gsa.story.hist02.v1'))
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
GSA.drainage_commission={earned=function() return {coords=0} end,
    active_paid=function() return false end}
dofile(root..'/core/original_fleet_quotes.lua')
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
action(p,'offers','Verified University payments: 0 Coords. Paid seeds: none.')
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
action(p,'offers','In progress: seed 3.')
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
action(p,'submit','Get off the vehicle and retry on foot')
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
action(p,'offers','Submitted, not paid: seed 3.')
action(p,'offers','Verified University payments: 0 Coords. Paid seeds: none.')
assert(p.account[key]==submitted and writes==startWrites+1)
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
action(p,'claim','Get off the vehicle and retry on foot')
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
action(p,'offers','Verified University payments: 295 Coords. Paid seeds: 3.')
assert(writes==startWrites+2 and p.account[key]==settled)
assert(University.earned(another.account).coords==0 and Shop.inspect(another).balance==250)
local forged=snap()
forged.award.coords=296
p.account[key]=J.encode(forged)
local forged_raw=p.account[key]
assert(not University.earned(p.account) and not Shop.inspect(p))
action(p,'claim','Could not verify')
assert(p.account[key]==forged_raw and writes==startWrites+2)
local board_start=#chat
action(p,'offers','University records could not be verified; no paid total is shown.')
for i=board_start+1,#chat do assert(not chat[i][1]:find('Verified University payments:',1,true)) end
assert(p.account[key]==forged_raw and writes==startWrites+2)
print('GSA_MTA_UNIVERSITY_BOARD_RECEIPT_STATUS_PASS 5')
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
action(at7,'accept','Ride your owned campaign bicycle outdoors',nil,'2')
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

-- Exercise the real deployed-vehicle gate. Only the engine, not the service's
-- rider/account/bicycle check, is doubled. The route reads the vehicle's pose
-- and velocity rather than the colocated player's.
local spawn, mount_event
function addEventHandler(name, target, hook)
    if name == 'onVehicleStartEnter' then mount_event = hook end
    return true
end
function createVehicle(model, x, y, z)
    spawn = {type='vehicle', model=model, x=x, y=y, z=z}
    return spawn
end
function destroyElement(element) element.removed=true; return true end
function setElementDimension(element, value) element.dimension=value; return true end
function getVehicleOccupant(vehicle, seat) return seat==0 and vehicle.driver or false end
function getElementVelocity(element) return element.vx or 0, element.vy or 0, element.vz or 0 end
function cancelEvent() error('Unexpected vehicle enter cancellation') end
local inspect = Shop.inspect
Shop.inspect = function(actor, platform)
    -- The receipt fixture is separate from the vehicle deployment gate.
    return {owned=actor==at7 and platform=='bicycle'}, actor.account
end
dofile(root..'/server/story_vehicles.lua')
handlers.gsastorybike(at7)
Shop.inspect = inspect
assert(spawn.model==481 and spawn.dimension==2 and mount_event)
local bike = spawn
mount_event(at7)
local before_a2 = writes
local other_account = at7.account
at7.vehicle = bike               -- Occupancy alone is not a driver.
action(at7,'accept','Ride your owned campaign bicycle outdoors',nil,'2')
bike.driver = another
action(at7,'accept','Ride your owned campaign bicycle outdoors',nil,'2')
bike.driver = at7
at7.account = person().account  -- Deployment belongs to the starting account.
action(at7,'accept','Ride your owned campaign bicycle outdoors',nil,'2')
at7.account = other_account
bike.dimension = 0
action(at7,'accept','Ride your owned campaign bicycle outdoors',nil,'2')
assert(not at7.account[key2] and writes==before_a2)
bike.dimension = at7.dimension
action(at7,'accept','Commission accepted',nil,'2')
local first2 = J.decode(at7.account[key2])
assert(first2.field.offer_id=='proc_calcadas_sidewalks_loop_a_2')
assert(first2.field.anchor[1]==162 and first2.field.anchor[3]==5.5)
bike.driver = nil
action(at7,'capture','Ride your owned campaign bicycle',nil,'2')
bike.driver = at7
bike.dimension = 3
action(at7,'capture','original survey world',nil,'2')
assert(writes==before_a2+1)
bike.dimension = at7.dimension
local function expose2(segment, pass, expected)
    bike.x,bike.y,bike.z=160+segment*25,-30+2*(pass-1),5.5
    action(at7,'capture',expected or 'saved.',nil,'2')
end
expose2(3,1,'not assigned')
bike.vx = 2
expose2(1,1,'Image rejected')
assert(J.decode(at7.account[key2]).field.exposures[1].velocity[1]==100)
bike.vx=0
-- Start a clean retry so the accepted route has only its eight sharp images.
action(at7,'cancel','Commission cleared','confirm','2')
bike.x,bike.y,bike.z=162,-30,5.5
action(at7,'accept','Commission accepted',nil,'2')
for _,i in ipairs({0,1,2,4}) do expose2(i,1); expose2(i,2) end
action(at7,'status','3/3 segments',nil,'2')
at7.x,at7.y,at7.z=162,-30,5.5
action(at7,'redact','Field copies redacted',nil,'2')
local before_dismount, saved_mounted = writes, at7.account[key2]
at7.x=165
action(at7,'offload','east -3.0 m',nil,'2')
at7.x,at7.z=162,7.1
action(at7,'offload','Field desk at the setup point',nil,'2')
at7.z=5.5
at7.dimension=3
action(at7,'review','original dimension and interior',nil,'2')
at7.dimension=2
for _,verb in ipairs({'offload','review','submit','claim'}) do
    action(at7,verb,'Get off the vehicle and retry on foot',nil,'2')
end
assert(writes==before_dismount and at7.account[key2]==saved_mounted)
bike.driver=nil
at7.vehicle=false
action(at7,'offload','Protected copy verified',nil,'2')
assert(writes==before_dismount+1)
print('GSA_MTA_UNIVERSITY_DESK_DISMOUNT_PASS mounted reach, directional and world guards, then on-foot offload')
action(at7,'review','MTA quality quote: 295 Coords, 90 XP and 1 University reputation',nil,'2')
action(at7,'submit','Submission accepted',nil,'2')
action(at7,'claim','Career award recorded: 295 Coords, 90 XP and 1 University reputation',nil,'2')
local receipt2 = at7.account[key2]
local total = University.earned(at7.account)
assert(total.coords==910 and total.xp==275 and total.university_reputation==3)
assert(J.decode(receipt2).submission.feature_ids[3]=='sidewalk_seg_04')
action(at7,'claim','already claimed',nil,'2')
assert(at7.account[key2]==receipt2 and at7.account[key7]==receipt7 and at7.account[key]==prior3)
print('GSA_MTA_UNIVERSITY_LOOP_A2_PASS actual deployment gate, bike pose, 01/02/04, and one verified award')

-- The four-segment bicycle offer must not inherit seed 2's missing-segment
-- set or its receipt. A new setup and a dismount change only the active field.
local before8 = writes
action(at7,'accept','Ride your owned campaign bicycle outdoors',nil,'8')
assert(at7.account[key8]==nil and writes==before8)
bike.driver,at7.vehicle=at7,bike
at7.x,at7.y,at7.z=300,-80,4
bike.x,bike.y,bike.z=300,-80,4
action(at7,'accept','Commission accepted',nil,'8')
action(at7,'status','0/4 segments',nil,'8')
local function expose8(segment, pass)
    bike.x,bike.y,bike.z=298+segment*25,-80+2*(pass-1),4
    action(at7,'capture','saved.',nil,'8')
end
for _,i in ipairs({0,1,2,4}) do expose8(i,1); expose8(i,2) end
action(at7,'status','3/4 segments',nil,'8')
bike.driver=nil
at7.vehicle=false
action(at7,'redact','Field copies redacted',nil,'8')
action(at7,'offload','Protected copy verified',nil,'8')
action(at7,'review','all assigned segments',nil,'8')
action(at7,'submit','all assigned segments',nil,'8')
assert(University.earned(at7.account).coords==910)
bike.driver,at7.vehicle=at7,bike
expose8(3,1); expose8(3,2)
action(at7,'status','4/4 segments',nil,'8')
bike.driver=nil
at7.vehicle=false
action(at7,'redact','Field copies redacted',nil,'8')
action(at7,'offload','Protected copy verified',nil,'8')
action(at7,'review','MTA quality quote: 320 Coords, 95 XP and 1 University reputation',nil,'8')
action(at7,'submit','Submission accepted',nil,'8')
action(at7,'claim','Career award recorded: 320 Coords, 95 XP and 1 University reputation',nil,'8')
local receipt8=at7.account[key8]
local payload8=J.decode(receipt8)
assert(payload8.field.offer_id=='proc_calcadas_sidewalks_loop_a_8' and payload8.field.anchor[1]==300)
assert(table.concat(payload8.submission.feature_ids,',')=='sidewalk_seg_01,sidewalk_seg_02,sidewalk_seg_03,sidewalk_seg_04')
action(at7,'claim','already claimed',nil,'8')
local total8=University.earned(at7.account)
assert(total8.coords==1230 and total8.xp==370 and total8.university_reputation==4)
assert(at7.account[key8]==receipt8 and at7.account[key2]==receipt2 and at7.account[key7]==receipt7 and at7.account[key]==prior3)
print('GSA_MTA_UNIVERSITY_LOOP_A8_PASS four-segment bicycle route, failure at 3/4, and independent credit')

-- All six original three-target subsets omitted by the initial release.
-- Each must use a fresh accepted field, the actual acquisition platform,
-- independently redacted/offloaded evidence, and a separate settled receipt.
action(at7, 'offers', 'seed 1 (06/07/08)')
action(at7, 'offers', 'seed 14 (01/03/04)')
action(at7, 'accept', 'Playable offers:', nil, '999999999')
for index, offer in ipairs(more) do
    local seed, loop, expected, field_key = offer[1], offer[2], offer[3], offer[4]
    local base_x, base_y = 400+index*30, -100-index*20
    at7.x,at7.y,at7.z=base_x,base_y,4
    if loop == 'a' then
        action(at7,'accept','Ride your owned campaign bicycle outdoors',nil,seed)
        assert(at7.account[field_key]==nil)
        bike.driver,at7.vehicle=at7,bike
        bike.x,bike.y,bike.z=base_x,base_y,4
    end
    action(at7,'accept','Commission accepted',nil,seed)
    action(at7,'status','0/3 segments',nil,seed)
    local platform=loop=='a' and bike or at7
    local omitted
    for n=loop=='a' and 1 or 5,loop=='a' and 4 or 8 do
        if n~=expected[1] and n~=expected[2] and n~=expected[3] then omitted=n; break end
    end
    platform.x=base_x-2+omitted*25
    action(at7,'capture','not assigned',nil,seed)
    local segments={0,expected[1],expected[2],expected[3]}
    for _,segment in ipairs(segments) do
        for offset=0,2,2 do
            platform.x,platform.y=base_x-2+segment*25,base_y+offset
            action(at7,'capture','saved.',nil,seed)
        end
    end
    action(at7,'status','3/3 segments',nil,seed)
    action(at7,'redact','Field copies redacted',nil,seed)
    bike.driver,at7.vehicle=nil,false
    at7.x,at7.y,at7.z=base_x,base_y,4
    action(at7,'offload','Protected copy verified',nil,seed)
    action(at7,'submit','Submission accepted',nil,seed)
    action(at7,'claim','Career award recorded: 295 Coords, 90 XP and 1 University reputation',nil,seed)
    local saved=at7.account[field_key]
    local payload=J.decode(saved)
    assert(payload.field.offer_id==string.format('proc_calcadas_sidewalks_loop_%s_%s',loop,seed))
    for i,segment in ipairs(expected) do
        assert(payload.submission.feature_ids[i]==string.format('sidewalk_seg_%02d',segment))
    end
    action(at7,'claim','already claimed',nil,seed)
    assert(at7.account[field_key]==saved and University.earned(at7.account).coords==1230+295*index)
end
assert(at7.account[key8]==receipt8 and at7.account[key2]==receipt2
    and at7.account[key7]==receipt7 and at7.account[key]==prior3)
print('GSA_MTA_UNIVERSITY_ORIGINAL_SUBSETS_PASS ten distinct selected routes and receipts')

-- Both real command handlers now share the slot, without changing
-- protected copies, touching practice or migrating older active records.
p, another = person(), person()
local city_key = 'gsa.career.city_drainage.v1'
for _, name in ipairs({'optional_contract_clock','drainage_receipt','drainage_career'}) do
    dofile(root..'/core/'..name..'.lua')
end
function addEventHandler() end
function setTimer(_, interval, count) assert(interval == 30000 and count == 0) end
function getTickCount() return 0 end
function getMinuteDuration() return 1000 end
function getAccountID(account) return account == p.account and 800 or 801 end
dofile(arg[1]..'/server/drainage_commission.lua')
local function city(actor, verb, option, fragment)
    local before=#chat
    handlers.gsacitydrain(actor,'gsacitydrain',verb,option)
    local found=false
    for i=before+1,#chat do
        assert(chat[i][2]==actor)
        found=found or chat[i][1]:find(fragment,1,true)
    end
    assert(found,chat[#chat][1])
end
action(p,'accept','Commission accepted')
local university_witness = p.account[key]
local count = writes
city(p,'start','7','Finish, claim or cancel your active paid University')
assert(writes==count and p.account[key]==university_witness and not p.account[city_key])
action(p,'cancel','Commission cleared','confirm')
city(p,'start','7','Paid job accepted')
local city_witness = p.account[city_key]
count=writes
action(p,'accept','Finish or cancel your active paid City Hall')
assert(writes==count and p.account[city_key]==city_witness and not p.account[key])
-- Independent player is unaffected. Seed a valid older overlapping record
-- directly into the fixture: existing status and explicit cancel still work.
action(another,'accept','Commission accepted')
p.account[key]=university_witness
count=writes
action(p,'status','0/3 segments')
city(p,'status',nil,'0/4 drains')
assert(p.account[key]==university_witness and p.account[city_key]==city_witness)
action(p,'cancel','Commission cleared','confirm')
city(p,'cancel','confirm','Active job cancelled')
action(p,'accept','Commission accepted')
assert(p.account[key] and not J.decode(p.account[city_key]).active)
-- Submission is not an award. A submitted but unclaimed receipt blocks
-- another paid start; a verified paid receipt does not occupy the slot.
another.account[key]=submitted
count=writes
city(another,'start','8','Finish, claim or cancel your active paid University')
assert(writes==count and not another.account[city_key])
another.account[key]=settled
city(another,'start','8','Paid job accepted')
city(another,'cancel','confirm','Active job cancelled')
assert(another.account[key]==settled)
-- Unverifiable other-scope bytes cannot open a second paid slot.
another.account[key]='unverified fixture'
local city_cleared=another.account[city_key]
count=writes
city(another,'start','8','Could not verify paid University work')
assert(writes==count and another.account[city_key]==city_cleared)
p.account[key]=false
p.account[city_key]='unverified fixture'
action(p,'accept','Could not verify paid City Hall work')
assert(writes==count and p.account[city_key]=='unverified fixture')
print('GSA_MTA_SHARED_PAID_JOB_SLOT_PASS 7')

-- Real Story start command with both actual paid desks loaded.
local hist01, hist02 = 'gsa.story.hist01.v1', 'gsa.story.hist02.v1'
local function start_story(actor, a, v, fragment)
    local previous_lines = #chat
    handlers.gsastorystart(actor, 'gsastorystart', a, v)
    assert(#chat == previous_lines + 1 and chat[#chat][2] == actor)
    assert(chat[#chat][1]:find(fragment, 1, true), chat[#chat][1])
end
local function held_story(actor, a, v, fragment)
    local before, before_writes = J.encode(actor.account), writes
    start_story(actor, a, v, fragment)
    assert(writes == before_writes and J.encode(actor.account) == before)
end
p, another = person(), person()
city(p,'start','7','Paid job accepted')
held_story(p,'ordinary',nil,'Finish or cancel your active paid City Hall')
held_story(p,'calm',nil,'Finish or cancel your active paid City Hall')
city(p,'cancel','confirm','Active job cancelled')
action(p,'accept','Commission accepted')
held_story(p,'ordinary',nil,'Finish, claim or cancel your active paid University')
p.account[key] = submitted
held_story(p,'ordinary',nil,'Finish, claim or cancel your active paid University')
p.account[key] = 'unverified University fixture'
held_story(p,'ordinary',nil,'Could not verify your paid University')
p.account[key] = settled
local city_state = p.account[city_key]
p.account[city_key] = 'unverified City Hall fixture'
held_story(p,'ordinary',nil,'Could not verify your paid City Hall')
p.account[city_key] = city_state
story_writes_allowed = true
start_story(p,'ordinary',nil,'Accepted HIST-01')
assert(p.account[key] == settled and p.account[city_key] == city_state)
-- An older overlap is not migrated. A repeated Story start remains read-only.
p.account[key] = submitted
held_story(p,'ordinary',nil,'HIST-01 is already active')
local phase = GSA.progression.restore(p.account[hist01])
assert(GSA.progression.deliver(phase, 'contract_hist_01', true) == 'settled')
p.account[hist01] = J.encode(phase)
held_story(p,'hist-02','calm','Finish, claim or cancel your active paid University')
assert(not p.account[hist02])
-- Per-account boundary: the second player can still accept the story.
start_story(another,'ordinary',nil,'Accepted HIST-01')
assert(another.account[hist01] and not another.account[key])
story_writes_allowed = false
print('GSA_MTA_STORY_PAID_START_BOUNDARY_PASS 9')

-- Imported only by the Act 1 economy witness inside an isolated Lua
-- environment. These are the ten field evidence/award records actually
-- produced by the command sequence above, never a balance override.
local earned_records = {}
for key, raw in pairs(at7.account) do
    if key:match('^gsa%.university%.commission%.') then earned_records[key] = raw end
end
return earned_records, hash
