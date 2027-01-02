local root,fixture=assert(arg[1]),assert(arg[2])
for _,m in ipairs({'codec','original_mud_puddles','original_city_lens_cleaning_reference'}) do
    dofile(root..'/core/'..m..'.lua')
end
local J,P,L=GSA.codec,GSA.originalMudPuddles,GSA.originalCityLensCleaningReference
local f=assert(io.open(fixture,'rb'));local trace=J.decode(f:read('*a'));f:close()
assert(J.encode(P.positions())==J.encode(trace.puddles_enu))
local function close(a,b)assert(math.abs(a-b)<1e-8,tostring(a)..' vs '..tostring(b))end
local count=0
for _,sequence in ipairs(trace.sequences) do
    local state={cooldown=sequence.initial[1]}
    local lens=L.initial(sequence.initial[2]);lens.cleaning_seconds=sequence.initial[3]
    for _,row in ipairs(sequence.steps) do
        local event
        state,event=P.step(state,{position=row.position_enu,dt_s=row.dt_s,mode=row.mode,
            speed_mps=row.speed_mps,raining=row.raining},P.positions())
        if event then lens=L.apply(lens,{operation='splatter',event='mud'}) end
        close(state.cooldown,row.expected[1]);close(lens.obstruction,row.expected[2])
        close(lens.cleaning_seconds,row.expected[3]);assert(event==row.expected[4])
        count=count+1
    end
end
assert(count==11)
assert(not P.step(P.new(),{dt_s=1,position={0,0,0},mode='invalid',speed_mps=3,raining=false},P.positions()))
print('GSA_MTA_ORIGINAL_MUD_PUDDLES_PASS '..count)
