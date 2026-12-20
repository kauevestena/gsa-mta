-- Optional private-dimension presentation. No player, race, save or world event.
local active

local function release(s)
    if s.object and isElement(s.object) then destroyElement(s.object) end
    if s.model then engineFreeModel(s.model) end
    if s.dff and isElement(s.dff) then destroyElement(s.dff) end
end

function unmountParkArt()
    if not active then return false end
    local old=active
    active=nil
    release(old)
    return true
end

function mountParkArt(start,finish,check,dimension)
    if active then return nil,'already_mounted' end
    if type(dimension)~='number' or dimension%1~=0 or dimension<1 or dimension>65535
            or getElementDimension(localPlayer)~=dimension or getElementInterior(localPlayer)~=0 then
        return nil,'private_outdoor_dimension_required'
    end
    local frame,why=exports.gsa:parkArtControl(start,finish,check)
    if not frame then return nil,why end
    local observed={}
    -- Only already-streamed solid geometry is acceptable. Missing rays remain
    -- missing: never infer elevation from the horizontal anchor fit.
    for i,p in ipairs(frame.samples) do
        local hit,x,y,z=processLineOfSight(p[1],p[2],p[3]+0.40,p[1],p[2],p[3]-0.60,
            true,false,false,true,false)
        if hit then observed[i]={x,y,z} end
    end
    local ground
    frame,why,ground=exports.gsa:parkArtControl(start,finish,check,observed)
    if not frame then return nil,why,ground end
    local state={}
    local function fail(reason)
        release(state)
        return nil,reason
    end
    state.model=engineRequestModel('object')
    if not state.model then return nil,'allocation_failed' end
    state.dff=engineLoadDFF('assets/gsa_park_markings.dff')
    if not state.dff or not engineReplaceModel(state.dff,state.model) then return fail('model_failed') end
    if not engineSetModelLODDistance(state.model,180) then return fail('lod_failed') end
    local p=frame.position
    state.object=createObject(state.model,p[1],p[2],p[3],0,0,frame.heading_deg)
    if not state.object or not setElementCollisionsEnabled(state.object,false)
            or not setElementDimension(state.object,dimension)
            or not setElementFrozen(state.object,true) then
        return fail('placement_failed')
    end
    active=state
    return state.object
end

addEventHandler('onClientResourceStop',resourceRoot,unmountParkArt)
addEventHandler('onClientElementDimensionChange',localPlayer,unmountParkArt)
addEventHandler('onClientElementInteriorChange',localPlayer,unmountParkArt)
