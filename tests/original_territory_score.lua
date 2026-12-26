local resource,source=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_territory_score.lua')
local handle=assert(io.open(source,'rb'))
local trace=GSA.codec.decode(handle:read('*a'));handle:close()
local T=GSA.originalTerritoryScore
assert(trace.scope=='original_score_and_idle_state_only')
assert(trace.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a' and trace.source.blob=='5541f92d766a5f6a7485dcb22b16a40527af2a10')
assert(#trace.steps==17 and #trace.zones==2)
local service=assert(T.new(trace.zones))
for i,row in ipairs(trace.steps) do
    local state=assert(service.advance(row),'step '..i)
    assert(#state==2)
    for j,id in ipairs(trace.zones) do
        assert(state[j].zone_id==id)
        assert(state[j].score==row.expected.scores[j], 'score '..i..'/'..j)
        assert(state[j].idle_s==row.expected.idle_s[j], 'idle '..i..'/'..j)
    end
end
local function sample(zone,dt,gain,active,suppressed)
    return {zone=zone,dt_s=dt,gain_multiplier=gain,active_capture=active,suppressed=suppressed}
end
local zone=trace.zones[1]
local separate=assert(T.new(trace.zones))
assert(separate.advance(sample(zone,5,1,true,false))[1].score==5)
assert(service.snapshot()[1].score==0)
local snapshot=separate.snapshot()
snapshot[1].score=999
assert(separate.snapshot()[1].score==5)
local before=GSA.codec.encode(separate.snapshot())
local invalid={
    sample(zone,0,1,true,false), sample(zone,-1,1,true,false),
    sample(zone,math.huge,1,true,false), sample(zone,0/0,1,true,false),
    sample(zone,1,-0.1,true,false), sample(zone,1,1.1,true,false),
    sample(zone,1,math.huge,true,false), sample(zone,1,0/0,true,false),
    sample(' ',1,1,true,false), sample(123,1,1,true,false),
    sample(zone,1,1,1,false), sample(zone,1,1,true,0),
}
for _,row in ipairs(invalid) do
    assert(separate.advance(row)==nil)
    assert(GSA.codec.encode(separate.snapshot())==before)
end
assert(T.new({zone,zone})==nil and T.new({[2]=zone})==nil)
local enrolled=assert(separate.advance(sample('prepared_additional_zone',1,1,true,false)))
assert(#enrolled==3 and enrolled[1].score==3 and enrolled[3].score==1)
assert(separate.advance(sample(nil,1,1,false,false))[3].score==0)
print('GSA_MTA_ORIGINAL_TERRITORY_SCORE_PASS 17 12')
