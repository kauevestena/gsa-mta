-- Optional original native geometry, never an account/assignment proof.
-- A trusted caller must provide a private outdoor instance and anchors.
local stations={
    {'bus_stop_port_01',6,130,2,'port'}, {'bus_stop_port_02',6,170,2,'port'},
    {'bus_stop_port_03',6,210,2,'port'}, {'bus_stop_waterfront_01',130,6,2,'waterfront'},
    {'bus_stop_waterfront_02',170,6,2,'waterfront'}, {'bus_stop_waterfront_03',210,6,2,'waterfront'}
}
local active
local unpack=table.unpack or unpack
local atan2=math.atan2 or math.atan
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function point(p)return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3]) end
local function release(s)
    for _,object in pairs(s.objects) do if isElement(object) then destroyElement(object) end end
    for _,m in pairs(s.models) do
        if m.id then engineFreeModel(m.id) end
        if m.dff and isElement(m.dff) then destroyElement(m.dff) end
        if m.col and isElement(m.col) then destroyElement(m.col) end
    end
end
-- Optional local identity for independent diagnostic callers. Old
-- unconditional resource shutdown/bridge calls remain compatible.
function unmountBusCourse(expected)
    if not active or (expected~=nil and expected~=active.objects.port) then return false end
    local old=active;active=nil;release(old);return true
end
local function frame(c,p,w,dimension)
    if not point(c) or not point(p) or not point(w) or not finite(dimension)
        or dimension%1~=0 or dimension<1 or dimension>65535
        or getElementDimension(localPlayer)~=dimension or getElementInterior(localPlayer)~=0 then return nil end
    local nx,ny=(p[1]-c[1])/230,(p[2]-c[2])/230
    local ex,ey=ny,-nx
    if math.abs(nx*nx+ny*ny-1)>1e-6 or math.abs(p[3]-c[3])>.001
        or math.abs(w[1]-c[1]-230*ex)>.001 or math.abs(w[2]-c[2]-230*ey)>.001
        or math.abs(w[3]-c[3])>.001 then return nil end
    return {origin={c[1],c[2],c[3]},ex=ex,ey=ey,nx=nx,ny=ny,dimension=dimension}
end
local function world(f,e,n,u)
    return f.origin[1]+e*f.ex+n*f.nx,f.origin[2]+e*f.ey+n*f.ny,f.origin[3]+u
end
local function mount(corner,portEnd,waterfrontEnd,dimension)
    if active then return false,'already_mounted' end
    local f=frame(corner,portEnd,waterfrontEnd,dimension)
    if not f then return false,'invalid_private_placement' end
    local s={frame=f,objects={},models={}}
    local function fail(reason)release(s);return false,reason end
    for _,key in ipairs({'port','waterfront','stop'}) do
        local m={};s.models[key]=m
        m.id=engineRequestModel('object')
        if not m.id then return fail('allocation_failed') end
        local path='assets/gsa_bus_'..key
        m.col=engineLoadCOL(path..'.col')
        if not m.col or not engineReplaceCOL(m.col,m.id) then return fail('collision_failed') end
        m.dff=engineLoadDFF(path..'.dff')
        if not m.dff or not engineReplaceModel(m.dff,m.id) then return fail('model_failed') end
        if not engineSetModelLODDistance(m.id,key=='stop' and 100 or 185) then return fail('lod_failed') end
    end
    local function place(name,key,e,n,u)
        local x,y,z=world(f,e,n,u)
        local object=createObject(s.models[key].id,x,y,z,0,0,math.deg(atan2(f.ey,f.ex)))
        if not object then return false end
        s.objects[name]=object
        return setElementDimension(object,dimension) and setElementFrozen(object,true)
    end
    if not place('port','port',0,115,0) or not place('waterfront','waterfront',123,0,0) then
        return fail('placement_failed')
    end
    for _,stop in ipairs(stations) do
        if not place(stop[1],'stop',stop[2],stop[3],stop[4]) then return fail('placement_failed') end
    end
    active=s
    return true,s.objects.port
end
-- Preserve the original public mount result. The check console must
-- explicitly use the identity-aware entry point; an older kit cannot
-- accidentally mount a course without returning an ownership witness.
function mountBusCourse(corner,portEnd,waterfrontEnd,dimension)
    local ok,detail=mount(corner,portEnd,waterfrontEnd,dimension)
    if ok then return true end
    return false,detail
end
function mountBusCourseCheck(corner,portEnd,waterfrontEnd,dimension)
    return mount(corner,portEnd,waterfrontEnd,dimension)
end
-- Real-client diagnostic only: check the actual local deck and stop
-- collision objects, never fabricate a shutter observation or mission credit.
function inspectBusCourse(id,expected)
    local stop
    for _,row in ipairs(stations) do if row[1]==id then stop=row;break end end
    if not stop then return false,'unknown_stop' end
    local s=active
    if not s then return false,'not_mounted' end
    if expected~=nil and expected~=s.objects.port then return false,'mount_changed' end
    local f=s.frame
    if getElementDimension(localPlayer)~=f.dimension or getElementInterior(localPlayer)~=0 then return false,'outside_course' end
    local deck=s.objects[stop[5]];local sign=s.objects[id]
    if not isElement(deck) or not isElement(sign) or not isElementStreamedIn(deck) or not isElementStreamedIn(sign) then
        return false,'not_streamed'
    end
    local port=stop[5]=='port'
    local e,n=port and 0 or stop[2],port and stop[3] or 0
    local x,y,z=world(f,e,n,0)
    local px,py,pz=getElementPosition(localPlayer)
    if not point({px,py,pz}) or (px-x)^2+(py-y)^2+(pz-z)^2>30^2 then return false,'too_far' end
    local hit,_,_,height,object=processLineOfSight(x,y,z+.75,x,y,z-.35,false,false,false,true,false)
    if not hit or object~=deck or not finite(height) or math.abs(height-z)>.01 then return false,'deck_mismatch' end
    local ax,ay,az=world(f,e,n,2)
    local bx,by,bz=world(f,stop[2],stop[3],2)
    local found,hx,hy,hz,element=processLineOfSight(ax,ay,az,bx,by,bz,false,false,false,true,false)
    local expectedX,expectedY,expectedZ=world(f,port and 5.6 or stop[2],port and stop[3] or 5.6,2)
    if not found or element~=sign or not point({hx,hy,hz})
        or (hx-expectedX)^2+(hy-expectedY)^2+(hz-expectedZ)^2>.03^2 then return false,'stop_mismatch' end
    local offset=port and ((hx-ax)*f.ex+(hy-ay)*f.ey) or ((hx-ax)*f.nx+(hy-ay)*f.ny)
    return {stop_id=id,deck_up_m=height-z,stop_near_face_offset_m=offset}
end
-- Check the original common corner and the native deck's construction seam.
-- The stripe is paint, not a collision boundary.
function inspectBusCourseJoin(expected)
    local s=active
    if not s then return false,'not_mounted' end
    if expected~=nil and expected~=s.objects.port then return false,'mount_changed' end
    local f=s.frame
    if getElementDimension(localPlayer)~=f.dimension or getElementInterior(localPlayer)~=0 then return false,'outside_course' end
    local port,waterfront=s.objects.port,s.objects.waterfront
    if not isElement(port) or not isElement(waterfront)
        or not isElementStreamedIn(port) or not isElementStreamedIn(waterfront) then return false,'not_streamed' end
    local px,py,pz=getElementPosition(localPlayer)
    local cx,cy,cz=world(f,0,0,0)
    if not point({px,py,pz}) or (px-cx)^2+(py-cy)^2+(pz-cz)^2>30^2 then return false,'too_far' end
    local rows={}
    for _,probe in ipairs({{'corner',0,0,port},{'port_side',7.95,0,port},
        {'join',8,0,nil},{'waterfront_side',8.05,0,waterfront}}) do
        local x,y,z=world(f,probe[2],probe[3],0)
        local hit,_,_,height,object=processLineOfSight(x,y,z+.75,x,y,z-.35,false,false,false,true,false)
        if not hit or (probe[4] and object~=probe[4]) or (object~=port and object~=waterfront)
            or not finite(height) or math.abs(height-z)>.01 then return false,probe[1]..'_deck_mismatch' end
        rows[#rows+1]={id=probe[1],deck_up_m=height-z}
    end
    return rows
end
-- Read-only local driver position, not a road, clock or capture gate.
-- Normalize the accepted raw axes just as the server adapter does.
function inspectBusCourseLane(expected)
    local s=active
    if not s then return false,'not_mounted' end
    if expected~=s.objects.port then return false,'mount_changed' end
    local f=s.frame
    if getElementDimension(localPlayer)~=f.dimension or getElementInterior(localPlayer)~=0 then return false,'outside_course' end
    if not isElement(s.objects.port) or not isElement(s.objects.waterfront) then return false,'mount_changed' end
    local vehicle=getPedOccupiedVehicle(localPlayer)
    if not vehicle or not isElement(vehicle) or getVehicleOccupant(vehicle,0)~=localPlayer
        or getElementDimension(vehicle)~=f.dimension or getElementInterior(vehicle)~=0 then return false,'driver_required' end
    local x,y,z=getElementPosition(vehicle)
    if not point({x,y,z}) then return false,'invalid_vehicle_position' end
    local dx,dy=x-f.origin[1],y-f.origin[2]
    local unit=math.sqrt(f.nx*f.nx+f.ny*f.ny)
    local nx,ny=f.nx/unit,f.ny/unit
    local e,n=dx*ny-dy*nx,dx*nx+dy*ny
    local u=z-f.origin[3]
    if not point({e,n,u}) then return false,'invalid_vehicle_position' end
    -- Compare in the fictional frame, including the original rectangular
    -- endpoint extensions. Position height does not select the painted lane.
    local E,N=500900+e,7400900+n
    local in_lane=(E>=500897.75 and E<=500902.25 and N>=7400897.75 and N<=7401132.25)
        or (E>=500897.75 and E<=501132.25 and N>=7400897.75 and N<=7400902.25)
    return {source='local_driver_position_not_capture',reference_enu_m={E,N,100+u},in_lane=in_lane}
end
addEventHandler('onClientResourceStop',resourceRoot,function()unmountBusCourse()end)
addEventHandler('onClientElementDimensionChange',localPlayer,function()unmountBusCourse()end)
addEventHandler('onClientElementInteriorChange',localPlayer,function()unmountBusCourse()end)
