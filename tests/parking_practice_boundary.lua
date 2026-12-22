local root = assert(arg[1])
local file = assert(io.open(assert(arg[2]),'rb'))
local raw = file:read('*a')
file:close()
GSA = {}
dofile(root .. '/core/codec.lua')
local fixtures = GSA.codec.decode(raw)
assert(fixtures.version == '0.1.0' and fixtures.scope == 'original_city_parking_not_a_mission_gate')
assert(fixtures.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local cmd, lines, player, other = nil, {}, {}, {}
local function no_world() error('parking practice touched live game state') end
setmetatable(GSA, {__index=no_world})
setElementData, setPlayerMoney, takePlayerMoney, givePlayerMoney = no_world, no_world, no_world, no_world
setElementHealth, setVehicleDamageProof, dbExec, fileCreate = no_world, no_world, no_world, no_world
function addCommandHandler(name, fn) assert(name=='gsaparkingpractice' and cmd==nil); cmd=fn end
function outputChatBox(line, target) assert(target==player); lines[#lines+1]=line end
function isElement(element) return element==player or element==other end
function getElementType(element) return element==player and 'player' or 'vehicle' end
dofile(root .. '/server/parking_practice.lua')
local cases = {}
for _,case in ipairs(fixtures.cases) do cases[case.id]=case end
local aliases = {'pay','funds','refuse','leave','calm','eligibility'}
local function eq(a,b)
    assert(#a==#b)
    for i=1,#a do
        assert(#a[i]==#b[i])
        for k=1,#a[i] do assert(a[i][k]==b[i][k], table.concat(a[i],':') .. ' should equal ' .. table.concat(b[i],':')) end
    end
end
for _,alias in ipairs(aliases) do
    local id, exact = GSA.parking_practice.prepared_trace(alias)
    local case = assert(cases[id])
    eq(exact,case.expect)
    eq(GSA.parking_practice.replay(case.balance,case.prior_cosmetic or 0,case.steps),case.expect)
    for _,lang in ipairs({'en','pt'}) do
        lines={}
        cmd(player,'gsaparkingpractice',alias,lang)
        assert(#lines==3 and lines[2]:find(exact[#exact][2] .. ' Coords',1,true))
        assert(lines[3]:find(lang=='en' and 'no balance' or 'não altera saldo',1,true))
        if alias=='funds' then assert(lines[2]:find(lang=='en' and 'offer open' or 'oferta aberta',1,true)) end
    end
    cases[id]=nil
end
assert(next(cases)==nil)
lines={}
cmd(nil,'gsaparkingpractice','pay','en')
cmd(other,'gsaparkingpractice','pay','en')
assert(#lines==0)
cmd(player,'gsaparkingpractice','unsafe','en')
assert(#lines==1 and lines[1]:find('Use /gsaparkingpractice',1,true))
print('GSA_MTA_ORIGINAL_PARKING_PRACTICE_PASS 6 12')
