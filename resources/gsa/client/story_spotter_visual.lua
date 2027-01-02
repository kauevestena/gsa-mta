-- Local decorative actors for the two private server-verified spotter
-- sites. Not server actors, collision, acquisition or authority.
local actors={}
local models={spotter_commerce_west=7,spotter_commerce_mid=14}
local function clear()
    for _,actor in ipairs(actors) do
        if isElement(actor) then destroyElement(actor) end
    end
    actors={}
end
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function valid(value)
    if type(value)~='table' or value.active~=true or not finite(value.dimension)
        or value.dimension%1~=0 or value.dimension<0 or value.dimension>65535
        or value.dimension~=getElementDimension(localPlayer) or getElementInterior(localPlayer)~=0
        or type(value.sites)~='table' or #value.sites~=2 then return false end
    local seen={}
    for _,site in ipairs(value.sites) do
        if type(site)~='table' or not models[site.id] or seen[site.id]
            or type(site.position)~='table' or #site.position~=3
            or not finite(site.position[1]) or not finite(site.position[2]) or not finite(site.position[3]) then return false end
        seen[site.id]=true
    end
    return true
end
addEvent('gsa:spotterVisualSites',true)
addEventHandler('gsa:spotterVisualSites',resourceRoot,function(value)
    if source~=resourceRoot then return end
    clear()
    if not valid(value) then return end
    for _,site in ipairs(value.sites) do
        local p=site.position
        local actor=createPed(models[site.id],p[1],p[2],p[3],180)
        if not actor or not isElement(actor) then clear();return end
        actors[#actors+1]=actor
        if not setElementInterior(actor,0) or not setElementDimension(actor,value.dimension)
            or not setElementFrozen(actor,true) or not setElementCollisionsEnabled(actor,false) then clear();return end
    end
end,false)
local request_timer
local function cancel_request()
    if isTimer(request_timer) then killTimer(request_timer) end
    request_timer=nil
end
local function request()
    request_timer=nil
    triggerServerEvent('gsa:spotterVisualRequest',resourceRoot)
end
local function rescope()
    clear();cancel_request()
    -- The server also reacts to native changes. A delayed client request
    -- closes the ordering race without repeated polling or player input.
    request_timer=setTimer(request,1100,1)
end
addEventHandler('onClientResourceStart',resourceRoot,request,false)
for _,event in ipairs({'onClientElementDimensionChange','onClientElementInteriorChange','onClientPlayerVehicleExit','onClientPlayerSpawn'}) do
    addEventHandler(event,localPlayer,rescope,false)
end
for _,event in ipairs({'onClientPlayerWasted','onClientPlayerVehicleEnter'}) do
    addEventHandler(event,localPlayer,function()clear();cancel_request()end,false)
end
addEventHandler('onClientResourceStop',resourceRoot,function()clear();cancel_request()end,false)
