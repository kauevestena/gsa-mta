local resource=assert(arg[1])
dofile(resource..'/core/bus_lane.lua')
dofile(resource..'/core/bus_capture_readiness.lua')
dofile(resource..'/core/bus_lane_adapter.lua')
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/science.lua')
dofile(resource..'/core/bus_wagon_motion.lua')
dofile(resource..'/core/bus_sky_replay.lua')
dofile(resource..'/core/bus_gnss_observation.lua')
dofile(resource..'/core/bus_signal_lesson.lua')
for _,name in ipairs({'camera','panoramic_visibility','panoramic_quality','bus_reference_thumbnail','bus_reference_sweep','bus_sweep_outcomes','bus_reference_packet','bus_photo_offload','bus_photo_batch','bus_inventory','bus_reconstruction_lesson','bus_photo_office_selection','bus_photo_recovery','bus_photo_office_product','bus_photo_office_scope'}) do
    dofile(resource..'/core/'..name..'.lua')
end
local A=GSA.bus_lane_adapter
local frame=assert(A.new({20,60,3},{-0.8,0.6,0}))
local function at(e,n)
    return {20+0.6*e-0.8*n,60+0.8*e+0.6*n,3.2}
end
local p,e,n=A.to_reference(frame,at(2.25,130))
assert(math.abs(e-2.25)<1e-9 and math.abs(n-130)<1e-9)
assert(p[1]==500902.25 and p[2]==7401030 and math.abs(p[3]-100.2)<1e-9)
assert(A.read(frame,at(2.25,130),10,0).location_and_time_pass)
assert(not A.read(frame,at(2.251,130),10,0).in_lane)
assert(A.read(frame,at(210,2.25),15,59).location_and_time_pass)
assert(not A.read(frame,at(210,2.251),15,59).in_lane)
assert(A.read(frame,at(0,230),9,59).reason=='survey_window_closed')
assert(A.read(frame,at(230,0),16,0).reason=='survey_window_closed')
assert(not A.read(frame,at(1,1),12,60) and not A.new({0,0,0},{0,0,1}))
local wagon={point=at(0,0),dimension=4,interior=0,vx=0,forward={-0.8,0.6,0,0},up=1}
local wrong={point=at(0,0),dimension=4,interior=0,vx=0,forward={-0.8,0.6,0,0},up=1}
local player={vehicle=wagon,owned=wagon,dimension=4,interior=0,seat=0,account={race='unchanged'}}
local visitor={vehicle=wagon,owned=nil,dimension=4,interior=0,seat=1,account={race='other'}}
local handlers,events,lines={}, {}, {}
local hour,minute=10,0
root={}
GSA.story_vehicles={riddenBy=function(p,profile)
    assert(profile=='car')
    return p.vehicle==p.owned and p.owned
end}
function isElement(p) return type(p)=='table' and not p.destroyed end
function getElementType(p) return 'player' end
function isPedDead(p) return p.dead==true end
function getPedOccupiedVehicle(p) return p.vehicle end
function getPedOccupiedVehicleSeat(p) return p.seat end
function getPlayerAccount(p) return p.account end
function isGuestAccount(a) return a.guest or false end
function getTime() return hour,minute end
function getElementPosition(v) return v.point[1],v.point[2],v.point[3] end
function getElementDimension(v) return v.dimension end
function getElementInterior(v) return v.interior end
function getElementVelocity(v) return v.vx,0,0 end
function getElementMatrix(v,legacy)
    assert(legacy==false)
    return {v.right or {0.6,0.8,0,0},v.forward,{0,0,v.up,0},{v.point[1],v.point[2],v.point[3],1}}
end
local blips={}
local fail_dimension=false
function createBlip(x,y,z,icon,size,r,g,b,a,order,distance,visible_to)
    assert(icon==0 and size==2 and a==255 and distance==350 and visible_to==player)
    local element={x=x,y=y,z=z,visible_to=visible_to}
    blips[#blips+1]=element
    return element
end
function setElementDimension(blip,dimension)
    if fail_dimension then return false end
    blip.dimension=dimension
    return true
end
function destroyElement(blip)
    assert(not blip.destroyed)
    blip.destroyed=true
    return true
end
function setAccountData() error('A practice cannot change the career') end
function createVehicle() error('A practice cannot change the world') end
function setElementPosition() error('A practice cannot move the player') end
function outputChatBox(line,p) lines[#lines+1]={p,line} end
function addCommandHandler(k,f) handlers[k]=f end
function addEventHandler(k,_,f) events[k]=f end
dofile(resource..'/server/bus_lane_practice.lua')
local function ask_command(p,verb,label,...)
    local before=#lines
    handlers.gsabuslane(p,'gsabuslane',verb,label)
    local got=''
    for i=before+1,#lines do assert(lines[i][1]==p); got=got..' '..lines[i][2] end
    for _,phrase in ipairs({...}) do assert(got:find(phrase,1,true),got..' lacked '..phrase) end
    return got
end
local function ask(p,verb,...)
    ask_command(p,verb,nil,...)
end
local function waypoint(p,label,...)
    ask_command(p,'waypoint',label,...)
end
-- Original layout is readable without a car, plan, live clock or account read.
local account_reader,venue_clock=getPlayerAccount,getTime
getPlayerAccount=function() error('Reference layout must not read account state') end
getTime=function() error('Reference layout does not use the lane clock') end
ask(visitor,'layout','two 230 m legs','4.50 m','6 m off','No vehicle required')
ask_command(visitor,'layout','port','(500900, 7401130, 100) to (500900, 7400900, 100)',
    'bus_stop_port_01 sign center: E 500906 / N 7401030 / U 102')
ask_command(visitor,'layout','waterfront','(500900, 7400900, 100) to (501130, 7400900, 100)',
    'bus_stop_waterfront_03 sign center: E 501110 / N 7400906 / U 102')
ask_command(visitor,'layout','wrong','layout [port|waterfront]')
getPlayerAccount,getTime=account_reader,venue_clock
assert(#blips==0 and player.account.race=='unchanged' and visitor.account.race=='other')
print('GSA_MTA_BUS_ORIGINAL_LAYOUT_PRACTICE_PASS')
-- Practice planning uses a continuous game calendar, independent of both
-- the repeating lane gate and the physical shutter timestamp.
local L=GSA.bus_lane
local accept=16*3600+15*60
local timeline=assert(L.delivery_clock_plan(accept))
assert(timeline.first_s==34*3600 and timeline.following_s==58*3600)
assert(timeline.due_s==46*3600+15*60 and timeline.expires_s==52*3600+15*60)
assert(timeline.first_status=='on_time' and timeline.following_status=='expired')
assert(L.delivery_clock_status(accept,accept+30*3600)=='on_time')
assert(L.delivery_clock_status(accept,accept+30*3600+1)=='late')
assert(L.delivery_clock_status(accept,accept+36*3600)=='late')
assert(L.delivery_clock_status(accept,accept+36*3600+1)=='expired')
assert(not L.delivery_clock_status(accept,accept-1) and not L.delivery_clock_status(-1,0))
assert(not L.delivery_clock_plan(0/0) and not L.delivery_clock_plan(86400))
assert(L.delivery_clock_plan(35999).first_s==36000 and L.delivery_clock_plan(36000).first_s==36000)
assert(L.delivery_clock_plan(57599).first_s==57599 and L.delivery_clock_plan(57600).first_s==122400)
ask_command(visitor,'deadline','16:15','day 2 at 22:15 (30 h)','day 3 at 04:15 (36 h)',
    'day 2 at 10:00','day 3 at 10:00 (after expiry)','No mission started')
ask_command(visitor,'deadline','22:00','day 3 at 04:00 (30 h)','day 3 at 10:00 (36 h)',
    'Next opening: day 3 at 10:00 (last eligible instant; the contract is late)', 'No mission started')
ask_command(visitor,'deadline','21:59','Next opening: day 3 at 10:00 (after expiry)')
ask_command(visitor,'deadline','22:01','Next opening: day 3 at 10:00 (late)')
ask_command(visitor,'deadline','25:00','Use /gsabuslane deadline HH:MM')
ask_command(visitor,'deadline','10:60','24-hour clock')
ask(visitor,'deadline','accepted day 1 at 10:00','day 2 at 16:00','day 2 at 22:00')
print('GSA_MTA_BUS_DELIVERY_CLOCK_PLAN_PASS')

waypoint(visitor,'port-02','wagon you own')
waypoint(player,'port-02','start first')
ask(visitor,'start','wagon you own')
player.seat=1; ask(player,'start','wagon you own'); player.seat=0
player.interior=1; ask(player,'start','outdoors'); player.interior=0
wagon.vx=0.02; ask(player,'start','Stop on a clear'); wagon.vx=0
ask(player,'accuracy','start first')
ask(player,'check','start first')
ask(player,'start','230 m ahead','inside the modeled lane','window open','no images or credit')
ask(player,'start','Cancel the existing')
-- Prepared resource preflight uses the actual practice lane/time but never
-- claims live navigation or changes the wagon, radar, account or snapshots.
ask(visitor,'readiness','wagon you own')
ask(player,'readiness','Actual capture readiness is unavailable','No capture or credit')
ask_command(player,'readiness','nominal','six storage units fit','No actual navigation')
ask_command(player,'readiness','no-nav','wait for observed navigation')
ask_command(player,'readiness','fled','Gimbalina fled')
ask_command(player,'readiness','no-power','autonomy exhausted')
ask_command(player,'readiness','five-free','only five storage units free; six required')
ask_command(player,'readiness','wrong','Use readiness nominal')
hour,minute=16,0; ask_command(player,'readiness','no-nav','survey window closed')
hour,minute=10,0; wagon.point=at(2.251,170)
ask_command(player,'readiness','nominal','outside the modeled lane')
wagon.point=at(0,0)
assert(#blips==0 and player.account.race=='unchanged')
print('GSA_MTA_BUS_CAPTURE_READINESS_PRACTICE_PASS 10')

ask(visitor,'preview','wagon you own')
wagon.point=at(0,170)
ask(player,'preview','Clear-scene reference preview','port-02 · right panorama face','No real obstructions, images or credit.')
-- Turn the same wagon around without moving the centerline station.
wagon.forward={.8,-.6,0,0}; wagon.right={-.6,-.8,0,0}
ask(player,'preview','port-02 · left panorama face')
wagon.forward={-.8,.6,0,0}; wagon.right=nil
hour,minute=16,0; ask(player,'preview','10:00 to before 16:00'); hour,minute=10,0
wagon.point=at(2.251,170); ask(player,'preview','Return to the modeled Bus Corridor lane')
wagon.point=at(0,0); ask(player,'preview','No modeled bus stop is framed here.')
print('GSA_MTA_BUS_WAGON_CLEAR_PREVIEW_PASS')
-- A clear lens can be technically valid on a stop-bearing face; glare or
-- blocked glass must not erase its observation from the fraction denominator.
wagon.point=at(0,170)
ask(visitor,'quality','wagon you own')
ask_command(player,'quality','clean','Prepared clean','right:','technical pass','1/1 stop-bearing','6 selected faces total','No observed obstructions')
ask_command(player,'quality','glare','47% clipping','0/1 stop-bearing','6 selected faces total')
ask_command(player,'quality','blocked','25% obstruction','0/1 stop-bearing','lens obstruction')
wagon.vx=1.0
ask_command(player,'quality','clean','blur','0/1 stop-bearing')
wagon.vx=0
ask_command(player,'snapshot','last','No reference snapshot yet')
ask_command(player,'quality','bad','Use quality clean')
hour,minute=16,0; ask(player,'quality','10:00 to before 16:00'); hour,minute=10,0
wagon.point=at(2.251,170); ask(player,'quality','Return to the modeled Bus Corridor lane')
wagon.point=at(0,0); ask(player,'quality','0/0 stop-bearing','6 selected faces total')
assert(#blips==0 and player.account.race=='unchanged')
print('GSA_MTA_BUS_WAGON_QUALITY_PRACTICE_PASS 10')
-- A separate temporary sequence truly consumes the modeled wagon's current
-- position, motion and open-window timestamp. It does not touch a snapshot,
-- radar guide, account data or vehicle resource.
ask(visitor,'review','wagon you own')
ask(player,'review','No temporary modeled sweeps')
wagon.point=at(0,170)
ask_command(player,'record','clean','Temporary modeled sweep 1/24')
ask(player,'review','1/24 sweeps, 6 unique selected faces','1/1 stop-bearing','1/6; seen in technically valid faces: 1/6','90% threshold passes','No reconstructed')
ask_command(player,'record','glare','Temporary modeled sweep 2/24')
ask(player,'review','2/24 sweeps, 12 unique selected faces','1/2 stop-bearing','50.00%','90% threshold does not pass')
ask_command(player,'review','prune','Keep all: 12 selected modeled faces; 1/2 stop-bearing faces technically valid (50.00%)','Preview prune rejected: 1 selected modeled faces; 1/1 stop-bearing faces technically valid (100.00%)','Pruned selection geometry: 0/6 stops','does not create another viewpoint')
ask(player,'review','2/24 sweeps, 12 unique selected faces','1/2 stop-bearing')
wagon.point=at(0,210)
ask_command(player,'record','clean','Temporary modeled sweep 3/24')
ask(player,'review','3/24 sweeps, 18 unique selected faces','2/3 stop-bearing','2/6; seen in technically valid faces: 2/6')
hour,minute=16,0
ask_command(player,'record','clean','10:00 to before 16:00')
ask(player,'review','3/24 sweeps')
hour,minute=10,0
wagon.point=at(2.251,170)
ask_command(player,'record','clean','Return to the modeled Bus Corridor lane')
wagon.point=at(0,170)
ask_command(player,'record','invalid','Use quality clean')
ask(player,'review','3/24 sweeps')
for i=4,24 do ask_command(player,'record','clean','Temporary modeled sweep '..i..'/24') end
ask_command(player,'record','clean','full (24 sweeps)','not vehicle storage')
ask(player,'review','24/24 sweeps, 144 unique selected faces','23/24 stop-bearing')
ask_command(player,'review','clear','Temporary sweep log cleared','modeled lane, marker and remembered framing unchanged')
ask(player,'review','No temporary modeled sweeps')
ask_command(player,'review','geometry','No temporary modeled sweeps')
wagon.point=at(0,170)
ask_command(player,'record','clean','Temporary modeled sweep 1/24')
ask_command(player,'review','geometry','port-02: 1 distinct usable modeled shutters','0/6 stops')
ask_command(player,'record','clean','Temporary modeled sweep 2/24')
ask_command(player,'review','geometry','port-02: no acceptable modeled pair','0/6 stops')
wagon.point=at(0,174)
ask_command(player,'record','glare','Temporary modeled sweep 3/24')
ask_command(player,'review','geometry','port-02: no acceptable modeled pair','0/6 stops')
ask_command(player,'record','clean','Temporary modeled sweep 4/24')
hour,minute=16,0
ask_command(player,'review','geometry','port-02: modeled pair','practice-1/','practice-4/','1/6 stops','90% face fraction','No confirmed features or credit')
local function pair(p,stop,first,second,...)
    local before=#lines
    handlers.gsabuslane(p,'gsabuslane','review','pair',stop,first,second)
    local got=''
    for i=before+1,#lines do assert(lines[i][1]==p); got=got..' '..lines[i][2] end
    for _,phrase in ipairs({...}) do assert(got:find(phrase,1,true),got..' lacked '..phrase) end
    return got
end
local function check_packet(p,index,expected_time,expected_clock,expected_pass,expected_mode)
    local before=#lines
    local original=GSA.bus_reference_packet.prepare
    local seen,details=0,{}
    GSA.bus_reference_packet.prepare=function(attempt,calendar,sequences)
        seen=seen+1
        assert(attempt.estimated_body_pose.time_s==expected_time and calendar==expected_clock)
        local rows=assert(original(attempt,calendar,sequences))
        assert(#rows==6)
        local good=0
        for _,row in ipairs(rows) do
            if row.quality_pass then good=good+1 end
            details[#details+1]=string.format('%s: %s, %d stops',row.sensor_id:gsub('^camera%-360%-',''),
                row.quality_pass and 'pass' or 'fail',#row.observed_features)
            assert(row.timestamp_s==expected_clock and row.navigation_source_time_s==expected_time
                and row.camera_packet.estimated_pose.time_s==expected_clock
                and row.sequence==tonumber(index) and #row.camera_packet.thumbnail_rgb_base64==147456
                and row.camera_packet.thumbnail.full_texture_persisted==false
                and row.confirmed==nil and row.protected==nil and row.privacy_approved==nil)
        end
        assert(good==expected_pass)
        return rows
    end
    handlers.gsabuslane(p,'gsabuslane','review','packet',index)
    GSA.bus_reference_packet.prepare=original
    local got=''
    for j=before+1,#lines do assert(lines[j][1]==p);got=got..' '..lines[j][2] end
    assert(seen==1 and got:find('663552 raw bytes; 884736 base64 bytes',1,true) and got:find(expected_mode,1,true)
        and got:find('Base64 size excludes other packet metadata',1,true)
        and got:find(table.concat(details,'; ',1,3),1,true) and got:find(table.concat(details,'; ',4,6),1,true)
        and got:find('No upload, protection, privacy approval or credit',1,true),got)
    assert(not got:find('camera-360-front_000001',1,true))
end
-- A failed face remains in the detached packet, even after the lane closes.
check_packet(player,'3',0,36000,0,'zero-relative physical epoch')
local function packet_denied(p,index,fragment)
    local before=#lines
    handlers.gsabuslane(p,'gsabuslane','review','packet',index)
    assert(#lines==before+1 and lines[#lines][1]==p and lines[#lines][2]:find(fragment,1,true))
end
packet_denied(visitor,'3','wagon you own')
packet_denied(player,'99','not in the temporary log')
packet_denied(player,'wrong','Use review packet')
-- Practice batch uses actual wagon distance to a hypothetical corner
-- anchor, shares the original byte builder and never writes a store.
do
    local initial=wagon.point
    local oldclock={hour,minute}
    local previous_payload
    local original=GSA.bus_photo_batch.prepare
    local calls=0
    GSA.bus_photo_batch.prepare=function(state,source)
        calls=calls+1
        assert(GSA.bus_photo_offload.preflight(state)==true and #state.pending_sample_ids==12
            and #source.pending_photos==12 and state.storage_units_used==12 and #state.protected_sample_ids==0)
        local result=assert(original(state,source))
        local decoded=GSA.codec.decode(result.bytes)
        assert(#decoded.photos==12 and #decoded.metadata.sample_ids==12 and decoded.metadata.storage_units==12
            and #decoded.metadata.sensor_ids==6 and decoded.metadata.calendar_receipt_s==nil
            and decoded.photos[1].sample_id=='camera-360-front_000001'
            and decoded.photos[7].sample_id=='camera-360-front_000003'
            and decoded.photos[7].quality_pass==false)
        assert(GSA.codec.encode(decoded.photos)==GSA.codec.encode(source.pending_photos))
        local scope=assert(GSA.bus_photo_office_scope.from_detached(result))
        assert(scope.keep_all.source=='detached_reference_records' and scope.pruned.source=='detached_reference_records'
            and #scope.keep_all.full_selected_sweep_ids==12 and scope.keep_all.valid_face_count==1
            and #scope.keep_all.fraction_face_ids==2 and scope.keep_all.valid_image_fraction==.5
            and not scope.keep_all.valid_image_fraction_passed
            and #scope.pruned.full_selected_sweep_ids==1 and scope.pruned.valid_face_count==1
            and #scope.pruned.fraction_face_ids==1 and scope.pruned.valid_image_fraction==1
            and scope.pruned.prune_applied and scope.pruned.valid_image_fraction_passed)
        local bad={id=result.id,contract=result.contract,calendar_time_s=result.calendar_time_s,bytes=result.bytes..' '}
        assert(not GSA.bus_photo_office_scope.from_detached(bad))
        local changed=GSA.codec.decode(result.bytes,true)
        changed.metadata.storage_units=11
        bad.bytes=GSA.codec.encode(changed)
        assert(not GSA.bus_photo_office_scope.from_detached(bad))
        if previous_payload then assert(previous_payload==result.bytes) end
        previous_payload=result.bytes
        return result
    end
    local function batch(p,a,b,fragment)
        local before=#lines
        handlers.gsabuslane(p,'gsabuslane','review','batch',a,b)
        local got=''
        for j=before+1,#lines do assert(lines[j][1]==p);got=got..' '..lines[j][2] end
        assert(got:find(fragment,1,true),got)
        return got
    end
    wagon.point=at(0,10.01)
    batch(player,'1','3','Return within 10 m')
    assert(calls==0)
    wagon.point=at(0,10)
    batch(player,'3','1','At most two sweeps')
    batch(visitor,'1','3','wagon you own')
    assert(calls==0)
    local a=batch(player,'1','3','12 photos')
    assert(a:find('no real contract, upload, protected receipt',1,true)
        and a:find('Detached keep all: 12 selected; 1/2 stop-bearing faces technically valid (50.00%)',1,true)
        and a:find('Detached prune rejected: 1 selected; 1/1 stop-bearing faces technically valid (100.00%)',1,true))
    hour,minute=17,0
    batch(player,'1','3','12 photos')
    assert(calls==2)
    GSA.bus_photo_batch.prepare=original
    local failed=batch(player,'3',nil,'6 photos')
    assert(failed:find('All rejected: the original selection retains the full failed batch',1,true)
        and failed:find('Detached prune rejected: 6 selected; 0/1 stop-bearing faces technically valid (0.00%)',1,true))
    local packet
    GSA.bus_photo_batch.prepare=function(state,source)
        packet=assert(original(state,source));return packet
    end
    local clean=batch(player,'1','4','Detached selected geometry: 1/6 stops')
    assert(clean:find('bus_stop_port_02 detached estimate: E 500906.00 m / N 7401070.00 m / U 102.00 m',1,true)
        and clean:find('camera-360-right_000001 + camera-360-right_000004',1,true))
    local solved=assert(GSA.bus_photo_office_scope.from_detached(packet)).geometry[2]
    assert(solved.target_id=='bus_stop_port_02' and solved.ray_separation_m<1e-6)
    -- Test-only isolated custody witness, separate from the actual field
    -- adapter tests. This never registers evidence or touches a career.
    local function checksum(bytes)
        local n=17
        for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
        return string.format('%064x',n)
    end
    local function protected_review()
        local sha=checksum(packet.bytes)
        local t=packet.calendar_time_s
        local row={id=packet.id,contract=packet.contract,bytes=packet.bytes,sha256=sha,
            stage='protected',saved_at_s=t,registered_at_s=t}
        local manifest={id=packet.id,contract=packet.contract,sha256=sha,committed_at_s=t}
        local review=assert(GSA.bus_photo_office_scope.review_prepared({{row=row,manifest=manifest}},
            {packet.id},true,checksum))
        assert(review.scope.source=='protected_reference_records'
            and GSA.codec.encode(review.product.confirmed_masks_by_sample_id)=='{}')
        return review.geometry[2]
    end
    local protected=protected_review()
    assert(protected.source=='protected_reference_records'
        and GSA.codec.encode(protected.estimate_enu_m)==GSA.codec.encode(solved.estimate_enu_m)
        and GSA.codec.encode(protected.sample_ids)==GSA.codec.encode(solved.sample_ids))
    local decoded=GSA.codec.decode(packet.bytes,true)
    for _,row in ipairs(decoded.photos) do
        if row.sample_id=='camera-360-right_000004' then
            for _,feature in ipairs(row.observed_features) do
                if feature.target_id=='bus_stop_port_02' then feature.center_px[1]=feature.center_px[1]+2 end
            end
        end
    end
    packet.bytes=GSA.codec.encode(decoded)
    local changed=assert(GSA.bus_photo_office_scope.from_detached(packet)).geometry[2]
    assert(changed.estimate_enu_m and math.abs(changed.estimate_enu_m[1]-solved.estimate_enu_m[1])>0.001)
    assert(GSA.codec.encode(protected_review().estimate_enu_m)==GSA.codec.encode(changed.estimate_enu_m))
    for _,row in ipairs(decoded.photos) do
        if row.sample_id=='camera-360-right_000004' then row.camera_packet.estimated_pose.time_s=row.timestamp_s+1 end
    end
    packet.bytes=GSA.codec.encode(decoded)
    assert(not assert(GSA.bus_photo_office_scope.from_detached(packet)).geometry[2].estimate_enu_m)
    assert(not protected_review().estimate_enu_m)
    print('GSA_MTA_BUS_PROTECTED_GEOMETRY_PASS 3')
    GSA.bus_photo_batch.prepare=original
    print('GSA_MTA_BUS_DETACHED_GEOMETRY_PASS 3')
    print('GSA_MTA_BUS_DETACHED_OFFICE_SCOPE_PASS 3')
    local before_extra=#lines
    handlers.gsabuslane(player,'gsabuslane','review','batch','1','2','3')
    assert(#lines==before_extra+1 and lines[#lines][2]:find('At most two sweeps',1,true))
    wagon.point=initial;hour,minute=oldclock[1],oldclock[2]
    ask(player,'review','4/24 sweeps')
    assert(player.account.race=='unchanged')
    print('GSA_MTA_BUS_PLAYER_BATCH_PREVIEW_PASS 3')
end
local face1='practice-1/camera-360-right'
local face2='practice-2/camera-360-right'
local face3='practice-3/camera-360-right'
local face4='practice-4/camera-360-right'
pair(player,'port-02',face1,face1,'two distinct modeled shutter events')
pair(player,'port-02',face1,face2,'positions coincide')
pair(player,'port-02',face1,face3,'failed capture quality')
pair(player,'waterfront-03',face1,face4,'does not observe')
pair(player,'port-02',face1,'practice-99/camera-360-left','not in the temporary log')
pair(player,'not-a-stop',face1,face4,'Use review pair')
pair(visitor,'port-02',face1,face4,'wagon you own')
local one=pair(player,'port-02',face1,face4,'modeled estimate: E 500906.00 m / N 7401070.00 m / U 102.00 m','Acute convergence','closest ray separation 0.000 m','Ray separation is not independent accuracy','No confirmed feature')
assert(one==pair(player,'port-02',face4,face1,'modeled estimate'))
ask(player,'review','4/24 sweeps')
print('GSA_MTA_BUS_PLAYER_SELECTED_PAIR_PASS')

ask_command(player,'review','prune','Keep all: 24 selected modeled faces; 3/4 stop-bearing','Preview prune rejected: 3 selected modeled faces; 3/3 stop-bearing','Pruned selection geometry: 1/6 stops','Original temporary log unchanged')
ask_command(visitor,'review','prune','wagon you own')
ask(player,'review','4/24 sweeps')

ask_command(visitor,'review','geometry','wagon you own')
ask(player,'review','4/24 sweeps')
ask_command(player,'review','clear','Temporary sweep log cleared')
hour,minute=10,0
ask_command(player,'record','glare','Temporary modeled sweep 1/24')
ask_command(player,'review','prune','Keep all: 6 selected modeled faces; 0/1 stop-bearing','Preview prune rejected: 6 selected modeled faces; 0/1 stop-bearing','No passing modeled faces','Pruned selection geometry: 0/6 stops')
ask_command(player,'review','clear','Temporary sweep log cleared')
pair(player,'port-02',face1,face4,'No temporary modeled sweeps')
wagon.point=at(0,170)
ask_command(player,'record','clean','Temporary modeled sweep 1/24')
wagon.point=at(0,170.3)
ask_command(player,'record','clean','Temporary modeled sweep 2/24')
pair(player,'port-02',face1,face2,'smaller crossing angle is below 5°')
ask_command(player,'review','clear','Temporary sweep log cleared')
print('GSA_MTA_BUS_PRUNING_PREVIEW_PASS')
ask_command(player,'snapshot','last','No reference snapshot yet')
print('GSA_MTA_BUS_RECORDED_PAIR_GEOMETRY_PASS')
assert(#blips==0 and player.account.race=='unchanged')
wagon.point=at(0,0)
print('GSA_MTA_BUS_TEMPORARY_SWEEP_LOG_PASS 24')


local function last_framing(...)
    ask_command(player,'snapshot','last',...)
end
last_framing('No reference snapshot yet')
ask_command(player,'snapshot','compare','No reference snapshot yet')
ask_command(player,'snapshot','bad','snapshot last to review it')
wagon.point=at(0,170)
ask(player,'snapshot','Simulated framing remembered','port-02 · right panorama face','No real obstructions, images or credit.')
wagon.forward={.8,-.6,0,0}; wagon.right={-.6,-.8,0,0}
ask(player,'preview','port-02 · left panorama face')
last_framing('10:00','E +0.0 m / N +170.0 m','port-02 · right panorama face')
local pivot_only=ask_command(player,'snapshot','compare','horizontal separation 0.0 m','both framings: port-02',
    'The wagon has not changed position','same point is not a wider baseline','no image quality or credit')
assert(not pivot_only:find('forward rays pass',1,true))
wagon.forward={-.8,.6,0,0}; wagon.right=nil
wagon.point=at(0,170.05)
ask_command(player,'snapshot','compare','both framings: port-02',
    'The smaller angle is under 5°','Move farther along the open lane')
wagon.forward={.8,-.6,0,0}; wagon.right={-.6,-.8,0,0}

wagon.point=at(0,175)
ask_command(player,'snapshot','compare','N +5.0 m','horizontal separation 5.0 m','both framings: port-02',
    '39.8° acute angle; forward rays pass the practice geometry check.')
local pair=GSA.bus_reference_sweep.practice_pair_angle
local first={origin={0,0,0},direction={0,1,0}}
local function second(degrees,sign)
    local a=math.rad(degrees)
    return {origin={1,0,0},direction={-math.sin(a)*sign,math.cos(a)*sign,0}}
end
assert(not pair({first},{second(4.9,1)}))
assert(math.abs(assert(pair({first},{second(5.1,1)}))-5.1)<1e-6)
assert(not pair({first},{second(30,-1)}))
assert(not pair({first},{first}))
print('GSA_MTA_BUS_PRACTICE_ACUTE_ANGLE_PASS 6')
local function reject(expected,a,b)
    local angle,reason=pair(a,b)
    assert(not angle and reason==expected, tostring(reason))
end
reject('insufficient_parallax',{first},{second(4.9,1)})
reject('behind_ray',{first},{second(30,-1)})
reject('coincident_views',{first},{first})
reject('missing_usable_reference_rays',{first},{})
reject('behind_ray',{first},{second(4.9,1),second(30,-1)})
reject('behind_ray',{first},{second(30,-1),second(4.9,1)})
assert(math.abs(assert(pair({first},{second(4.9,1),second(30,-1),second(5.1,1)}))-5.1)<1e-6)
print('GSA_MTA_BUS_PRACTICE_PAIR_DIAGNOSTICS_PASS 7')


-- Review a saved geometry pair without reading a new position or clock.
ask_command(player,'snapshot','pair','Remember two practice framings')
ask_command(player,'snapshot','second','Second simulated framing remembered','port-02')
wagon.point=at(0,230)
hour,minute=16,0
local get_clock,get_position=getTime,getElementPosition
getTime=function() error('Stored pair does not read the live clock') end
getElementPosition=function() error('Stored pair does not read a new position') end
local stored=ask_command(player,'snapshot','pair','Stored framings: 10:00 first and 10:00 second',
    'horizontal separation 5.0 m','39.8° acute angle','no image quality or credit')
assert(not stored:find('Closest unframed stop',1,true))
ask_command(visitor,'snapshot','pair','wagon you own')
getTime,getElementPosition=get_clock,get_position
ask_command(player,'snapshot','second','10:00 to before 16:00')
ask_command(player,'snapshot','pair','horizontal separation 5.0 m','39.8° acute angle')
hour,minute=10,0
wagon.point=at(0,170)
wagon.forward={-.8,.6,0,0}; wagon.right=nil
ask(player,'snapshot','Simulated framing remembered','port-02 · right panorama face')
ask_command(player,'snapshot','pair','Remember two practice framings')
wagon.forward={.8,-.6,0,0}; wagon.right={-.6,-.8,0,0}
print('GSA_MTA_BUS_STORED_FRAMING_PAIR_PASS')
wagon.point=at(0,0)
ask_command(player,'snapshot','compare','No modeled stop is visible in both framings.',
    'Only in remembered framing: port-02.',
    'Not framed in either view: port-01, port-03, waterfront-01, waterfront-02, waterfront-03.',
    'Closest unframed stop: port-01 centerline · E +0.0 m / N +130.0 m.',
    'No radar dot or route is set.')
wagon.point=at(0,130)
ask_command(player,'snapshot','compare','horizontal separation 40.0 m',
    'No modeled stop is visible in both framings.',
    'Only in remembered framing: port-02.', 'Only in current framing: port-01.',
    'Not framed in either view: port-03, waterfront-01, waterfront-02, waterfront-03.',
    'Closest unframed stop: port-03 centerline · E +0.0 m / N +80.0 m.')
print('GSA_MTA_BUS_FRAMING_GAPS_PASS 6')
wagon.point=at(170,0)
ask_command(player,'snapshot','compare','Only in current framing: waterfront-02.',
    'Closest unframed stop: waterfront-01 centerline · E -40.0 m / N +0.0 m.')
assert(#blips==0, 'Revisit guidance must not create a radar marker')
print('GSA_MTA_BUS_FRAMING_REVISIT_PASS 3')
wagon.point=at(0,170)
last_framing('10:00','E +0.0 m / N +170.0 m','port-02 · right panorama face')
ask_command(visitor,'snapshot','compare','wagon you own')
hour,minute=16,0
ask_command(player,'snapshot','compare','10:00 to before 16:00')
ask(player,'snapshot','10:00 to before 16:00')
hour,minute=15,59
wagon.point=at(2.251,170)
ask(player,'snapshot','Return to the modeled Bus Corridor lane')
ask_command(player,'snapshot','compare','Return to the modeled Bus Corridor lane')
last_framing('port-02 · right panorama face')
wagon.point=at(0,170)
ask(player,'snapshot','port-02 · left panorama face')
last_framing('15:59','port-02 · left panorama face')
ask_command(visitor,'snapshot','last','wagon you own')
ask_command(player,'record','clean','Temporary modeled sweep 1/24')
source=player; events.onPlayerLogout(); source=nil
last_framing('start first')
hour,minute=10,0; wagon.point=at(0,0); wagon.forward={-.8,.6,0,0}; wagon.right=nil
ask(player,'start','Modeled corner set')
ask(player,'review','No temporary modeled sweeps')
last_framing('No reference snapshot yet')
print('GSA_MTA_BUS_LAST_REFERENCE_FRAMING_PASS')
print('GSA_MTA_BUS_FRAMING_BASELINE_PASS')

waypoint(player,'port-02','opposite the sign','E +0.0 m, N +170.0 m','No route or capture is set.')
waypoint(player,'not-a-stop','port-01 to port-03','waterfront-01 to waterfront-03')
local valid_waypoints={
    {'port-01',0,130},{'port-02',0,170},{'port-03',0,210},
    {'waterfront-01',130,0},{'waterfront-02',170,0},{'waterfront-03',210,0},
}
for _,w in ipairs(valid_waypoints) do
    local delta=assert(A.waypoint_offset(frame,at(0,0),w[1]))
    assert(delta.east_m==w[2] and delta.north_m==w[3])
    local opposite=assert(A.to_reference(frame,at(w[2],w[3])))
    assert(GSA.bus_lane.contains(opposite))
end
local _,bad=A.waypoint_offset(frame,at(0,0),'port-04')
assert(bad=='unknown_bus_stop')
local _,bad_pos=A.waypoint_offset(frame,{0/0,0,0},'port-01')
assert(bad_pos=='invalid_route_sample')
wagon.point=at(1,130)
waypoint(player,'port-02','E -1.0 m, N +40.0 m')
wagon.point=at(210,2)
hour,minute=16,0
waypoint(player,'waterfront-03','E +0.0 m, N -2.0 m','No route or capture is set.')
ask(player,'check','window closed')
hour,minute=10,0; wagon.point=at(0,0)
print('GSA_MTA_BUS_LIVE_REFERENCE_WAYPOINTS_PASS')

local function mark(label,...)
    ask_command(player,'marker',label,...)
end
ask_command(visitor,'marker','port-01','wagon you own')
mark('not-a-stop','or clear')
assert(#blips==0)
for _,w in ipairs(valid_waypoints) do
    mark(w[1],'private practice radar dot','not a mapped San Andreas road')
    local blip=blips[#blips]
    assert(not blip.destroyed and blip.dimension==4)
    assert(#blips<2 or blips[#blips-1].destroyed)
    local tol=1e-9
    local expected=at(w[2],w[3])
    assert(math.abs(blip.x-expected[1])<tol and math.abs(blip.y-expected[2])<tol and math.abs(blip.z-3.2)<tol)
end
local retained=blips[#blips]
fail_dimension=true
mark('port-01','unavailable')
assert(blips[#blips].destroyed and not retained.destroyed)
fail_dimension=false
source=wagon; events.onElementDimensionChange(); source=nil
assert(retained.destroyed)
mark('port-02','private practice radar dot')
source=player; events.onPlayerVehicleExit(wagon); source=nil
assert(blips[#blips].destroyed)
mark('waterfront-02','private practice radar dot')
source=wagon; events.onElementDestroy(); source=nil
assert(blips[#blips].destroyed)
mark('waterfront-02','private practice radar dot')
mark('clear','Practice radar dot cleared')
assert(blips[#blips].destroyed)
mark('port-03','private practice radar dot')
source=player; events.onPlayerLogout(); source=nil
assert(blips[#blips].destroyed)
mark('port-03','start first')
ask(player,'start','Modeled corner set')
print('GSA_MTA_BUS_PRIVATE_RADAR_GUIDE_PASS')

local function guide(action,...)
    ask_command(player,'guide',action,...)
end
guide(nil,'guide start')
guide('start','point 1/7: port-03')
guide('start','guide clear before restarting')
guide('next','come within 4 m')
ask_command(player,'marker','port-02','guide clear before placing')
wagon.point=at(0,210)
hour,minute=16,0
guide('next','Wait for the practice lane')
hour,minute=10,0
wagon.point=at(2.251,210)
guide('next','Stay in the modeled lane')
wagon.point=at(0,210)
fail_dimension=true
guide('next','unavailable')
fail_dimension=false
guide(nil,'point 1/7: port-03')
guide('next','point 2/7: port-02')
wagon.point=at(0,170)
guide('next','point 3/7: port-01')
wagon.point=at(0,130)
guide('next','two modeled legs meet','point 4/7: corner')
wagon.point=at(0,0)
guide('next','point 5/7: waterfront-01')
wagon.point=at(130,0)
guide('next','point 6/7: waterfront-02')
wagon.point=at(170,0)
guide('next','point 7/7: waterfront-03')
wagon.point=at(210,0)
guide('next','Guided practice complete','No survey observations, campaign progress or rewards')
assert(blips[#blips].destroyed)
guide('next','guide start')
guide('start','point 1/7: port-03')
guide('clear','Guided practice cleared')
assert(blips[#blips].destroyed)
wagon.point=at(0,0)
print('GSA_MTA_BUS_GUIDED_ROUTE_PASS')
do
    local old_set,old_is,old_kill=setTimer,isTimer,killTimer
    local timer,fail_timer=nil,false
    setTimer=function(cb,ms,loops)
        assert(ms==500 and loops==0 and (not timer or timer.killed))
        if fail_timer then return false end
        timer={cb=cb};return timer
    end
    isTimer=function(t)return t and not t.killed end
    killTimer=function(t)assert(not t.killed);t.killed=true;return true end
    local function tick()
        local before=#lines
        timer.cb()
        local result=''
        for i=before+1,#lines do
            assert(lines[i][1]==player)
            result=result..' '..lines[i][2]
        end
        return result
    end
    guide('auto','guide start before guide auto')
    guide('start','point 1/7: port-03')
    fail_timer=true;guide('auto','timer unavailable');fail_timer=false
    guide('auto','Automatic guide running')
    guide('auto','already running')
    local first=blips[#blips]
    wagon.point=at(0,205.999);assert(tick()=='' and not first.destroyed)
    wagon.point=at(0,206);hour,minute=16,0;assert(tick()=='' and not first.destroyed)
    hour,minute=10,0;wagon.point=at(2.251,210);assert(tick()=='' and not first.destroyed)
    wagon.point=at(0,206)
    fail_dimension=true
    assert(tick():find('unavailable',1,true) and not first.destroyed)
    fail_dimension=false
    assert(tick():find('point 2/7: port-02',1,true) and first.destroyed)
    local second=blips[#blips]
    assert(tick()=='' and not second.destroyed)
    guide('pause','Automatic guide paused')
    assert(timer.killed and tick()=='' and not second.destroyed)
    guide('auto','Automatic guide running');local live=timer
    wagon.point=at(0,170);assert(tick():find('point 3/7',1,true))
    wagon.point=at(0,130);assert(tick():find('point 4/7',1,true))
    wagon.point=at(0,0);assert(tick():find('point 5/7',1,true))
    wagon.point=at(130,0);assert(tick():find('point 6/7',1,true))
    wagon.point=at(170,0);assert(tick():find('point 7/7',1,true))
    wagon.point=at(210,0);assert(tick():find('Guided practice complete',1,true) and live.killed)
    assert(tick()=='' and blips[#blips].destroyed)
    guide('start','point 1/7');guide('auto','Automatic guide running')
    local last=blips[#blips];local previous=player.account
    player.account={race='different'}
    assert(tick()=='' and timer.killed and last.destroyed)
    player.account=previous
    guide('clear','Guided practice cleared')
    guide('start','point 1/7');guide('auto','Automatic guide running')
    source=wagon;events.onElementDimensionChange();source=nil;assert(timer.killed and blips[#blips].destroyed)
    guide('auto','Automatic guide running')
    source=player;events.onPlayerVehicleExit(wagon);source=nil;assert(timer.killed)
    guide('auto','Automatic guide running')
    source=player;events.onPlayerWasted();source=nil;assert(timer.killed and blips[#blips].destroyed)
    guide('clear','Guided practice cleared')
    guide('start','point 1/7');guide('auto','Automatic guide running')
    source=player;events.onPlayerLogout();source=nil;assert(timer.killed and blips[#blips].destroyed)
    assert(tick()=='')
    wagon.point=at(0,0);ask(player,'start','Modeled corner set')
    setTimer,isTimer,killTimer=old_set,old_is,old_kill
    print('GSA_MTA_BUS_AUTO_GUIDE_PASS 18')
end




ask(player,'pose','heading 0.0°','not a GNSS estimate or a photo')
local function signal_examples()
    return {
        'not your current fix or campaign progress',
        'Open sky, moving forward (32/32): GNSS noise σ 1.5 m per coordinate; fresh heading.',
        'Partly blocked, moving forward (8/32): GNSS noise σ 6.0 m per coordinate; fresh heading.',
        'Mostly blocked, moving forward (3/32): GNSS unavailable; no fresh heading.',
        'Open sky, reversing (32/32): GNSS noise σ 1.5 m per coordinate; no fresh heading.',
        'Unverified sky (1/32 directions missing): no estimate; not a modeled signal loss.',
    }
end
local function verify_signals()
    local examples=signal_examples()
    ask(player,'signals',(table.unpack or unpack)(examples))
end
verify_signals()
ask(visitor,'signals','wagon you own')
ask(player,'rays','prepared Port stop, no images collected or campaign credit',
    'Same camera position: two photos still cannot resolve depth.',
    '0.30 m between views: the angle is below the shared 5° minimum.',
    '4.00 m between views: 33.7° convergence; 0.00 m ray separation.',
    'the stop shifts 1.29 m, but ray separation is unchanged.',
    'Check an independent surveyed point.')
ask(visitor,'rays','wagon you own')
local range_f=assert(io.open('tests/fixtures/hist-05-pair-range-lesson.json','rb'))
local range_fixture=assert(GSA.codec.decode(range_f:read('*a'))); range_f:close()
local range_run=GSA.bus_reconstruction_lesson.range_replay()
assert(GSA.codec.encode(range_run.truth_enu_m)==GSA.codec.encode(range_fixture.truth_enu_m))
assert(GSA.codec.encode(range_run.shots)==GSA.codec.encode(range_fixture.shots))
assert(#range_run.rows==#range_fixture.pairs)
for i,row in ipairs(range_run.rows) do
    local expected=range_fixture.pairs[i]
    assert(row.ids[1]==expected.ids[1] and row.ids[2]==expected.ids[2])
    for _,key in ipairs({'acute_angle_deg','held_out_error_m','ray_separation_m'}) do
        assert(math.abs(row[key]-expected[key])<1e-9,key)
    end
    for axis=1,3 do assert(math.abs(row.estimated_enu_m[axis]-expected.estimated_enu_m[axis])<1e-9) end
end
local before_range_blips=#blips
local before_range_account=GSA.codec.encode(player.account)
ask_command(player,'rays','range','synthetic target; no images collected or campaign credit',
    'A + B: 5.8° angle; 0.000 m separation; 0.345 m held-out error.',
    'A + C: 14.8° angle; 0.000 m separation; 0.750 m held-out error.',
    'B + C: 9.0° angle; 0.000 m separation; 1.006 m held-out error.',
    'no new pair ranking or mission gate.')
ask_command(visitor,'rays','range','wagon you own')
assert(#blips==before_range_blips and GSA.codec.encode(player.account)==before_range_account)
print('GSA_MTA_BUS_PAIR_RANGE_LESSON_PASS')
local returned=GSA.bus_reconstruction_lesson.examples()
returned[1]='tampered local presentation'
assert(GSA.bus_reconstruction_lesson.examples()[1]~=returned[1])
ask(player,'accuracy','prepared coordinates, no delivery or campaign credit',
    '2 matched surveyed points: not enough to report RMSE',
    '3D RMSE 6.00 m. Meets the 6 m limit.',
    '3D RMSE 6.71 m. Fails, even with every stop imaged.',
    'Keep surveyed check points out of the fit.')
ask(visitor,'accuracy','wagon you own')
print('GSA_MTA_BUS_INDEPENDENT_CHECK_LESSON_PASS')
ask(player,'stops','prepared photos, no delivery or campaign credit',
    'Two views per stop: 12/12 selected photos valid; 6/6 stops reconstructed.',
    'Leave out one Waterfront 03 view: 11/11 selected photos valid; 5/6 stops reconstructed.',
    'Recollect a second view of Waterfront 03.')
ask(visitor,'stops','wagon you own')
local complete,short=GSA.bus_reconstruction_lesson.stop_replay(false),GSA.bus_reconstruction_lesson.stop_replay(true)
assert(complete.image_scope.valid_image_fraction==1 and short.image_scope.valid_image_fraction==1)
assert(complete.image_scope.valid_image_fraction_passed and short.image_scope.valid_image_fraction_passed)
assert(complete.reconstructed_count==6 and short.reconstructed_count==5 and #short.rows==6)
for i,truth in ipairs(GSA.bus_lane.reference_stops()) do
    local full=complete.rows[i]
    local filtered=short.rows[i]
    assert(full.id==truth.id and filtered.id==truth.id)
    assert(full.result and full.result.confirmed==nil and full.result.receipt==nil)
    for j=1,3 do assert(math.abs(full.result.enu_m[j]-truth.center_enu_m[j])<1e-8) end
    if i<6 then
        assert(GSA.codec.encode(full.result)==GSA.codec.encode(filtered.result))
    else
        assert(truth.id=='bus_stop_waterfront_03' and filtered.result==nil and filtered.reason=='reference_face_not_selected')
    end
end
print('GSA_MTA_BUS_SIX_STOP_COVERAGE_LESSON_PASS')
print('GSA_MTA_BUS_RECONSTRUCTION_LESSON_PASS')


wagon.forward={0.6,0.8,0,0}; wagon.right={0.8,-0.6,0,0}
ask(player,'pose','heading 90.0°','velocity E +0.00')
wagon.forward={-0.8,0.6,0,0}; wagon.right=nil
wagon.point=at(2.25,130)
ask(player,'check','inside the modeled lane')
wagon.point=at(2.251,130)
ask(player,'check','outside the modeled lane')
wagon.point=at(209,2)
hour,minute=15,59
ask(player,'check','inside the modeled lane','window open')
hour,minute=16,0
ask(player,'check','inside the modeled lane','window closed')
verify_signals() -- The fixed lesson is not a capture attempt.

wagon.dimension=5; ask(player,'check','outdoors'); wagon.dimension=4
player.vehicle,player.owned=wrong,wrong
ask(player,'check','original wagon and dimension')
ask(player,'signals','original wagon and dimension')
player.vehicle,player.owned=wagon,wagon
source=player; events.onPlayerLogout(); source=nil
ask(player,'check','start first')
ask(player,'start','Modeled corner set')
ask(player,'cancel','Modeled lane cleared')
ask(player,'check','start first')
assert(player.account.race=='unchanged' and visitor.account.race=='other')
print('GSA_MTA_BUS_LANE_OWNED_WAGON_PRACTICE_PASS')
print('GSA_MTA_BUS_SIGNAL_LESSON_PASS')

-- Clear only the two ephemeral reference observations. Keep the modeled
-- corner, the same guide dot, and ownership boundaries even at closing time.
hour,minute=10,0
wagon.point=at(0,0); wagon.forward={-.8,.6,0,0}; wagon.right=nil
ask(player,'start','Modeled corner set')
ask_command(player,'guide','start','Practice point 1/7: port-03')
local active_guide_dot=blips[#blips]
local blips_before_clear=#blips
wagon.point=at(0,170)
ask(player,'snapshot','Simulated framing remembered')
wagon.forward={.8,-.6,0,0}; wagon.right={-.6,-.8,0,0}; wagon.point=at(0,175)
ask_command(player,'snapshot','second','Second simulated framing remembered')
ask_command(player,'snapshot','pair','39.8° acute angle')
ask_command(player,'record','clean','Temporary modeled sweep 1/24')
hour,minute=16,0
local clock_before_clear, position_before_clear=getTime,getElementPosition
getTime=function() error('Clearing remembered framings does not sample time') end
getElementPosition=function() error('Clearing remembered framings does not read position') end
ask_command(visitor,'snapshot','clear','wagon you own')
ask_command(visitor,'review','clear','wagon you own')
ask_command(player,'review','clear','Temporary sweep log cleared')
ask(player,'review','No temporary modeled sweeps')
ask_command(player,'snapshot','pair','39.8° acute angle')
ask_command(player,'snapshot','clear','Practice framings cleared.','radar guide are unchanged')
ask_command(player,'snapshot','clear','No practice framings to clear')
last_framing('No reference snapshot yet')
ask_command(player,'snapshot','pair','Remember two practice framings')
ask_command(player,'snapshot','second','Remember the first framing')
ask_command(player,'snapshot','compare','No reference snapshot yet')
getTime,getElementPosition=clock_before_clear,position_before_clear
assert(#blips==blips_before_clear and not active_guide_dot.destroyed)
ask(player,'guide','Practice point 1/7: port-03','window closed')
ask(player,'check','inside the modeled lane','window closed')
hour,minute=10,0
ask(player,'snapshot','Simulated framing remembered')
last_framing('N +175.0 m')
ask(player,'cancel','Modeled lane cleared')
assert(active_guide_dot.destroyed)
print('GSA_MTA_BUS_PRACTICE_FRAMING_CLEAR_PASS 4')


-- Independent projection of the expected rotated basis, including tilt,
-- MTA-unit scaling, no translation in vectors and the 180-degree branch.
local M,S=GSA.bus_wagon_motion,GSA.science
local function near(a,b)
    for i=1,3 do assert(math.abs(a[i]-b[i])<1e-8,tostring(a[i])..' vs '..tostring(b[i])) end
end
local level={{.6,.8,0},{-.8,.6,0},{0,0,1},at(0,0)}
local sample=assert(M.read(frame,level,{-.026,.032,.01},36000))
near(sample.position_enu_m,{500900,7400900,100.2})
near(sample.velocity_enu_mps,{.5,2,.5})
near(S.rotate(sample.body_to_map_xyzw,{0,1,0}),{0,1,0})
local turn={{-.6,-.8,0},{.8,-.6,0},{0,0,1},at(10,2)}
local back=assert(M.read(frame,turn,{0,0,0},36000))
near(S.rotate(back.body_to_map_xyzw,{0,1,0}),{0,-1,0})
assert(math.abs(back.heading_cw_from_north_rad-math.pi)<1e-8)
local c,t=math.cos(.28),math.sin(.28)
local bank={{.6*c,.8*c,-t},{-.8,.6,0},{.6*t,.8*t,c},at(0,0)}
local body=assert(M.read(frame,bank,{0,0,0},36000))
near(S.rotate(body.body_to_map_xyzw,{1,0,0}),{c,0,-t})
near(S.rotate(body.body_to_map_xyzw,{0,0,1}),{t,0,c})
local climb={{.6,.8,0},{-.8*c,.6*c,t},{.8*t,-.6*t,c},at(0,0)}
local raised=assert(M.read(frame,climb,{0,0,0},36000))
assert(math.abs(raised.pitch_rad-.28)<1e-8)
near(S.rotate(raised.body_to_map_xyzw,{0,1,0}),{0,c,t})
level[3][3]=-1
assert(not M.read(frame,level,{0,0,0},36000))
assert(not M.read(frame,bank,{false,0,0},36000) and not M.read(frame,bank,{0,0,0},86400))
print('GSA_MTA_BUS_WAGON_PHYSICAL_POSE_PASS')



-- Automatic timed rehearsal uses elapsed host ticks, never game minutes,
-- never invents missed samples, and cannot survive a stopped session.
do
    local now,timer=1000,nil
    local fail_timer=false
    function getTickCount() return now end
    function setTimer(callback,interval,repeats)
        assert(interval==500 and repeats==0)
        if fail_timer then return false end
        assert(not timer or timer.killed)
        timer={callback=callback};return timer
    end
    function isTimer(t) return type(t)=='table' and not t.killed end
    function killTimer(t) assert(isTimer(t));t.killed=true;return true end
    local function advance(ms)
        now=now+ms
        timer.callback() -- explicitly including a stale queued callback
    end
    ask(player,'cancel','Modeled lane cleared')
    hour,minute=10,0
    wagon.point=at(0,0);wagon.forward={-.8,.6,0,0};wagon.right=nil;wagon.up=1;wagon.vx=0
    player.vehicle,player.owned,player.seat=wagon,wagon,0
    wagon.dimension,player.dimension,wagon.interior,player.interior=4,4,0,0
    ask(player,'start','Modeled corner set')
    wagon.point=at(0,170)
    ask_command(visitor,'timed','start','wagon you own')
    fail_timer=true
    ask_command(player,'timed','start','timer unavailable')
    fail_timer=false
    ask_command(player,'timed','start','2 Hz (500 ms)','missed callbacks not backfilled')
    ask_command(player,'timed','start','already running')
    advance(499)
    ask_command(player,'timed','status','running; 0/24')
    advance(1)
    ask_command(player,'timed','status','running; 1/24')
    advance(0)
    hour,minute=10,1
    advance(0)
    ask_command(player,'timed','status','running; 1/24')
    wagon.point=at(0,174)
    advance(2000)
    ask_command(player,'timed','status','running; 2/24')
    check_packet(player,'1',.5,36000,1,'0.500 s; game clock is separate')
    check_packet(player,'2',2.5,36060,1,'2.500 s; game clock is separate')
    print('GSA_MTA_BUS_PLAYER_PACKET_PREVIEW_PASS 3')
    print('GSA_MTA_BUS_PLAYER_PACKET_FACE_DIAGNOSTICS_PASS 3')
    ask_command(player,'record','clean','Stop timed practice')
    ask_command(player,'review','geometry','port-02: modeled pair','1/6 stops')
    ask_command(player,'timed','stop','temporary sweeps remain')
    local stale=timer
    assert(stale.killed)
    ask_command(player,'timed','start','started')
    now=now+500;stale.callback()
    ask_command(player,'timed','status','running; 2/24')
    timer.callback()
    ask_command(player,'timed','status','running; 3/24')
    hour,minute=16,0;advance(500)
    assert(timer.killed)
    ask_command(player,'timed','status','stopped; 3/24')
    ask_command(player,'timed','start','inside the open modeled lane')
    hour,minute=10,0
    ask_command(player,'timed','start','started')
    wagon.point=at(10,174);advance(500)
    assert(timer.killed)
    ask_command(player,'timed','status','stopped; 3/24')
    wagon.point=at(0,174)
    ask_command(player,'timed','start','started')
    now=now-1;timer.callback()
    assert(timer.killed)
    ask_command(player,'timed','status','stopped; 3/24')
    ask_command(player,'timed','start','started')
    source=player;events.onPlayerVehicleExit(wagon);source=nil
    assert(timer.killed)
    ask_command(player,'timed','status','stopped; 3/24')
    ask_command(player,'timed','start','started')
    local old=player.account;local messages=#lines
    player.account={other=true};advance(500)
    assert(timer.killed and #lines==messages)
    player.account=old
    ask_command(player,'timed','status','stopped; 3/24')
    ask_command(player,'timed','start','started')
    player.dead=true;advance(500);assert(timer.killed);player.dead=false
    ask_command(player,'timed','start','started')
    source=player;events.onPlayerWasted();source=nil;assert(timer.killed)
    ask_command(player,'timed','start','started')
    source=wagon;events.onElementDimensionChange();source=nil
    assert(timer.killed)
    ask_command(player,'timed','start','started')
    for _=4,24 do advance(500) end
    assert(timer.killed)
    ask_command(player,'timed','status','stopped; 24/24')
    ask_command(player,'timed','start','log is full')
    ask_command(player,'review','clear','Temporary sweep log cleared')
    ask_command(player,'timed','start','started')
    ask_command(player,'review','clear','Temporary sweep log cleared')
    assert(timer.killed)
    ask_command(player,'timed','status','stopped; 0/24')
    ask_command(player,'timed','start','started')
    source=player;events.onPlayerLogout();source=nil
    assert(timer.killed)
    ask(player,'check','start first')
    assert(player.account.race=='unchanged' and visitor.account.race=='other')
    print('GSA_MTA_BUS_TIMED_REHEARSAL_PASS 24')
end


-- Real MTA visual-marker API boundary: the six projected original sign
-- centres are separate from the opposite lane-centre radar waypoints.
do
    local created={}
    local fail_at,fail_dim_at,switch_at=nil,nil,nil
    local account=player.account
    local original_dimension=setElementDimension
    function createMarker(x,y,z,kind,size,r,g,b,a,visible_to)
        assert(kind=='corona' and size==0.8 and r==95 and g==215 and b==235 and a==180 and visible_to==player)
        if fail_at and #created+1==fail_at then return false end
        local marker={x=x,y=y,z=z,visible_to=visible_to,index=#created+1}
        created[#created+1]=marker
        if switch_at and #created==switch_at then player.account={other=true} end
        return marker
    end
    setElementDimension=function(marker,dimension)
        if marker.index and marker.index==fail_dim_at then return false end
        return original_dimension(marker,dimension)
    end
    local function active()
        local n=0
        for _,marker in ipairs(created) do if not marker.destroyed then n=n+1 end end
        return n
    end
    hour,minute=10,0
    wagon.point=at(0,0);wagon.forward={-.8,.6,0,0};wagon.right=nil;wagon.up=1;wagon.vx=0
    player.vehicle,player.owned,player.seat=wagon,wagon,0
    wagon.dimension,player.dimension,wagon.interior,player.interior=4,4,0,0
    ask(player,'start','Modeled corner set')
    ask_command(visitor,'targets','show','wagon you own')
    assert(active()==0)
    ask_command(player,'targets','status','hidden')
    fail_at=3
    ask_command(player,'targets','show','no partial target set kept')
    assert(#created==2 and active()==0)
    fail_at=nil;fail_dim_at=5
    ask_command(player,'targets','show','no partial target set kept')
    assert(#created==5 and active()==0)
    fail_dim_at=nil
    ask_command(player,'guide','start','Practice point 1/7')
    local guide=blips[#blips]
    ask_command(player,'targets','show','Six private modeled sign-centre targets shown','6 m off the lane','2 m above','no real stops')
    assert(active()==6 and #created==11 and not guide.destroyed)
    local labels={'port-01','port-02','port-03','waterfront-01','waterfront-02','waterfront-03'}
    local expected=GSA.bus_lane.reference_stops()
    for i,label in ipairs(labels) do
        local marker=created[5+i]
        local target=assert(A.stop_world(frame,label))
        assert(marker.dimension==4 and marker.visible_to==player)
        -- The live frame was set at at(0,0), whose z is 3.2, not 3.
        assert(math.abs(marker.x-target[1])<1e-9 and math.abs(marker.y-target[2])<1e-9
            and math.abs(marker.z-target[3]-.2)<1e-9)
        local ref=A.to_reference(frame,target)
        assert(math.abs(ref[1]-expected[i].center_enu_m[1])<1e-9 and math.abs(ref[2]-expected[i].center_enu_m[2])<1e-9
            and math.abs(ref[3]-expected[i].center_enu_m[3])<1e-9)
    end
    assert(not A.stop_world(frame,'not-a-stop') and not A.stop_world({},'port-01'))
    ask_command(player,'targets','show','already shown');assert(#created==11)
    ask_command(player,'targets','status','are shown')
    ask_command(visitor,'targets','clear','cleared');assert(active()==6)
    ask_command(player,'targets','clear','cleared');assert(active()==0 and not guide.destroyed)
    ask_command(player,'targets','show','shown')
    -- Removing one marker externally retires the entire private set.
    local lost=created[#created];lost.destroyed=true;source=lost;events.onElementDestroy();source=nil
    assert(active()==0)
    ask_command(player,'targets','show','shown')
    source=wagon;events.onElementDimensionChange();source=nil;assert(active()==0)
    ask_command(player,'targets','show','shown')
    source=player;events.onPlayerVehicleExit(wagon);source=nil;assert(active()==0)
    ask_command(player,'targets','show','shown')
    source=player;events.onPlayerWasted();source=nil;assert(active()==0)
    ask_command(player,'targets','show','shown')
    source=player;events.onPlayerLogout();source=nil;assert(active()==0)
    ask(player,'check','start first')
    assert(player.account==account and account.race=='unchanged' and visitor.account.race=='other')
    ask(player,'start','Modeled corner set')
    switch_at=#created+2
    local before_messages=#lines
    handlers.gsabuslane(player,'gsabuslane','targets','show')
    assert(active()==0 and #lines==before_messages and player.account~=account)
    player.account=account;switch_at=nil
    ask_command(player,'targets','show','shown')
    ask_command(player,'targets','clear','cleared');assert(active()==0)
    ask(player,'cancel','Modeled lane cleared')
    setElementDimension=original_dimension
    print('GSA_MTA_BUS_PRIVATE_SIGN_TARGETS_PASS 6')
end

do
    local guest={account={guest=true},seat=nil}
    local before=#blips
    local text=ask_command(guest,'unload','en','Original fictional Old Center','office_entry','unload_point','unload_point_north','wifi_zone_office',
        '500440 / N 7400440 / U 100.5','650.54 m horizontally','10.000 m passes, 10.001 m fails','hypothetical','no native marker')
    assert(not text:find('Modeled corner set',1,true))
    ask_command(guest,'unload','pt','Centro Antigo','Descarga norte','650.54 m na horizontal','10,000 m passa, 10,001 m falha','hipotética')
    ask_command(guest,'unload',nil,'Original fictional Old Center')
    ask_command(guest,'unload','es','unload [en|pt]')
    local start=#lines
    handlers.gsabuslane(guest,'gsabuslane','unload','en','extra')
    assert(#lines==start+1 and lines[#lines][2]:find('unload [en|pt]',1,true))
    assert(#blips==before and guest.account.guest)
    print('GSA_MTA_BUS_ORIGINAL_UPLOAD_LESSON_PASS 2 5')
end

do
    local R=GSA.bus_capture_readiness
    local rows={
        {'mounted-moving','car',3600,0.016666666666666666,{0.2,0,0},3599.983333333333},
        {'mounted-still','car',20,0.5,{0,0,0},20},
        {'mounted-vertical-only','car',20,0.5,{0,0,1},20},
        {'reverse','car',20,0.25,{-0.4,0,0},19.75},
        {'diagonal','car',20,0.25,{0.3,0.4,0},19.75},
        {'walking-does-not-drain','on_foot',20,0.5,{0.5,0,0},20},
        {'exact-motion-epsilon','car',20,0.25,{1e-9,0,0},20},
        {'above-motion-epsilon','car',20,0.25,{1.01e-9,0,0},19.75},
        {'below-motion-epsilon','car',20,0.25,{9.9e-10,0,0},20},
        {'exhaustion-clamps','car',0.1,0.25,{0.5,0,0},0},
        {'subnanosecond-clamps','car',0.2500000005,0.25,{0.5,0,0},0},
        {'no-refill-at-zero','car',0,0.25,{0.5,0,0},0},
        {'kombi-moving','kombi',3600,0.25,{0.5,0,0},3599.75},
        {'pickup-moving','pickup',4200,0.25,{0.5,0,0},4199.75},
        {'van-moving','van',5400,0.25,{0.5,0,0},5399.75}
    }
    for _,v in ipairs(rows) do
        assert(math.abs(assert(R.mounted_autonomy_step(v[2],v[3],v[4],v[5]))-v[6])<1e-10,v[1])
    end
    for _,p in ipairs({{'car',3600,1600},{'kombi',3600,4000},{'pickup',4200,8000},{'van',5400,16000}}) do
        local r=assert(R.profile_resources(p[1]));assert(r.autonomy_s==p[2] and r.capacity_units==p[3])
        r.autonomy_s=0;assert(R.profile_resources(p[1]).autonomy_s==p[2])
    end
    assert(not R.mounted_autonomy_step('car',20,0,{1,0,0}))
    assert(not R.mounted_autonomy_step('car',20,1,{math.huge,0,0}))
    assert(not R.mounted_autonomy_step('not_a_mode',20,1,{1,0,0}))
    assert(not R.mounted_autonomy_step('car',-1,1,{1,0,0}))
    lines={};handlers.gsabusautonomy(visitor,'gsabusautonomy','en')
    local en='';for _,line in ipairs(lines) do assert(line[1]==visitor);en=en..line[2]..'\n' end
    assert(en:find('3600 s initial autonomy',1,true) and en:find('19.75 s',1,true) and en:find('20.00 s',1,true))
    lines={};handlers.gsabusautonomy(visitor,'gsabusautonomy','pt')
    local pt='';for _,line in ipairs(lines) do assert(line[1]==visitor);pt=pt..line[2]..'\n' end
    assert(pt:find('3600 s',1,true) and pt:find('19,75 s',1,true) and pt:find('20,00 s',1,true))
    print('GSA_MTA_BUS_MOUNTED_AUTONOMY_PASS 15 4 4 2')
end
