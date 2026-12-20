local resource,dir=assert(arg[1]),assert(arg[2])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','rain_recipe',
        'rain_reference_layout','rain_range_replay','rain_polar_replay'}) do
    dofile(resource..'/core/'..name..'.lua')
end
local J,P=GSA.codec,GSA.rain_polar_replay
local function read(name)
    local f=assert(io.open(dir..'/'..name,'rb'))
    local value=J.decode(assert(f:read('*a')))
    assert(f:close())
    return value
end
local inputs,expected=read('inputs.json'),read('expected.json')
assert(inputs.suite=='hist-08-original-polar-office/0.1.0' and inputs.suite==expected.suite)
local slice=inputs.slice
local pinned=J.encode(slice)
assert(J.encode(P.reference_slice())==pinned)
assert(slice.position_enu_m==nil and slice.heading_rad==nil and slice.pose==nil)
local labels={}
for _,point in ipairs(expected.georeferenced) do labels[point.id]=point.label end
for _,recipe in ipairs({'unfiltered','filtered'}) do
    local initial=P.replay(slice,recipe)
    local review=initial.review
    local actual={}
    for _,id in ipairs(review.derived_ids) do actual[#actual+1]=assert(labels[id]) end
    local witness=expected.review[recipe]
    assert(J.encode(actual)==J.encode(witness.office_labels))
    assert(review.input_count==7 and review.removed_by_recipe==witness.recipe_removed)
    assert(initial.clipped==(recipe=='unfiltered' and 2 or 0))
    assert(#initial.samples==#expected.georeferenced)
    for i,p in ipairs(initial.samples) do
        local e=expected.georeferenced[i]
        assert(p.id==17*1024+i-1 and p.id==e.id and p.number==e.number
            and p.intensity==e.intensity and p.rain==e.rain and p.time_s==17/60)
        local q=e.position_enu_m
        assert(math.abs(p.east-q[1])<2e-8 and math.abs(p.north-q[2])<2e-8 and math.abs(p.up-q[3])<2e-8)
    end
    assert(J.encode(slice)==pinned,'review mutated a raw observation')
    local flipped=J.decode(pinned)
    for _,point in ipairs(flipped.returns) do point.rain=not point.rain end
    local relabeled=P.replay(flipped,recipe)
    assert(J.encode(relabeled.review)==J.encode(review))
    for i,point in ipairs(relabeled.samples) do assert(point.rain~=initial.samples[i].rain) end
end
for _,mutation in ipairs({
    function(s) s.rack_calibrated=false end,
    function(s) s.time_s=1 end,
    function(s) s.rain_ranges.corridor='port_tunnel' end,
    function(s) s.rain_ranges.front.up=0 end,
    function(s) s.mount.time_offset_s=0.1 end,
    function(s) s.returns[1].range_m=0 end,
    function(s) s.returns={} end,
}) do
    local other=J.decode(pinned)
    mutation(other)
    assert(not pcall(P.replay,other,'unfiltered'))
end
local layout=GSA.rain_reference_layout
local site=layout.read()
local lo,hi,road,tolerance=layout.office_bounds(site)
local edge={lo[1],hi[2],road+tolerance}
local test={{id=1,intensity=.8,position_enu_m=edge}}
local boundary=GSA.rain_recipe.review_original_office(test,'unfiltered',site)
assert((#boundary.derived_ids==1)==(math.abs(edge[3]-road)<=tolerance))
assert(J.encode(slice)==pinned)
print('GSA_MTA_RAIN_POLAR_OFFICE_PASS 7')

local person,other,npc={},{},{}
local handler,lines
function isElement(v) return v==person or v==other or v==npc end
function getElementType(v) return v==npc and 'ped' or 'player' end
function addCommandHandler(n,h) assert(n=='gsarainpractice' and not handler);handler=h end
function outputChatBox(message,player) assert(player==person and #message<=256);lines[#lines+1]=message end
function getPlayerAccount() error('read-only replay must not check account or storage') end
function getElementPosition() error('read-only replay must not read live coordinates') end
function getPedOccupiedVehicle() error('read-only replay must not read a live vehicle') end
function getTime() error('read-only replay must not inspect weather or clock') end
dofile(resource..'/server/rain_practice.lua')
lines={}
handler(false,'gsarainpractice','layout','replay')
handler(npc,'gsarainpractice','layout','replay')
assert(#lines==0)
handler(person,'gsarainpractice','layout','replay')
assert(#lines==4 and lines[1]:find('seven recorded polar returns',1,true))
assert(lines[2]:find('A, D, E, F, G.',1,true) and lines[3]:find('A, D, E, F.',1,true))
assert(lines[4]:find('No live scan or Office upload.',1,true))
print('GSA_MTA_RAIN_POLAR_PRACTICE_PASS')
