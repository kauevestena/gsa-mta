local resource,fixture=assert(arg[1]),assert(arg[2])
for _,path in ipairs({'codec','viaduct_height_form','port_works_review','finale_sector_cloud_grid',
        'viaduct_underside_grid','viaduct_prepared_office'}) do dofile(resource..'/core/'..path..'.lua') end
local G,V,J=GSA.viaduct_underside_grid,GSA.viaduct_prepared_office,GSA.codec
local f=assert(io.open(fixture,'rb'))
local height=J.decode(f:read('*a'))
f:close()
local correct
for _,case in ipairs(height.cases) do if case.id=='correct' then correct=case.submissions end end
assert(correct)

local function sample(id,clock,east,north,up,rain,num)
    return {id=id,time_s=clock,east=east,north=north,up=up,spurious_rain=rain,number=num or 1}
end
local function fixture_rows(covered,want)
    local rows={}
    for k=0,covered-1 do
        for _=1,k==0 and 20+want-covered*20 or 20 do
            local id=#rows+1
            rows[id]=sample(id,id*.001,500631+2*(k%50),7401199+2*math.floor(k/50),105.6,false)
        end
    end
    return rows
end
local function compare(rows)
    local v=G.density_accumulator()
    for _,p in ipairs(rows) do assert(v.add(p)~=nil) end
    local actual=assert(v.finish())
    local full=assert(V.review({batch_ids={'protected'},samples=rows},height.published_controls,correct))
    assert(J.encode(actual)==J.encode(full.grid),'streaming grid changed prepared Office result')
    assert(v.add(rows[1])==nil and v.finish()==nil)
    return actual
end

local v=compare(fixture_rows(90,2000))
assert(v.coverage_pass and v.density_pass and v.point_count==2000 and v.total_cells==100 and v.area_m2==400)
v=compare(fixture_rows(89,2000))
assert(not v.coverage_pass and v.density_pass)
v=compare(fixture_rows(90,1999))
assert(v.coverage_pass and not v.density_pass)
v=compare({})
assert(not v.coverage_pass and not v.density_pass and v.point_count==0)

local identity={
    sample(1,1,500631,7401199,105.6,true), -- do not consume an excluded ID
    sample(2,1,500631,7401199,104,false), -- do not consume out-of-window ID
    sample(1,1,500631,7401199,105.6,false),
    sample(2,1,500631,7401199,105.6,false), -- duplicate content consumes ID 2
    sample(2,2,500633,7401199,105.6,false), -- still ignored
    sample(3,1,500631+0.000000001,7401199,105.6,false), -- rounded key duplicate
    sample(4,1,500631,7401199,105.6,false,2), -- return ordinal distinguishes a key
    sample(5,5,500730,7401202,105.6+.4,false), -- original inclusive upper rim
    sample(6,6,500730,7401202,105.6+.4+0.0000001,false)
}
local out=compare(identity)
assert(out.point_count==3)
local failure=G.density_accumulator()
assert(failure.add(identity[3]))
assert(failure.add(sample(nil,9,500631,7401199,105.6,false))==nil)
assert(failure.add(identity[7])==nil and failure.finish()==nil)
local malformed=G.density_accumulator()
assert(malformed.add(sample(1,1,500631,7401199,math.huge,true))==nil and malformed.finish()==nil)
print('GSA_MTA_VIADUCT_DENSITY_STREAM_PASS')
