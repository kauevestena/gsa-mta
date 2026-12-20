-- Prepared, read-only HIST-08 comparison after georeferencing and protected
-- selection. This is not a raw-packet reader or a grant of custody or payment.
local Slice,Layout=GSA.tunnel_slice,GSA.rain_reference_layout
local Recipe,Density=GSA.rain_recipe,GSA.rain_office_density
local Panels,Closeout=GSA.rain_office_panels,GSA.rain_office_closeout
local O={}
GSA.rain_cumulative_office=O
local LIMIT=7200
local RADIUS_SQUARED=0.45*0.45+1e-12
local INVALID='invalid_rain_cumulative_office_input'

local function bin(x,y,z)
    -- Keep all digits on Lua 5.1 as well as Lua 5.4.
    return string.format('%.0f:%.0f:%.0f',x,y,z)
end

local function supported(raw,i,cell,buckets)
    local p=raw[i].position_enu_m
    local count=0
    for x=cell[1]-1,cell[1]+1 do
        for y=cell[2]-1,cell[2]+1 do
            for z=cell[3]-1,cell[3]+1 do
                local bucket=buckets[bin(x,y,z)]
                if bucket then
                    for _,j in ipairs(bucket) do
                        if i~=j then
                            local q=raw[j].position_enu_m
                            local dx,dy,dz=q[1]-p[1],q[2]-p[2],q[3]-p[3]
                            if dx*dx+dy*dy+dz*dz<=RADIUS_SQUARED then
                                count=count+1
                                if count==2 then return true end
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

local function valid(sample)
    if not Density.valid_prepared_point(sample) then return false end
    local p=sample.position_enu_m
    return math.abs(p[1])*1e5<2^53 and math.abs(p[2])*1e5<2^53
        and math.abs(p[3])*1e5<2^53
        and type(sample.intensity)=='number' and sample.intensity>=0 and sample.intensity<=1
end

function O.review_prepared(raw,protected_batches,recipe)
    if recipe~='filtered' and recipe~='unfiltered' or type(protected_batches)~='number'
            or not (protected_batches>=0 and protected_batches<=256 and protected_batches%1==0)
            or not Slice.valid_return_array(raw,0,LIMIT)
            or protected_batches==0 and #raw>0 then return nil,INVALID end
    local filtered=recipe=='filtered'
    local site=Layout.read()
    local cells,buckets={},{}
    for i,sample in ipairs(raw) do
        if not valid(sample) then return nil,INVALID end
        if filtered then
            local p=sample.position_enu_m
            -- Binary-exact 0.5 m buckets are wider than the support radius
            -- including tolerance, so all neighbors are in these 27 buckets.
            local cell={math.floor(p[1]*2),math.floor(p[2]*2),math.floor(p[3]*2)}
            cells[i]=cell
            local key=bin(cell[1],cell[2],cell[3])
            local bucket=buckets[key] or {}
            buckets[key]=bucket
            bucket[#bucket+1]=i
        end
    end
    local retained,derived,retained_ids,derived_ids=0,{},{},{}
    for i,sample in ipairs(raw) do
        -- Dark or later-cropped raw points can still support a bright point.
        if not filtered or Recipe.bright_enough(sample.intensity) and supported(raw,i,cells[i],buckets) then
            retained=retained+1
            retained_ids[retained]=sample.id
            if Layout.office_contains(site,sample.position_enu_m) then
                derived[#derived+1]=sample
                derived_ids[#derived_ids+1]=sample.id
            end
        end
    end
    local density,panels,cloud
    if protected_batches>0 then
        density=Density.review(derived)
        panels=Panels.review_prepared(derived)
        cloud=density.coverage_pass and density.mean_density_pass
            and panels.absolute_status=='passed' and panels.relative_status=='passed'
    end
    local closeout=assert(Closeout.review({
        protected_batches=protected_batches,eligible_raw_returns=#raw,
        retained_after_recipe=retained,inside_pavement=#derived,
        cloud_pass=cloud==true,filter_selected=filtered,
    }))
    return {eligible_raw_returns=#raw,inside_pavement=#derived,retained_ids=retained_ids,
        derived_ids=derived_ids,density=density,panels=panels,cloud_pass=cloud,closeout=closeout}
end
