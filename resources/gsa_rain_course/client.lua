-- Optional local terrain kit. No server events, camera or player changes.
-- The caller must already have secured a private outdoor instance.
local assets = 'assets/gsa_rain_course'
local anchor_m = 150
local tolerance = 0.001
local active
local atan2 = math.atan2 or math.atan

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
    active=state
    return state.object
end

addEventHandler('onClientResourceStop',resourceRoot,unmountRainCourse)
addEventHandler('onClientElementDimensionChange',localPlayer,unmountRainCourse)
addEventHandler('onClientElementInteriorChange',localPlayer,unmountRainCourse)
