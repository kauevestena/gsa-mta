-- Original post-recipe Office evidence, not passage of the full cloud.
local L=GSA.rain_reference_layout
local D={}
GSA.rain_office_density=D
local SIDE, MIN_DENSITY, MIN_COVERAGE=2,5,0.9

local function near_even(value)
    local before=math.floor(value)
    local fraction=value-before
    return before+((fraction>0.5 or fraction==0.5 and before%2==1) and 1 or 0)
end

local function finite(value)
    return type(value)=='number' and value==value and math.abs(value)<math.huge
end

function D.valid_prepared_point(sample)
    if type(sample)~='table' then return false end
    local p=sample.position_enu_m
    return finite(sample.id) and sample.id%1==0 and math.abs(sample.id)<2^53
        and finite(sample.time_s) and math.abs(sample.time_s)*1e9<2^53
        and finite(sample.number) and sample.number%1==0 and sample.number>=1 and sample.number<=3
        and type(p)=='table' and finite(p[1]) and finite(p[2]) and finite(p[3])
end

function D.scientific_key(sample)
    local p=sample.position_enu_m
    -- String format must preserve all integer digits on Lua 5.1.
    return string.format('%.0f:%.0f:%.0f:%.0f:%d',near_even(sample.time_s*1e9),
        near_even(p[1]*1e5),near_even(p[2]*1e5),near_even(p[3]*1e5),sample.number)
end

function D.review(points)
    local site=L.read()
    local lo,hi=L.office_bounds(site)
    local nx,ny=(hi[1]-lo[1])/SIDE,(hi[2]-lo[2])/SIDE
    local counts,ids,keys={},{},{}
    local submitted,unique=0,0
    for _,sample in ipairs(points) do
        local p=sample.position_enu_m
        assert(D.valid_prepared_point(sample),'invalid prepared rain return')
        if L.office_contains(site,p) then
            submitted=submitted+1
            if not ids[sample.id] then
                ids[sample.id]=true
                local key=D.scientific_key(sample)
                if not keys[key] then
                    keys[key]=true
                    local east=math.min(nx-1,math.floor((p[1]-lo[1])/SIDE))
                    local north=math.min(ny-1,math.floor((p[2]-lo[2])/SIDE))
                    local index=east*ny+north+1
                    counts[index]=(counts[index] or 0)+1
                    unique=unique+1
                end
            end
        end
    end
    local total=nx*ny
    local area=(hi[1]-lo[1])*(hi[2]-lo[2])
    local covered,occupied,gaps,seen_sections=0,{},{},{}
    for index=1,total do
        local count=counts[index] or 0
        local east,north=math.floor((index-1)/ny),(index-1)%ny
        if count>0 then occupied[#occupied+1]={east,north,count} end
        if count>0 and count/(SIDE*SIDE)+1e-12>=MIN_DENSITY then
            covered=covered+1
        else
            local section=math.floor(east*SIDE/25)*25
            if not seen_sections[section] then
                seen_sections[section]=true
                gaps[#gaps+1]=section
            end
        end
    end
    local coverage,density=covered/total,unique/area
    return {in_support=submitted,unique=unique,covered=covered,useful_cells=total,useful_area_m2=area,
        coverage=coverage,mean_density=density,coverage_pass=unique>0 and coverage+1e-12>=MIN_COVERAGE,
        mean_density_pass=unique>0 and density+1e-12>=MIN_DENSITY,occupied_cells=occupied,
        gap_section_starts_m=gaps}
end

-- Only named teaching inputs call this compact expansion. Live sensor
-- rows are not synthesized, stored, or accepted by the lesson.
function D.prepared_example(cells, per_cell)
    assert(type(cells)=='number' and cells%1==0 and cells>=0 and cells<=300 and
        type(per_cell)=='number' and per_cell%1==0 and per_cell>=0 and per_cell<=24,'invalid teaching layout')
    local site=L.read()
    local lo,_,up=L.office_bounds(site)
    local rows={}
    for cell=0,cells-1 do
        for j=0,per_cell-1 do
            local id=#rows+1
            rows[id]={id=id,time_s=1+id/60,number=1,position_enu_m={
                lo[1]+math.floor(cell/2)*SIDE+0.125+(j%6)*0.25,
                lo[2]+(cell%2)*SIDE+0.125+math.floor(j/6)*0.25,up}}
        end
    end
    return rows
end
