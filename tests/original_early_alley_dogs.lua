local root,fixture=assert(arg[1]),assert(arg[2])
for _,m in ipairs({'codec','original_early_alley_dogs'}) do dofile(root..'/core/'..m..'.lua') end
local J,P=GSA.codec,GSA.originalEarlyAlleyDogs
local f=assert(io.open(fixture,'rb'));local trace=J.decode(f:read('*a'));f:close()
assert(J.encode(P.positions())==J.encode(trace.homes))
local function close(a,b)assert(math.abs(a-b)<1e-8,tostring(a)..' vs '..tostring(b))end
local count=0
for _,sequence in ipairs(trace.sequences) do
    local dogs=P.new()
    for _,row in ipairs(sequence.steps) do
        local before=J.encode(dogs)
        local next,events=P.step(dogs,{position={500096+row.east_offset,7400002,100},dt_s=row.dt,mode=row.mode,protected=row.protected,fled=row.fled})
        assert(J.encode(dogs)==before,'prior mutated')
        dogs=assert(next);local d,e=dogs[1],events[1]
        local expected=row.expected
        assert(d.active==expected[1] and e.warning==expected[5] and e.bark==expected[6] and e.contact==expected[7])
        close(d.elapsed,expected[2]);close(d.cooldown,expected[3]);close(d.position[1]-500096,expected[4])
        if e.contact then close(e.stumble_s,1.2);close(e.blur_floor_s,.9);close(e.stress_increment,20);close(e.throttle_cap,.25);close(e.brake_floor,.4)
        else assert(e.stumble_s==nil) end
        assert(not dogs[2].active and not dogs[3].active)
        count=count+1
    end
end
assert(count==18)
local d=P.new()
local function step(s,e,n,dt,protected)
    return P.step(s,{position={e,n,500},dt_s=dt,mode='Handcart',protected=protected or false,fled=false})
end
d=assert(step(d,500172,7400138,.1))
assert(d[2].active)
d=assert(step(d,500120,7400306.5,.1))
assert(not d[2].active and d[2].cooldown==35 and d[3].active)
d=assert(step(d,500120,7400306.5,.1,true))
assert(not d[3].active and d[3].cooldown==0 and d[3].position[2]==7400306.5)
assert(not P.step(d,{position={0,0,0},dt_s=-1,mode='Handcart',protected=false,fled=false}))
d[1].active=true;d[2].active=true
assert(not step(d,500096,7400002,.1))
print('GSA_MTA_ORIGINAL_EARLY_ALLEY_DOGS_PASS '..count..' 5')
