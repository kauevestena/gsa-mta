local root_path,fixture=arg[1],arg[2]
for _,m in ipairs({'codec','original_pigeon_proximity','original_city_lens_cleaning_reference'}) do dofile(root_path..'/core/'..m..'.lua') end
local P,L=GSA.originalPigeonProximity,GSA.originalCityLensCleaningReference
local f=assert(io.open(fixture,'rb'));local trace=GSA.codec.decode(f:read('*a'));f:close()
assert(trace.scope=='original_live_pigeon_proximity_not_coordinator_rate' and #trace.cases==12)
assert(trace.source.original_revision=='1db0140b0797818020cda4c97115e67db3e03b2e')
assert(trace.source.handler_blob=='6ef3d9ba2f79de51e7251a9f55fafad3563c73f2' and trace.source.order_blob=='4e20cc8c844a562e5b65f4d03652fa98b81a066e')
for _,c in ipairs(trace.cases) do
    local prior={dwell=c.before[1],cooldown=c.before[2]}
    local lens=L.initial(c.before[3]);lens.cleaning_seconds=c.before[4]
    local state,trigger,flock=P.step(prior,{position=c.pos,dt_s=c.dt_s,event=type(c.event)=='string' and c.event or nil,visible=c.visible,calm=c.calm,smoke=c.smoke})
    assert(state and trigger==c.trigger,c.id)
    if type(c.flock)=='table' and #c.flock==3 then
        assert(flock and #flock==3,c.id)
        for i=1,3 do assert(math.abs(flock[i]-c.flock[i])<1e-8,c.id) end
    else assert(flock==nil,c.id) end
    if trigger then lens=L.apply(lens,{operation='splatter',event='pigeon'}) end
    for i,v in ipairs({state.dwell,state.cooldown,lens.obstruction,lens.cleaning_seconds}) do assert(math.abs(v-c.after[i])<1e-9,c.id..' '..i) end
    assert(prior.dwell==c.before[1] and prior.cooldown==c.before[2])
end
assert(P.step({dwell=1.6,cooldown=0},{})==nil)
assert(P.step(P.new(),{position={500080,7399996,100},dt_s=-.25,event='pigeon',visible=true,calm=false,smoke=false})==nil)
print('GSA_MTA_ORIGINAL_PIGEON_PROXIMITY_PASS 12')
