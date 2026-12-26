-- Score and idle-clock projection of the original TerritoryAttentionTracker.
-- Semantic server input only: no geometry, encounter, account or mission mutation.
GSA = GSA or {}
local T = {}
GSA.originalTerritoryScore = T

local function finite(n)
    return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge
end
local function zone_id(id)
    return type(id)=='string' and id:find('%S')~=nil
end

function T.new(zones)
    if type(zones)~='table' then return nil end
    local scores,idle,order={},{},{}
    local function register(id)
        scores[id],idle[id]=0,0
        order[#order+1]=id
    end
    for i,id in ipairs(zones) do
        if not zone_id(id) or scores[id]~=nil then return nil end
        register(id)
    end
    for key in pairs(zones) do
        if not finite(key) or key~=math.floor(key) or key<1 or key>#order then return nil end
    end
    local service={}
    function service.snapshot()
        local result={}
        for i,id in ipairs(order) do
            result[i]={zone_id=id,score=scores[id],idle_s=idle[id]}
        end
        return result
    end
    function service.advance(sample)
        if type(sample)~='table' then return nil end
        local zone,dt,gain=sample.zone,sample.dt_s,sample.gain_multiplier
        if zone==GSA.codec.null then zone=nil end
        if zone~=nil and not zone_id(zone) then return nil end
        if not finite(dt) or dt<=0 or not finite(gain) or gain<0 or gain>1
            or type(sample.active_capture)~='boolean' or type(sample.suppressed)~='boolean' then return nil end
        -- Reject a non-representable idle clock before changing any zone.
        if zone and not sample.suppressed and not sample.active_capture
            and not finite((idle[zone] or 0)+dt) then return nil end
        if zone and scores[zone]==nil then register(zone) end
        for _,id in ipairs(order) do
            if id~=zone then
                scores[id]=math.max(0,scores[id]-2*dt)
                idle[id]=0
            elseif sample.suppressed then
                -- The original calm branch decays score but freezes this clock.
                scores[id]=math.max(0,scores[id]-2*dt)
            elseif sample.active_capture then
                idle[id]=0
                scores[id]=math.min(100,scores[id]+dt*gain)
            else
                idle[id]=idle[id]+dt
                -- Original discrete sample semantics: the whole threshold-crossing sample.
                if idle[id]>=10 then scores[id]=math.max(0,scores[id]-2*dt) end
            end
        end
        return service.snapshot()
    end
    return service
end
