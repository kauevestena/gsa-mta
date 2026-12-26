-- Detached original CalmPolicyCoordinator projection for prepared ASCII IDs.
-- No live event queue, account, survey, native actor or permission changes.
GSA=GSA or {}
local P={}
GSA.originalCalmPolicy=P
local null=GSA.codec.null
local function finite_nonnegative(n)
    return type(n)=='number' and n>=0 and n<math.huge
end
local function id(s)
    return type(s)=='string' and s:match('^[A-Za-z0-9_%-]+$')~=nil
end
local function dog_copy(dog)
    local out={}
    for k,v in pairs(dog) do out[k]=v end
    return out
end
local function ordinal(a,b)
    for i=1,math.min(#a,#b) do
        local x,y=a:byte(i),b:byte(i)
        if x~=y then return x<y end
    end
    return #a<#b
end
function P.new()
    local city,contract,area=false,false,null
    local pending,dogs,order={},{},{}
    local S={}
    local function protected() return city or contract end
    local function clear_hazards()
        pending={}
        for _,dog in pairs(dogs) do
            dog.active=false
            dog.suppressed_by_calm=true
            dog.end_reason='hazard.dog.suppressed_by_calm'
        end
    end
    function S.snapshot(result)
        local count=0
        for _ in pairs(pending) do count=count+1 end
        local copies={}
        for _,key in ipairs(order) do copies[#copies+1]=dog_copy(dogs[key]) end
        return {calm_city=city,calm_contract=contract,reserved_area_id=area,
            protection_active=protected(),indicator_key='hud.calm_protection.'..(protected() and 'active' or 'inactive'),
            pending_count=count,dogs=copies,result=result==nil and null or result}
    end
    function S.apply(op,input)
        if type(input)~='table' then return nil end
        local result
        if op=='set_city' then
            if type(input.enabled)~='boolean' then return nil end
            city=input.enabled
            if protected() then clear_hazards() end
        elseif op=='set_contract' then
            if type(input.enabled)~='boolean' or (input.enabled and input.reserved_area_id~=null and
                input.reserved_area_id~=nil and not id(input.reserved_area_id)) then return nil end
            contract=input.enabled
            area=(contract and input.reserved_area_id) or null
            if protected() then clear_hazards() end
        elseif op=='queue' then
            if not id(input.event_id) then return nil end
            result=not protected() and not pending[input.event_id]
            if result then pending[input.event_id]=true end
        elseif op=='resolve' then
            result={}
            if protected() then clear_hazards()
            else
                for key in pairs(pending) do result[#result+1]=key end
                table.sort(result,ordinal)
                pending={}
            end
        elseif op=='register_dog' then
            if not id(input.dog_id) or dogs[input.dog_id] or not finite_nonnegative(input.distance_m) then return nil end
            local dog={dog_id=input.dog_id,active=not protected() and input.distance_m<=30,
                elapsed_s=0,distance_m=input.distance_m,pacified_by_treat=false,suppressed_by_calm=protected(),end_reason=null}
            if protected() then dog.end_reason='hazard.dog.suppressed_by_calm'
            elseif input.distance_m>30 then dog.end_reason='hazard.dog.out_of_range' end
            dogs[input.dog_id]=dog;order[#order+1]=input.dog_id;result=dog_copy(dog)
        elseif op=='step_dog' then
            local dog=dogs[input.dog_id]
            if not dog or not finite_nonnegative(input.dt_s) or not finite_nonnegative(input.distance_m) then return nil end
            if dog.active and not finite_nonnegative(dog.elapsed_s+input.dt_s) then return nil end
            dog.distance_m=input.distance_m
            if dog.active then
                dog.elapsed_s=dog.elapsed_s+input.dt_s
                if dog.distance_m>40 then dog.active=false;dog.end_reason='hazard.dog.out_of_range'
                elseif dog.elapsed_s>=10 then dog.active=false;dog.end_reason='hazard.dog.timeout' end
            end
            result=dog_copy(dog)
        else return nil end
        return S.snapshot(result)
    end
    return S
end
