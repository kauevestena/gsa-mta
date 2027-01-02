local root,fixture=assert(arg[1]),assert(arg[2])
for _,m in ipairs({'codec','original_early_alley_dogs'}) do dofile(root..'/core/'..m..'.lua') end
local J,P=GSA.codec,GSA.originalEarlyAlleyDogs
local f=assert(io.open(fixture,'rb'));local trace=J.decode(f:read('*a'));f:close()
local count=0
for _,row in ipairs(trace.cases) do
    local dogs=P.new();local i=row.dog_index+1;local d=dogs[i];local initial=row.before
    d.active=initial[1];d.position[1]=d.position[1]+initial[2]
    d.elapsed=initial[3];d.cooldown=initial[4];d.bark_cooldown=initial[5];d.contact=initial[6]
    local old=J.encode(dogs);local result,handled=P.pacify(dogs)
    assert(handled==row.handled and J.encode(dogs)==old)
    local got=result[i];local home=P.positions()[i]
    assert(J.encode({got.active,got.position[1]-home[2],got.elapsed,got.cooldown,got.bark_cooldown,got.contact})==J.encode(row.after))
    for j,other in ipairs(result) do if j~=i then assert(J.encode(other)==J.encode(dogs[j])) end end
    count=count+1
end
assert(count==4)
print('GSA_MTA_ORIGINAL_EARLY_DOG_PACIFICATION_PASS '..count)
