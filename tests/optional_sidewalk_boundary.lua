local resource = assert(arg[1])
for _, module in ipairs({'codec', 'science', 'camera', 'platform', 'quality', 'facades',
    'story_images', 'story_survey', 'story_bundle', 'sidewalk'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end
local J = GSA.codec
local cmd, chat, writing_failed = {}, {}, false
local player = {account={['gsa.story.hist03.survey.v1']='permanent story witness',
    ['gsa.story.hist01.v1']='separate campaign witness', ['gsa.fleet.v1']='separate fleet witness'},
    x=20, y=40, z=2}
local another = {account={}, x=20, y=40, z=2}
local guest = {account={guest=true}, x=20, y=40, z=2}
local key = 'gsa.optional_sidewalk.loop_b_3.v1'
local untouched = J.encode(player.account)

function addCommandHandler(name, fn) cmd[name] = fn end
function isElement(p) return type(p) == 'table' end
function getElementType(p) return p.element_type or 'player' end
function getPlayerAccount(p) return p.account end
function isGuestAccount(a) return a.guest == true end
function getAccountData(a, k) return a[k] or false end
function setAccountData(a, k, value)
    assert(k == key, 'Attempt to modify story, economy, or another survey')
    if writing_failed then return false end
    a[k] = value
    return true
end
function outputChatBox(line, p)
    assert(p == player or p == another or p == guest)
    assert(#line < 256)
    chat[#chat+1] = {line, p}
end
function getElementPosition(p) return p.x, p.y, p.z end
function getElementDimension(p) return p.dimension or 0 end
function getElementInterior(p) return p.interior or 0 end
function isPedDead(p) return p.dead == true end
function getPedOccupiedVehicle(p) return p.vehicle or false end
function isPedOnGround(p) return not p.airborne end
function getElementVelocity(p) return p.vx or 0, p.vy or 0, p.vz or 0 end

local function action(actor, args, expected, opt)
    local previous = #chat
    cmd.gsasidejob(actor,'gsasidejob',args,opt)
    if expected then
        local found = false
        for i = previous+1,#chat do
            assert(chat[i][2] == actor)
            found = found or chat[i][1]:find(expected, 1, true)
        end
        assert(found, expected)
    else
        assert(#chat == previous)
    end
end
local function shoot(index, pass, expected)
    player.x, player.y = 18 + index*25, 40 + (pass-1)*2
    action(player,'capture',expected)
end
dofile(resource .. '/server/optional_sidewalk.lua')
action(false,'start')
action({element_type='console'},'start')
action(player,nil,'segments 05, 07 and 08')
action(guest,'start','Log in')
assert(not guest.account[key] and J.encode(player.account) == untouched)
player.airborne=true
action(player,'start','Stand outdoors')
player.airborne=false
writing_failed=true
action(player,'start','Site save failed')
assert(not player.account[key])
writing_failed=false
action(player,'start','handcart stand-in')
local empty = player.account[key]
assert(J.decode(empty).offer_id == 'proc_calcadas_sidewalks_loop_b_3')
action(player,'start','status to resume')
assert(player.account[key] == empty)
action(another,'status','start first')
assert(not another.account[key])
player.dimension=1
shoot(5,1,'world where you set up')
player.dimension=0
player.vehicle=true
shoot(5,1,'Use the camera on foot')
player.vehicle=false
shoot(6,1,'not assigned')
assert(player.account[key] == empty)
writing_failed=true
shoot(5,1,'save failed')
assert(player.account[key] == empty)
writing_failed=false
for _, index in ipairs({5,7,8}) do
 for pass=1,2 do shoot(index,pass,string.format('sidewalk_seg_%02d pass %d saved.',index,pass)) end
end
action(player,'qc','redact before QC')
action(player,'redact','masks applied')
action(player,'qc','relative checks failed')
shoot(0,1,'control_1 pass 1 saved')
shoot(0,2,'control_2 pass 2 saved')
action(player,'qc','redact before QC')
action(player,'redact','masks applied')
local approved = player.account[key]
local reconnect = player
player = {account=reconnect.account,x=18,y=40,z=2}
action(player,'qc','QC passed: 3 segments')
action(player,'qc','No payout or story credit')
assert(player.account[key] == approved)
action(another,'qc','start first')
action(player,'reset','reset confirm')
assert(player.account[key] == approved)
writing_failed=true
action(player,'reset','Survey kept','confirm')
assert(player.account[key] == approved)
writing_failed=false
action(player,'reset','Starter survey reset','confirm')
player.account[key] = nil
assert(J.encode(player.account) == untouched)
print('GSA_MTA_UNIVERSITY_STARTER_FIELD_PASS capture, rework, reconnect, privacy, exact QC and no payout')
