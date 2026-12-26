local resource,source=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_f16_countermeasures.lua')
dofile(resource..'/core/original_territory_score.lua')
dofile(resource..'/core/original_countermeasure_score.lua')
local f=assert(io.open(source,'rb'));local trace=GSA.codec.decode(f:read('*a'));f:close()
assert(trace.scope=='original_countermeasure_score_projection_only')
assert(trace.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a')
assert(trace.source.tracker_blob=='5541f92d766a5f6a7485dcb22b16a40527af2a10')
assert(trace.source.coordinator_blob=='c8239a3683aff3bf93739db1c4204fd7166bfaab')
assert(#trace.steps==12)
local service=assert(GSA.originalCountermeasureScore.new(trace.zones))
for _,row in ipairs(trace.steps) do
    local actual=assert(service.advance(row));local expect=row.expected
    assert(actual.gain_multiplier==expect.gain_multiplier and actual.suppressed==expect.suppressed and actual.displayed_level==expect.displayed_level)
    for j,z in ipairs(actual.zones) do
        assert(z.zone_id==trace.zones[j] and z.score==expect.scores[j] and z.idle_s==expect.idle_s[j])
    end
end
local before=GSA.codec.encode(service.snapshot())
local invalid={
    {zone=' ',dt_s=1,active_capture=true,countermeasures=trace.steps[1].countermeasures},
    {zone=trace.zones[1],dt_s=0,active_capture=true,countermeasures=trace.steps[1].countermeasures},
    {zone=trace.zones[1],dt_s=1,active_capture=1,countermeasures=trace.steps[1].countermeasures},
    {zone=trace.zones[1],dt_s=1,active_capture=true,countermeasures={}},
}
for _,row in ipairs(invalid) do assert(service.advance(row)==nil and GSA.codec.encode(service.snapshot())==before) end
local snapshot=service.snapshot();snapshot[1].score=999
assert(GSA.codec.encode(service.snapshot())==before)
print('GSA_MTA_ORIGINAL_COUNTERMEASURE_SCORE_PASS 12 4')
