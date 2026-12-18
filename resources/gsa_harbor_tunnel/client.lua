-- Optional local terrain kit. No server events, camera or player changes.
-- The caller must already have secured a private outdoor instance.
local assets = 'assets/gsa_port_tunnel'
local anchor_m = 124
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

function unmountHarborTunnel()
    if not active then return false end
    local old=active
    active=nil
    release(old)
    return true
end

function mountHarborTunnel(wx,wy,wz,east_x,east_y,dimension)
    if active then return false,'already_mounted' end
    if not finite(wx) or not finite(wy) or not finite(wz)
        or not finite(east_x) or not finite(east_y) or not finite(dimension)
        or dimension%1 ~= 0 or dimension < 1 or dimension > 65535
        or getElementDimension(localPlayer) ~= dimension or getElementInterior(localPlayer) ~= 0 then
        return false,'invalid_private_placement'
    end
    local length=math.sqrt(east_x^2+east_y^2)
    if not finite(length) or length < 1e-8 then return false,'invalid_private_placement' end
    local ex,ey=east_x/length,east_y/length
    local x,y=wx+anchor_m*ex,wy+anchor_m*ey
    if not finite(x) or not finite(y) then return false,'invalid_private_placement' end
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
    if not engineSetModelLODDistance(state.model,240) then return fail('lod_failed') end
    state.object=createObject(state.model,x,y,wz,0,0,math.deg(atan2(ey,ex)))
    if not state.object or not setElementDimension(state.object,dimension)
        or not setElementFrozen(state.object,true) then return fail('placement_failed') end
    active=state
    return state.object
end

addEventHandler('onClientResourceStop',resourceRoot,unmountHarborTunnel)
addEventHandler('onClientElementDimensionChange',localPlayer,unmountHarborTunnel)
addEventHandler('onClientElementInteriorChange',localPlayer,unmountHarborTunnel)
