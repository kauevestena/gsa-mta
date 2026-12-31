-- Bounded full-contract recipe/crop on a trusted, detached, immutable raw
-- selection. This is not a custody reader or a quality/settlement decision.
local O={max_returns=160000,work_per_tick=2048}
GSA.rain_recipe_stream=O
local Recipe,Layout,Density=GSA.rain_recipe,GSA.rain_reference_layout,GSA.rain_office_density
local RADIUS_SQUARED=0.45*0.45+1e-12
local function bin(x,y,z)
    return string.format('%.0f:%.0f:%.0f',x,y,z)
end
local function valid(sample)
    if not Density.valid_prepared_point(sample) then return false end
    local p=sample.position_enu_m
    return math.abs(p[1])*1e5<2^53 and math.abs(p[2])*1e5<2^53
        and math.abs(p[3])*1e5<2^53 and type(sample.intensity)=='number'
        and sample.intensity>=0 and sample.intensity<=1
end

-- The caller owns raw for the duration and revokes current() on revision
-- change. All outputs remain private until completion; no raw row is mutated.
function O.start(raw,recipe,schedule,current,done)
    if type(done)~='function' then return end
    if type(raw)~='table' or #raw>O.max_returns or (recipe~='filtered' and recipe~='unfiltered')
            or type(schedule)~='function' or type(current)~='function' then
        return done(false,'invalid_recipe_input')
    end
    local n,filtered=#raw,recipe=='filtered'
    local site=Layout.read()
    local buckets,retained_ids,derived_ids,derived={},{},{},{}
    local phase,key,validated,index='keys',nil,0,1
    local cx,cy,cz,bucket,neighbor,hits,offset
    local finished,queued=false,false
    local function finish(ok,result)
        if finished then return end
        finished=true
        done(ok,result)
    end
    local function retain(sample)
        retained_ids[#retained_ids+1]=sample.id
        if Layout.office_contains(site,sample.position_enu_m) then
            derived[#derived+1]=sample
            derived_ids[#derived_ids+1]=sample.id
        end
    end
    local function next_sample()
        index=index+1
        offset,bucket,neighbor,hits=nil,nil,nil,nil
    end
    local tick
    local function wake()
        if finished or queued then return end
        queued=true
        schedule(function() queued=false;tick() end)
    end
    tick=function()
        if finished then return end
        if current()~=true then return finish(false,'recipe_selection_changed') end
        for _=1,O.work_per_tick do
            if phase=='keys' then
                key=next(raw,key)
                if key==nil then
                    if validated~=n then return finish(false,'invalid_recipe_input') end
                    phase='build'
                else
                    if type(key)~='number' or key%1~=0 or key<1 or key>n then
                        return finish(false,'invalid_recipe_input')
                    end
                    validated=validated+1
                end
            elseif phase=='build' then
                if index>n then phase,index='recipe',1
                else
                    local sample=raw[index]
                    if not valid(sample) then return finish(false,'invalid_recipe_input') end
                    if filtered then
                        local p=sample.position_enu_m
                        local cell=bin(math.floor(p[1]*2),math.floor(p[2]*2),math.floor(p[3]*2))
                        local list=buckets[cell] or {}
                        list[#list+1]=index
                        buckets[cell]=list
                    end
                    index=index+1
                end
            elseif index>n then
                if current()~=true then return finish(false,'recipe_selection_changed') end
                return finish(true,{recipe=recipe,input_count=n,removed_by_recipe=n-#retained_ids,
                    retained_ids=retained_ids,derived_ids=derived_ids,derived=derived})
            else
                local candidate=raw[index]
                if not filtered then
                    retain(candidate);next_sample()
                elseif offset==nil then
                    if not Recipe.bright_enough(candidate.intensity) then next_sample()
                    else
                        local p=candidate.position_enu_m
                        cx,cy,cz=math.floor(p[1]*2),math.floor(p[2]*2),math.floor(p[3]*2)
                        offset,hits=0,0
                    end
                elseif hits>=2 then
                    retain(candidate);next_sample()
                elseif bucket then
                    local j=bucket[neighbor]
                    if not j then bucket=nil;offset=offset+1
                    else
                        neighbor=neighbor+1
                        if index~=j then -- use array index, not return ID
                            local p,q=candidate.position_enu_m,raw[j].position_enu_m
                            local dx,dy,dz=q[1]-p[1],q[2]-p[2],q[3]-p[3]
                            if dx*dx+dy*dy+dz*dz<=RADIUS_SQUARED then hits=hits+1 end
                        end
                    end
                elseif offset>=27 then next_sample()
                else
                    local x,y,z=math.floor(offset/9)-1,math.floor(offset/3)%3-1,offset%3-1
                    bucket=buckets[bin(cx+x,cy+y,cz+z)]
                    neighbor=1
                    if not bucket then offset=offset+1 end
                end
            end
        end
        wake()
    end
    wake()
end
