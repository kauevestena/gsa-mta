local root, fixture, lifecycle_fixture = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(root .. '/core/codec.lua')
local f = assert(io.open(fixture, 'rb'))
local spec = GSA.codec.decode(f:read('*a'))
f:close()
assert(spec.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local player, visitor, car = {}, {}, {}
local command
local messages = {}
function isElement(x) return x == player or x == visitor or x == car end
function getElementType(x) return x == car and 'vehicle' or 'player' end
function addCommandHandler(name, callback)
    assert(name == 'gsadetour' and not command)
    command = callback
end
function outputChatBox(text, target)
    assert(target == player or target == visitor)
    messages[#messages+1] = {text, target}
end
local function forbidden() error('Prepared graph example touched live state') end
triggerEvent, addEventHandler, setTimer, getTickCount = forbidden, forbidden, forbidden, forbidden
setAccountData, givePlayerMoney, createPed, createVehicle = forbidden, forbidden, forbidden, forbidden
dofile(root .. '/server/city_detour_reference.lua')
local Ref = GSA.cityDetourReference
local function equal(a, b) assert(GSA.codec.encode(a) == GSA.codec.encode(b)) end
assert(#spec.route_cases == 7 and #spec.timing_cases == 4 and #spec.calm_cases == 3)
for _, c in ipairs(spec.route_cases) do
    local result = Ref.candidate(c.entry, c.destination, c.active_closures, c.proposed_closures, c.requested_duration_s)
    if c.expected_route == GSA.codec.null then
        assert(result == nil, c.id)
    else
        equal(result, {route = c.expected_route, warning_lead_s = c.warning_lead_s, duration_s = c.expected_duration_s})
    end
end
for _, c in ipairs(spec.timing_cases) do
    equal(Ref.after(c.events, c.elapsed_s), {active = c.expected_active, closures = c.expected_closures})
end
for _, c in ipairs(spec.calm_cases) do
    equal(Ref.protection(c.calm_contract, c.calm_city, c.elapsed_s), {elapsed_s = c.elapsed_s,
        spectacle_only = c.spectacle_only, threat = c.threat, hostile_stress = c.hostile_stress})
end
command(nil, 'gsadetour')
command(car, 'gsadetour')
assert(#messages == 0)
command(player, 'gsadetour')
command(visitor, 'gsadetour', 'BLOCKED', 'PT-BR')
command(player, 'gsadetour', 'overlap')
command(visitor, 'gsadetour', 'calm', 'pt')
for i = 1, 8 do assert(messages[i][2] == (math.floor((i-1)/2) % 2 == 0 and player or visitor)) end
assert(messages[2][1]:find('120 physical seconds', 1, true))
assert(messages[4][1]:find('única ponte', 1, true))
assert(messages[6][1]:find('reopens at 120 s', 1, true))
assert(messages[8][1]:find('não inicia eventos', 1, true))
command(player, 'gsadetour', 'unknown')
command(player, 'gsadetour', 'bypass', 'pt', 'unexpected')
assert(#messages == 10)
for i = 9, 10 do assert(messages[i][1]:find('/gsadetour [bypass|blocked|overlap|calm|lifecycle] [en|pt]', 1, true)) end
print('GSA_MTA_CITY_DETOUR_REFERENCE_PASS 14')

local f=assert(io.open(lifecycle_fixture,'rb'))
local trace=GSA.codec.decode(f:read('*a'));f:close()
assert(trace.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a')
assert(trace.source.blob=='97e220a07d8bf24a9295573a9f573d916bee89fa')
assert(trace.scope=='original_detached_city_event_records_only' and #trace.steps==10)
local ex=Ref.lifecycle()
for index,row in ipairs(trace.steps) do
    local original=GSA.codec.encode(row.input)
    local projected=assert(ex.apply(row.operation,row.input))
    equal(projected,{city=row.city,active=row.active,closures=row.closures,records=row.records,result=row.result})
    assert(GSA.codec.encode(row.input)==original, index)
end
local frozen=GSA.codec.encode(ex.snapshot())
for _,invalid in ipairs({
    {'step',{dt_s=-1}}, {'step',{dt_s=0/0}}, {'set_city',{enabled=1}},
    {'start',{id='bad',kind='pigeon-flock',closed={'unknown'},duration_s=10,calm_contract=false}},
    {'start',{id='pigeons',kind='pigeon-flock',closed={},duration_s=1,calm_contract=false}}}) do
    assert(ex.apply(invalid[1],invalid[2])==nil and GSA.codec.encode(ex.snapshot())==frozen)
end
local copy=ex.snapshot();copy.records[1][3]=999;assert(GSA.codec.encode(ex.snapshot())==frozen)
assert(#Ref.lifecycle().snapshot().records==0)
messages={}
command(player,'gsadetour','lifecycle','en')
command(visitor,'gsadetour','lifecycle','pt')
assert(#messages==6)
for i,row in ipairs(messages) do assert(row[2]==(i<4 and player or visitor) and #row[1]<=256) end
assert(messages[2][1]:find('0.035',1,true) and messages[3][1]:find('120 s',1,true))
assert(messages[5][1]:find('0,035',1,true) and messages[6][1]:find('120 s',1,true))
print('GSA_MTA_CITY_EVENT_LIFECYCLE_PASS 10 5 2')
