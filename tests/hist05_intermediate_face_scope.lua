local resource,inputs,expected=assert(arg[1]),assert(arg[2]),assert(arg[3])
for _,m in ipairs({'codec','bus_lane','bus_inventory'}) do dofile(resource..'/core/'..m..'.lua') end
local I,J=GSA.bus_inventory,GSA.codec
local function read(path)
    local f=assert(io.open(path,'rb'));local data=J.decode(assert(f:read('*a')));assert(f:close());return data
end
local source=read(inputs);local answers=read(expected)
local examples=I.intermediate_scope_examples()
assert(J.encode(examples)==J.encode(source),'Original shared input differs')
for _,id in ipairs({'inclusive-limit','one-more-invalid'}) do
    local r=I.scope(examples.cases[id],examples.faces)
    local e=answers[id]
    assert(J.encode(r.full_selected_sweep_ids)==J.encode(e.full_selected_sweep_ids))
    assert(J.encode(r.fraction_face_ids)==J.encode(e.fraction_face_ids))
    assert(r.valid_face_count==e.valid_face_count and r.valid_image_fraction_passed==e.valid_image_fraction_passed)
    assert(math.abs(r.valid_image_fraction-e.valid_image_fraction)<1e-12)
end
assert(not I.scope({},examples.faces).valid_image_fraction_passed)
assert(not pcall(I.scope,{'unknown'},examples.faces))
local commands,chat={},{}
local person,other,vehicle={kind='player'},{kind='player'},{kind='vehicle'}
function addCommandHandler(name,handler) commands[name]=handler end
function addEventHandler() end
function isElement(x) return x==person or x==other or x==vehicle end
function getElementType(x) return x.kind end
function getPlayerAccount() error('No account access') end
function getTime() error('No actual clock access') end
function getPedOccupiedVehicle() error('No vehicle access') end
function getAccountData() error('No career reads') end
function setAccountData() error('No campaign writes') end
function outputChatBox(message,player)
    assert(player==person or player==other,'Private output only')
    chat[#chat+1]={text=message,player=player}
end
dofile(resource..'/server/bus_lane_practice.lua')
local command=assert(commands.gsabusfractionpractice)
command(false);command(vehicle);assert(#chat==0)
command(person);assert(#chat==6)
local en={'no campaign progress','eligible failed face remains','9/10 = 90.00% (PASSES); 14 selected faces, 4 outside',
    '9/11 = 81.82% (FAILS); 15 selected faces, 4 outside','09:59:59, 16:00:00','does not assess privacy'}
for i,x in ipairs(en) do assert(chat[i].text:find(x,1,true) and chat[i].player==person,chat[i].text) end
command(other,'gsabusfractionpractice','pt');assert(#chat==12)
assert(chat[9].text:find('9/10 = 90,00% (PASSA)',1,true))
assert(chat[10].text:find('9/11 = 81,82% (NÃO PASSA)',1,true))
for i=7,12 do assert(chat[i].player==other) end
print('GSA_MTA_BUS_SHARED_FRACTION_PRACTICE_PASS 2 2')
