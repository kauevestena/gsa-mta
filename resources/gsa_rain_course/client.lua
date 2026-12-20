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

addEventHandler('onClientResourceStop',resourceRoot,unmountRainCourse)
addEventHandler('onClientElementDimensionChange',localPlayer,unmountRainCourse)
addEventHandler('onClientElementInteriorChange',localPlayer,unmountRainCourse)
