local resource,dir=assert(arg[1]),assert(arg[2])
for _,name in ipairs({'codec','rain_recipe','rain_reference_layout','rain_office_density'}) do
    dofile(resource..'/core/'..name..'.lua')
end
local J,D=GSA.codec,GSA.rain_office_density
local function read(name)
    local f=assert(io.open(dir..'/'..name,'rb'))
    local value=J.decode(assert(f:read('*a')))
    assert(f:close())
    return value
end
local inputs,expected=read('inputs.json'),read('expected.json')
assert(inputs.suite=='hist-08-original-office-density/0.1.0' and inputs.suite==expected.suite)
assert(#inputs.cases==6)
for _,case in ipairs(inputs.cases) do
    local rows=D.prepared_example(case.fill_first_cells,case.points_per_cell)
    for _,p in ipairs(case.explicit_enu_m or {}) do
        local id=#rows+1
        rows[id]={id=id,time_s=1+id/60,number=1,position_enu_m=p}
    end
    if case.omit_last_sample then rows[#rows]=nil end
    if case.append_last_identity_and_spatial_duplicates then
        local a=rows[#rows]
        rows[#rows+1]=a
        rows[#rows+1]={id=10001,time_s=a.time_s,number=a.number,position_enu_m=a.position_enu_m}
    end
    local before=J.encode(rows)
    local found=D.review(rows)
    assert(J.encode(rows)==before,case.id)
    assert(found.useful_area_m2==expected.useful_area_m2 and found.useful_cells==expected.useful_cells,case.id)
    for key,want in pairs(expected.cases[case.id]) do
        if key=='coverage' or key=='mean_density' then
            assert(math.abs(found[key]-want)<1e-12,case.id..' '..key)
        else
            assert(J.encode(found[key])==J.encode(want),case.id..' '..key)
        end
    end
end
local at,far={501350.25,7400834.25,99.65},{501354.25,7400834.25,99.65}
local function sample(id,seconds,number,p)
    return {id=id,time_s=seconds,number=number,position_enu_m=p}
end
local edge=D.review({sample(1,2,1,at),sample(2,2,1,at),sample(2,3,1,far),sample(3,2,2,at),
    sample(4,2.000000002,1,at)})
assert(edge.in_support==5 and edge.unique==3 and J.encode(edge.occupied_cells)=='[[0,0,3]]')
assert(not pcall(D.review,{sample(1,math.huge,1,at)}))
print('GSA_MTA_RAIN_OFFICE_DENSITY_PASS 6')

local person,npc={},{}
local handler,lines
function isElement(v) return v==person or v==npc end
function getElementType(v) return v==npc and 'ped' or 'player' end
function addCommandHandler(n,h) assert(n=='gsarainpractice' and not handler);handler=h end
function outputChatBox(text,player) assert(player==person and #text<=256); lines[#lines+1]=text end
function getPlayerAccount() error('practice must not access account state') end
function getElementPosition() error('practice must not access map position') end
function getPedOccupiedVehicle() error('practice must not access a vehicle') end
function getTime() error('practice must not read the weather or clock') end
dofile(resource..'/server/rain_practice.lua')
lines={}
handler(false,'gsarainpractice','layout','density')
handler(npc,'gsarainpractice','layout','density')
assert(#lines==0)
handler(person,'gsarainpractice','layout','density')
assert(#lines==3 and lines[1]:find('270/300 squares: coverage passes. 4.500 points/m²: mean density fails.',1,true))
assert(lines[2]:find('269/300 squares: coverage fails. 5.156 points/m²: mean density passes.',1,true))
assert(lines[3]:find('not a delivery',1,true))
print('GSA_MTA_RAIN_OFFICE_DENSITY_PRACTICE_PASS')
