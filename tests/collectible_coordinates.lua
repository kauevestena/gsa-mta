local root,filename=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/science.lua')
dofile(root..'/core/collectible_coordinates.lua')
local S,C=GSA.science,GSA.collectibleCoordinates
local file=assert(io.open(filename,'rb'))
local data=GSA.codec.decode(file:read('*a'));file:close()
assert(data.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(data.scope=='original_collectible_coordinate_reference_not_port_placement')
assert(data.frame.datum_id==S.datum_id and data.frame.units=='metres')
local function eq(a,b) assert(GSA.codec.encode(a)==GSA.codec.encode(b)) end
local function verify(row,actual)
    assert(actual.id==row.id and actual.datum_id==data.frame.datum_id)
    eq(actual.position_enu_m,row.position_enu_m)
    eq(actual.engine_xyz_m,row.offset_enu_m)
    eq(S.from_engine(actual.engine_xyz_m),actual.position_enu_m)
    assert(actual.geopedia_entry_id==row.geopedia_entry_id)
    assert(actual.reference_reward_coords==row.reward_coords)
end
assert(#data.landmarks==8 and #data.projection_cards==6)
local active=0
for _,row in ipairs(data.landmarks) do
    local actual=assert(C.landmark(row.id)); verify(row,actual)
    assert(actual.region==row.region and actual.available_in_original_mvp==row.available_in_original_mvp)
    if actual.available_in_original_mvp then active=active+1 end
    actual.position_enu_m[1]=0;actual.engine_xyz_m[2]=0
    verify(row,assert(C.landmark(row.id))) -- detached result
end
assert(active==2)
for _,row in ipairs(data.projection_cards) do
    local actual=assert(C.projectionCard(row.id));verify(row,actual)
    assert(actual.reference_reward_coords==0 and actual.available_in_original_mvp==nil)
    actual.engine_xyz_m[1]=1
    verify(row,assert(C.projectionCard(row.id)))
end
local eggs=data.golden_eggs
assert(#eggs.candidates==7 and #eggs.rotation_witnesses==8)
local ids={}
for _,day in ipairs(eggs.rotation_witnesses) do
    assert(#day.slots==5)
    local candidates={}
    for _,slot in ipairs(day.slots) do
        local actual=assert(C.egg(day.day_index,slot.slot))
        local expected=eggs.candidates[slot.candidate_index+1]
        verify({id=slot.id,position_enu_m=expected.position_enu_m,offset_enu_m=expected.offset_enu_m,reward_coords=10},actual)
        assert(actual.day_index==day.day_index and actual.slot==slot.slot and actual.candidate_index==slot.candidate_index)
        assert(not ids[actual.id] and not candidates[actual.candidate_index])
        ids[actual.id],candidates[actual.candidate_index]=true,true
        actual.position_enu_m[1]=0
        eq(C.egg(day.day_index,slot.slot).position_enu_m,expected.position_enu_m)
    end
end
for slot=0,4 do
    local a,b=C.egg(0,slot),C.egg(7,slot)
    eq(a.position_enu_m,b.position_enu_m);assert(a.id~=b.id)
end
assert(not C.landmark('unknown') and not C.projectionCard('unknown'))
for _,bad in ipairs({{-1,0},{0,-1},{0,5},{1.5,0},{1,0.5},{715827882,0},{math.huge,0},{0,math.huge},{'3',2}}) do
    assert(not C.egg(bad[1],bad[2]))
end
print('GSA_MTA_ORIGINAL_COLLECTIBLE_COORDINATES_PASS 8 6 7 40')
