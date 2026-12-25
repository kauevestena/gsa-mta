local resource, fixture, voice_fixture, attitude_fixture = assert(arg[1]), assert(arg[2]), assert(arg[3]), assert(arg[4])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/gimbalina_recovery.lua')
dofile(resource .. '/core/park_sprint.lua')
local f = assert(io.open(fixture, 'rb'))
local shared = GSA.codec.decode(f:read('*a'))
f:close()
assert(shared.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local player, other, vehicle = {}, {}, {}
local command, writes = nil, {}
function addCommandHandler(name, cb)
    assert(name == 'gsagimbalina' and command == nil)
    command = cb
end
function isElement(x) return x == player or x == other or x == vehicle end
function getElementType(x) return x == vehicle and 'vehicle' or 'player' end
function outputChatBox(message, who)
    assert(who == player or who == other)
    writes[#writes + 1] = {message, who}
end
local function forbidden() error('Prepared practice touched live state') end
getPlayerAccount, getAccountData, setAccountData, givePlayerMoney = forbidden, forbidden, forbidden, forbidden
createPed, createPickup, triggerEvent, addEventHandler, setTimer = forbidden, forbidden, forbidden, forbidden, forbidden
dofile(resource .. '/server/gimbalina_practice.lua')
local count = 0
for i, name in ipairs({'ordinary', 'retreat'}) do
    local actual = GSA.gimbalinaPractice.replay(name)
    local expected = shared.cases[i].steps
    assert(#actual == #expected)
    for j, row in ipairs(actual) do
        for k, v in pairs(expected[j].expected) do assert(row[k] == v, expected[j].id .. ': ' .. k) end
        for k, v in pairs(row) do assert(expected[j].expected[k] == v, expected[j].id .. ': ' .. k) end
        count = count + 1
    end
end
assert(count == 21)
command(nil, 'gsagimbalina', 'office')
command(vehicle, 'gsagimbalina', 'corn')
assert(#writes == 0)
command(player, 'gsagimbalina', 'corn', 'pt-br')
assert(#writes == 2 and writes[1][2] == player and writes[2][2] == player)
assert(writes[2][1]:find('70 para 40', 1, true) and writes[2][1]:find('0.25 s', 1, true))
command(other, 'gsagimbalina', 'retreat')
assert(#writes == 4 and writes[4][2] == other and writes[4][1]:find('5 consecutive seconds', 1, true))
command(player, 'gsagimbalina', 'office')
assert(#writes == 6 and writes[6][1]:find('unharmed at 0 stress', 1, true)
    and writes[6][1]:find('1 recorded retreat', 1, true))
command(player, 'gsagimbalina', 'unknown')
command(other, 'gsagimbalina', 'corn', 'bad')
command(player, 'gsagimbalina', 'office', 'en', 'extra')
for i = 7, 9 do assert(writes[i][1]:find('/gsagimbalina <corn|retreat|office|subtitle|attitude|bank> [en|pt]', 1, true)) end
assert(#writes == 9)
print('GSA_MTA_GIMBALINA_PRACTICE_COMMAND_PASS 21')
local v = assert(io.open(voice_fixture, 'rb'))
local voice = GSA.codec.decode(v:read('*a'))
v:close()
assert(voice.scope == 'read_only_mascot_subtitle' and voice.cue.id == 'npc_gimbalina_calm_cluck')
assert(voice.cue.speaker_id == 'gimbalina')
local old_apply = GSA.gimbalinaRecovery.apply
GSA.gimbalinaRecovery.apply = forbidden
command(player, 'gsagimbalina', 'subtitle', 'en-us')
command(other, 'gsagimbalina', 'subtitle', 'pt-br')
GSA.gimbalinaRecovery.apply = old_apply
assert(#writes == 13)
assert(writes[10][2] == player and writes[11][2] == player)
assert(writes[12][2] == other and writes[13][2] == other)
assert(writes[10][1]:find('read-only', 1, true) and writes[12][1]:find('somente leitura', 1, true))
assert(writes[11][1] == '[GSA Reference] Gimbalina: ' .. voice.cue.text['en-US'])
assert(writes[13][1] == '[GSA Reference] Gimbalina: ' .. voice.cue.text['pt-BR'])
print('GSA_MTA_GIMBALINA_ORIGINAL_SUBTITLE_PASS 2')

local v=assert(io.open(attitude_fixture,'rb'))
local attitude=GSA.codec.decode(v:read('*a'));v:close()
assert(attitude.suite=='gimbalina-head-attitude/0.1.0' and attitude.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local expected={}
for _,c in ipairs(attitude.attitude) do expected[c.id]=c end
local rows=GSA.gimbalinaPractice.attitude_examples()
assert(#rows==4)
for _,r in ipairs(rows) do
    local c=assert(expected[r.id])
    assert(r.stress==c.stress and r.steady==c.steady)
    for k=1,2 do
        assert(math.abs(math.rad(r.body[k])-c.body[k])<1e-10)
        assert(math.abs(r.residual[k]-c.residual[k])<1e-10)
    end
end
local old_apply=GSA.gimbalinaRecovery.apply
GSA.gimbalinaRecovery.apply=forbidden
command(player,'gsagimbalina','attitude','en')
command(other,'gsagimbalina','attitude','pt')
GSA.gimbalinaRecovery.apply=old_apply
assert(#writes==25)
for i=14,19 do assert(writes[i][2]==player) end
for i=20,25 do assert(writes[i][2]==other) end
assert(writes[15][1]:find('not their vector magnitude',1,true))
assert(writes[16][1]:find('(+4.9, -4.9) deg: steady',1,true))
assert(writes[17][1]:find('(+5.1, +0.0) deg: unsteady',1,true))
assert(writes[18][1]:find('(+4.0, -4.0) deg: steady',1,true))
assert(writes[19][1]:find('(+6.5, +0.0) deg: unsteady',1,true))
assert(writes[21][1]:find('não a magnitude do vetor',1,true))
assert(writes[22][1]:find('(+4.9, -4.9) graus: estável',1,true))
assert(writes[25][1]:find('(+6.5, +0.0) graus: instável',1,true))
print('GSA_MTA_GIMBALINA_ATTITUDE_LESSON_PASS 4 2')

local cases={}
for _,c in ipairs(attitude.bank) do cases[c.id]=c end
local bank=GSA.gimbalinaPractice.bank_examples()
assert(#bank==4)
for _,r in ipairs(bank) do
    local c=assert(cases[r.id])
    assert(r.mode==c.mode and r.riding==c.riding)
    for _,k in ipairs({'old_heading','heading','dt_s','speed','steer','old_bank'}) do
        assert(math.abs(r[k]-c[k])<1e-10, r.id..': '..k)
    end
    assert(math.abs(r.roll-c.expected_roll)<1e-10, r.id)
end
GSA.gimbalinaRecovery.apply=forbidden
command(player,'gsagimbalina','bank','en')
command(other,'gsagimbalina','bank','pt')
GSA.gimbalinaRecovery.apply=old_apply
assert(#writes==37)
for i=26,31 do assert(writes[i][2]==player) end
for i=32,37 do assert(writes[i][2]==other) end
assert(writes[28][1]:find('+2 degree turn; bank +10.01 deg.',1,true))
assert(writes[29][1]:find('+14.32 deg relaxes to +11.77 deg.',1,true))
assert(writes[30][1]:find('-3.09 deg.',1,true))
assert(writes[31][1]:find('+8.02 deg.',1,true))
assert(writes[34][1]:find('giro de +2 graus; inclinação +10.01 graus.',1,true))
assert(writes[35][1]:find('+14.32 graus diminui para +11.77 graus.',1,true))
assert(writes[36][1]:find('-3.09 graus.',1,true))
assert(writes[37][1]:find('+8.02 graus.',1,true))
print('GSA_MTA_GIMBALINA_BANK_LESSON_PASS 4 2')
