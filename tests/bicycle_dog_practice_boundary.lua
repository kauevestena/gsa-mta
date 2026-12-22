local root = assert(arg[1])
local file = assert(io.open(assert(arg[2]), 'rb'))
local raw = file:read('*a')
file:close()
GSA = {}
dofile(root .. '/core/codec.lua')
local fixture = GSA.codec.decode(raw)
assert(fixture.scope=='original_bicycle_dog_tracker_not_a_mission_gate')
assert(fixture.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local command, lines, player, other = nil, {}, {}, {}
local function forbidden() error('rehearsal accessed live campaign or world') end
setmetatable(GSA, {__index=forbidden})
createPed, setElementData, takePlayerMoney, setElementHealth, fileCreate = forbidden, forbidden, forbidden, forbidden, forbidden
function addCommandHandler(name, fn) assert(name=='gsadogpractice' and command==nil); command=fn end
function outputChatBox(line, target) assert(target==player); lines[#lines+1]=line end
function isElement(x) return x==player or x==other end
function getElementType(x) return x==player and 'player' or 'vehicle' end
dofile(root .. '/server/bicycle_dog_practice.lua')
local source = {}
for _,case in ipairs(fixture.cases) do source[case.id]=case end
local function equal(actual,expected)
    assert(#actual==#expected)
    for i,row in ipairs(actual) do
        assert(row[1]==expected[i][1], row[1] .. ' expected ' .. expected[i][1])
        assert(math.abs(row[2]-expected[i][2]) <= 1e-12)
    end
end
local aliases = {'start','outside','foot','protected','distance','time','tied','treat','dismount','calm'}
for _,alias in ipairs(aliases) do
    local id, actual = GSA.bicycle_dog_practice.prepared_trace(alias)
    local case=assert(source[id])
    equal(actual,case.expect)
    equal(GSA.bicycle_dog_practice.replay(case.start,case.steps),case.expect)
    for _,lang in ipairs({'en','pt'}) do
        lines={}
        command(player,'gsadogpractice',alias,lang)
        assert(#lines==3 and lines[1]:find('30 m',1,true) and lines[1]:find('40 m',1,true))
        assert(lines[2]:find(string.format('%.3f s', actual[#actual][2]),1,true))
        assert(lines[3]:find(lang=='en' and 'unharmed' or 'ilesa',1,true))
        if alias=='treat' then assert(lines[2]:find(lang=='en' and 'free treat' or 'petisco gratuito',1,true)) end
    end
    source[id]=nil
end
assert(next(source)==nil)
lines={}
command(nil,'gsadogpractice','treat','en')
command(other,'gsadogpractice','treat','en')
assert(#lines==0)
command(player,'gsadogpractice','treat','xx')
assert(#lines==1 and lines[1]:find('Use /gsadogpractice',1,true))
print('GSA_MTA_ORIGINAL_BICYCLE_DOG_PRACTICE_PASS 10 20')
