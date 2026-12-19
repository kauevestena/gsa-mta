local resource = assert(arg[1])
for _, module in ipairs({'codec', 'science', 'camera', 'platform', 'quality', 'facades',
    'story_images', 'story_survey', 'story_bundle', 'drainage'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end
local D,J=GSA.drainage,GSA.codec
local origin={0,0,0}
local function shoot(survey, target, side, wet)
    return D.capture(survey,{(target-1)*15+side*2,0,0},{5,0,0},wet)
end
local legacy=D.new(origin,0,0,'ordinary')
assert(shoot(legacy,1,-1).pixel and shoot(legacy,1,1).pixel)
assert(shoot(legacy,2,-1).reason=='rain_blur')
local weather=D.new(origin,0,0,'ordinary',nil,D.captured_weather_model)
assert(not D.inspect(weather).raining)
local initial=J.encode(weather)
local unavailable,why=shoot(weather,1,-1)
assert(not unavailable and why=='weather_unavailable' and J.encode(weather)==initial)
assert(shoot(weather,1,-1,true).reason=='rain_blur' and D.inspect(weather).raining)
for i=1,4 do
    assert(shoot(weather,1,i%2==0 and 1 or -1,false).pixel)
    assert(not D.inspect(weather).raining)
end
local before=D.inspect(weather)
assert(before.images==5 and before.usable_images==4 and before.feature_count==1)
weather.exposure='short'
assert(shoot(weather,2,-1,true).pixel and D.inspect(weather).raining)
local saved=J.encode(weather)
local replay=D.restore(J.decode(saved),'ordinary')
assert(J.encode(replay)==saved and J.encode(D.inspect(replay))==J.encode(D.inspect(weather)))
assert(J.encode(D.build(replay))==J.encode(D.build(weather)))
replay.exposures[2].wet_at_capture=nil
assert(not pcall(D.restore,replay,'ordinary'))
local changed=J.decode(saved)
changed.exposures[2].wet_at_capture='false'
assert(not pcall(D.restore,changed,'ordinary'))
local calm=D.new(origin,0,0,'calm')
assert(not shoot(calm,1,-1,true) and #calm.exposures==0 and shoot(calm,1,-1).pixel)
assert(not pcall(D.new,origin,0,0,'calm',nil,D.captured_weather_model))
assert(not pcall(D.new,origin,0,0,'drainage_east','proc_drenagem_drainage_east_7',D.captured_weather_model))
assert(not pcall(D.new,origin,0,0,'ordinary',nil,'unknown-clock'))
print('GSA_MTA_HIST02_CAPTURE_WEATHER_PASS')
