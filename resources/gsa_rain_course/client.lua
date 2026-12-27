-- Optional local terrain kit. No server events, camera or player changes.
-- The caller must already have secured a private outdoor instance.
local assets = 'assets/gsa_rain_course'
local anchor_m = 150
local tolerance = 0.001
-- Offsets from the original HIST-08 course surface fixture. Use
-- interior/exterior samples with a margin, not exact float32 edges.
local witness = {
    west={50,0.04}, middle={150,0.08}, east={250,0.12},
    west_end={-14.90,0,-15.10}, east_end={314.90,0,315.10},
}
local active
local atan2 = math.atan2 or math.atan
local unpack = table.unpack or unpack

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

local function release(state)
    if state.object and isElement(state.object) then destroyElement(state.object) end
    if state.model then engineFreeModel(state.model) end
    if state.dff and isElement(state.dff) then destroyElement(state.dff) end
    if state.col and isElement(state.col) then destroyElement(state.col) end
end

function unmountRainCourse()
    if not active then return false end
    local old=active
    active=nil
    release(old)
    return true
end

local function point(p)
    return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3])
end

function mountRainCourse(west,east,north,dimension)
    if active then return false,'already_mounted' end
    if not point(west) or not point(east) or not point(north) or not finite(dimension)
            or dimension%1~=0 or dimension<1 or dimension>65535
            or getElementDimension(localPlayer)~=dimension or getElementInterior(localPlayer)~=0 then
        return false,'invalid_private_placement'
    end
    local wx,wy,wz=west[1],west[2],west[3]
    local dx,dy=east[1]-wx,east[2]-wy
    local length=math.sqrt(dx*dx+dy*dy)
    if not finite(length) or math.abs(length-300)>tolerance or math.abs(east[3]-wz)>tolerance then
        return false,'invalid_course_anchors'
    end
    local ex,ey=dx/length,dy/length
    local nx,ny=north[1]-wx+4*ey,north[2]-wy-4*ex
    if math.sqrt(nx*nx+ny*ny)>tolerance or math.abs(north[3]-wz)>tolerance then
        return false,'invalid_course_anchors'
    end
    local x,y=wx+anchor_m*ex,wy+anchor_m*ey
    if not finite(x) or not finite(y) then return false,'invalid_course_anchors' end
    local state={}
    local function fail(reason)
        release(state)
        return false,reason
    end
    state.model=engineRequestModel('object')
    if not state.model then return false,'allocation_failed' end
    -- The engine requires collision before render geometry. No TXD is used.
    state.col=engineLoadCOL(assets..'.col')
    if not state.col or not engineReplaceCOL(state.col,state.model) then return fail('collision_failed') end
    state.dff=engineLoadDFF(assets..'.dff')
    if not state.dff or not engineReplaceModel(state.dff,state.model) then return fail('model_failed') end
    if not engineSetModelLODDistance(state.model,185) then return fail('lod_failed') end
    state.object=createObject(state.model,x,y,wz,0,0,math.deg(atan2(ey,ex)))
    if not state.object or not setElementDimension(state.object,dimension)
        or not setElementFrozen(state.object,true) then return fail('placement_failed') end
    state.frame={wx,wy,wz,ex,ey,dimension}
    active=state
    return state.object
end

-- On-demand diagnostic for a real client. It neither moves the player
-- nor enables capture. Stock terrain or another object never passes.
function inspectRainCourse(section)
    local probe=type(section)=='string' and witness[section]
    if not probe then return false,'unknown_section' end
    local state=active
    if not state or not isElement(state.object) then return false,'not_mounted' end
    local wx,wy,wz,ex,ey,dimension=unpack(state.frame)
    if getElementDimension(localPlayer)~=dimension or getElementInterior(localPlayer)~=0 then
        return false,'outside_course'
    end
    local px,py,pz=getElementPosition(localPlayer)
    local cx,cy=wx+probe[1]*ex,wy+probe[1]*ey
    if not finite(px) or not finite(py) or not finite(pz)
            or (px-cx)^2+(py-cy)^2+(pz-wz)^2>25^2 then return false,'too_far' end
    if not isElementStreamedIn(state.object) then return false,'not_streamed' end
    local function cast(east,north,relative)
        local x,y=wx+east*ex-north*ey,wy+east*ey+north*ex
        local hit,_,_,z,element=processLineOfSight(x,y,wz+0.75,x,y,wz-0.35,
            false,false,false,true,false)
        if relative==nil then
            if hit then return false,'unexpected_surface' end
            return true
        end
        if not hit then return false,'missing_surface' end
        if element~=state.object then return false,'wrong_surface' end
        if not finite(z) or math.abs(z-(wz+relative))>0.01 then return false,'height_mismatch' end
        return true,z-wz
    end
    local present,top=cast(probe[1],0,probe[2])
    if not present then return false,top end
    local pass,check
    if probe[3] then
        pass,check=cast(probe[3],0,nil)
    else
        -- The deck beside each pad must not share the pad height.
        pass,check=cast(probe[1],2,0)
    end
    if not pass then return false,check end
    return {section=section,surface_up_m=top,adjacent_deck_up_m=check,
        verified_outside_end=probe[3]~=nil}
end

-- Check the actual driver's local deck hit against the original authored
-- surface. This is presentation and collision evidence only, not LiDAR
-- acquisition, a survey clock, traffic permission, or a campaign receipt.
function inspectRainCourseDriver(expected)
    local state=active
    if not state or not isElement(state.object) then return false,'not_mounted' end
    if expected~=state.object then return false,'mount_changed' end
    local wx,wy,wz,ex,ey,dimension=unpack(state.frame)
    if getElementDimension(localPlayer)~=dimension or getElementInterior(localPlayer)~=0 then
        return false,'outside_course'
    end
    local vehicle=getPedOccupiedVehicle(localPlayer)
    if not vehicle or not isElement(vehicle) or getVehicleOccupant(vehicle,0)~=localPlayer
        or getElementDimension(vehicle)~=dimension or getElementInterior(vehicle)~=0 then return false,'driver_required' end
    if not isElementStreamedIn(state.object) then return false,'not_streamed' end
    local x,y,z=getElementPosition(vehicle)
    if not point({x,y,z}) then return false,'invalid_vehicle_position' end
    local dx,dy=x-wx,y-wy
    local east,north=dx*ex+dy*ey,-dx*ey+dy*ex
    if not finite(east) or not finite(north) or math.abs(z-wz)>3 then return false,'invalid_vehicle_position' end
    if east< -15 or east>315 or math.abs(north)>6.75 then return false,'outside_paved_course' end
    -- Native float32 collision cannot certify the exact analytical edge.
    -- Do not report a mismatched panel/deck datum from a boundary sample.
    local edge=.005
    if east< -15+edge or east>315-edge or math.abs(north)>6.75-edge then return false,'near_surface_edge' end
    local top,id=0,'RainSurveyRoad'
    for index,panel in ipairs({{50,.04},{150,.08},{250,.12}}) do
        local de,dn=math.abs(east-panel[1]),math.abs(north)
        if (math.abs(de-1)<edge and dn<=1+edge) or (math.abs(dn-1)<edge and de<=1+edge) then
            return false,'near_surface_edge'
        end
        if de<=1 and dn<=1 then top,id=panel[2],'RainCheckPanel'..(index-1);break end
    end
    local hit,_,_,height,object=processLineOfSight(x,y,wz+.75,x,y,wz-.35,false,false,false,true,false)
    if not hit then return false,'missing_surface' end
    if object~=state.object then return false,'wrong_surface' end
    if not finite(height) or math.abs(height-(wz+top))>.01 then return false,'height_mismatch' end
    local measured=height-wz
    return {source='local_driver_surface_not_lidar',surface_id=id,east_offset_m=east,north_offset_m=north,
        surface_up_m=measured,expected_up_m=top,up_error_m=measured-top,
        in_lane_at_top=east>=-8 and east<=308 and math.abs(north)<=2 and (99.65+measured)>98 and (99.65+measured)<103}
end
-- Ideal range geometry calculated from the local driver pose, deliberately
-- not the original noisy synthetic observation or an estimated trajectory.
-- The actual driver must already have a verified surface hit.
function inspectRainCourseStation(expected)
    local vehicle=getPedOccupiedVehicle(localPlayer)
    local surface,why=inspectRainCourseDriver(expected)
    if not surface then return false,why end
    local state=active
    local wx,wy,wz,ex,ey,dimension=unpack(state.frame)
    if not vehicle or getPedOccupiedVehicle(localPlayer)~=vehicle or not isElement(vehicle)
        or getVehicleOccupant(vehicle,0)~=localPlayer or getElementDimension(vehicle)~=dimension
        or getElementInterior(vehicle)~=0 then return false,'driver_required' end
    local matrix=getElementMatrix(vehicle,false)
    if type(matrix)~='table' or type(matrix[2])~='table' or type(matrix[4])~='table' then return false,'invalid_driver_pose' end
    local forward,position=matrix[2],matrix[4]
    if not point({forward[1],forward[2],forward[3]}) or not point({position[1],position[2],position[3]}) then
        return false,'invalid_driver_pose'
    end
    local px,py,pz=getElementPosition(vehicle)
    if not point({px,py,pz}) or math.abs(px-position[1])>.001 or math.abs(py-position[2])>.001
        or math.abs(pz-position[3])>.001 then return false,'driver_pose_changed' end
    local dx,dy=position[1]-wx,position[2]-wy
    local e,n,u=dx*ex+dy*ey,-dx*ey+dy*ex,position[3]-wz
    if not point({e,n,u}) or math.abs(e-surface.east_offset_m)>.001 or math.abs(n-surface.north_offset_m)>.001 then
        return false,'driver_pose_changed'
    end
    local fe,fn=forward[1]*ex+forward[2]*ey,-forward[1]*ey+forward[2]*ex
    local norm=math.sqrt(fe*fe+fn*fn)
    if not finite(norm) or norm<.0001 or math.abs(norm*norm+forward[3]^2-1)>1e-4 then return false,'invalid_driver_heading' end
    -- Original nearest 10 m station uses ties-to-even. Clamp to 0..30.
    local value=e/10
    local low=math.floor(value)
    local frac=value-low
    local station=math.max(0,math.min(30,low+((frac>.5 or (frac==.5 and low%2~=0)) and 1 or 0)))
    local oe=station*10
    local on,ou=3.8,100-99.65
    fe,fn=fe/norm*.8,fn/norm*.8
    local function distances(side)
        local a,b,c=e+side*fe,n+side*fn,u
        local function range(be,bn,bu) return math.sqrt((a-be)^2+(b-bn)^2+(c-bu)^2) end
        return {origin=range(oe,on,ou),east=range(oe+4,on,ou),
                north=range(oe,on-7.6,ou),up=range(oe,on,ou+4)}
    end
    local front,rear=distances(1),distances(-1)
    for _,row in ipairs({front,rear}) do
        for _,range in pairs(row) do if not finite(range) or range<=0 or range>=25 then return false,'range_outside_model' end end
    end
    return {source='ideal_local_driver_geometry_not_observation',station=station,
        front=front,rear=rear,antenna_baseline_m=1.6}
end
-- Recover the center and yaw from the two ideal range rows only. The
-- private asset kit is independent of the server's canonical solver; an
-- integration test compares this local-frame result to that solver.
-- Never use this ideal round trip as observed navigation or mission credit.
local function solveLocalRanges(packet)
    if type(packet)~='table' then return false,'invalid_ideal_station' end
    local station=packet.station
    if not finite(station) or station%1~=0 or station<0 or station>30 then
        return false,'invalid_ideal_station'
    end
    local function locate(row)
        if type(row)~='table' then return nil end
        for _,key in ipairs({'origin','east','north','up'}) do
            if not finite(row[key]) or row[key]<=0 or row[key]>=25 then return nil end
        end
        local squared=row.origin*row.origin
        local function component(value,offset)
            return (squared-value*value+offset*offset)/(2*offset)
        end
        return {station*10+component(row.east,4),
            3.8+component(row.north,-7.6),100-99.65+component(row.up,4)}
    end
    local f,r=locate(packet.front),locate(packet.rear)
    if not f or not r then return false,'invalid_ideal_ranges' end
    local e,n,u=f[1]-r[1],f[2]-r[2],f[3]-r[3]
    local baseline=math.sqrt(e*e+n*n+u*u)
    if baseline<1.5 or baseline>1.7 then return false,'inconsistent_ideal_baseline' end
    return {station=station,
        east_offset_m=(f[1]+r[1])/2,north_offset_m=(f[2]+r[2])/2,
        up_offset_m=(f[3]+r[3])/2,heading_rad=atan2(n,e),recovered_baseline_m=baseline}
end

function inspectRainCourseRoundtrip(expected)
    local packet,why=inspectRainCourseStation(expected)
    if not packet then return false,why end
    if type(packet)~='table' or packet.source~='ideal_local_driver_geometry_not_observation' then
        return false,'invalid_ideal_station'
    end
    local result,reason=solveLocalRanges(packet)
    if not result then return false,reason end
    result.source='ideal_local_range_roundtrip_not_navigation'
    return result
end

-- The original simulator's deterministic millimetric range perturbation.
-- The operator supplies a teaching tick; this is not a live survey clock.
-- No capture, stream, server event, recorded pose, or campaign state.
function inspectRainCourseSynthetic(expected,tick)
    if not finite(tick) or tick%1~=0 or tick<0 or tick>=2^43 then return false,'invalid_synthetic_tick' end
    local ideal,why=inspectRainCourseStation(expected)
    if not ideal then return false,why end
    if type(ideal)~='table' or ideal.source~='ideal_local_driver_geometry_not_observation' then
        return false,'invalid_ideal_station'
    end
    local packet={station=ideal.station,front={},rear={}}
    for index,side in ipairs({'front','rear'}) do
        if type(ideal[side])~='table' then return false,'invalid_ideal_ranges' end
        for i,key in ipairs({'origin','east','north','up'}) do
            local range=ideal[side][key]
            if not finite(range) or range<=0 or range>=25 then return false,'invalid_ideal_ranges' end
            packet[side][key]=range+.0015*math.sin(tick*.37+((index-1)*4+i-1)*2.17)
        end
    end
    local result,reason=solveLocalRanges(packet)
    if not result then return false,reason end
    -- Same original recovered-position envelope, translated to the
    -- private ground anchor. Not the distinct capture lane or Office crop.
    if result.east_offset_m< -8.1 or result.east_offset_m>308.1
        or math.abs(result.north_offset_m)>2.1 or result.up_offset_m<97.9-99.65
        or result.up_offset_m>103.1-99.65 then return false,'outside_original_range_envelope' end
    result.source='synthetic_local_range_practice_not_live_navigation'
    result.teaching_tick=tick
    result.front,result.rear=packet.front,packet.rear
    return result
end
addEventHandler('onClientResourceStop',resourceRoot,unmountRainCourse)
addEventHandler('onClientElementDimensionChange',localPlayer,unmountRainCourse)
addEventHandler('onClientElementInteriorChange',localPlayer,unmountRainCourse)
