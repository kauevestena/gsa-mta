local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_calm_policy.lua')
local P,C=GSA.originalCalmPolicy,GSA.codec
local f=assert(io.open(fixture,'rb'));local trace=C.decode(f:read('*a'));f:close()
assert(trace.scope=='original_calm_policy_coordinator_reference_only')
assert(trace.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a')
assert(trace.source.blob=='e55ddfcbe53d9904d7682576ea668ace3aeacf0a')
assert(#trace.steps==18)
local service=P.new()
for i,row in ipairs(trace.steps) do
    local before=C.encode(row.input)
    local result=assert(service.apply(row.operation,row.input))
    assert(C.encode(result)==C.encode(row.expected),i..':'..row.operation..' '..C.encode(result))
    assert(C.encode(row.input)==before)
end
local before=C.encode(service.snapshot())
local actions={{'queue',{event_id=''}},{'register_dog',{dog_id='bad',distance_m=0/0}},
    {'step_dog',{dog_id='no_dog',dt_s=1,distance_m=0}},{'set_city',{enabled=1}},
    {'set_contract',{enabled=true,reserved_area_id=0}}}
for _,row in ipairs(actions) do
    assert(service.apply(row[1],row[2])==nil and C.encode(service.snapshot())==before)
end
local copy=service.snapshot();copy.dogs[1].elapsed_s=999
assert(C.encode(service.snapshot())==before)
assert(P.new().snapshot().pending_count==0)
local f=assert(io.open(resource..'/meta.xml'));local meta=f:read('*a');f:close()
assert(meta:find('<script src="core/original_calm_policy.lua" type="server" />',1,true))
assert(meta:find('<script src="server/calm_policy_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,commands={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,fn) commands[name]=fn end
function outputChatBox(line,to)
    assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to}
end
function getAccountData() error('No account reads') end
function setAccountData() error('No account writes') end
function createPed() error('No actor spawn') end
function triggerClientEvent() error('No client events') end
dofile(resource..'/server/calm_policy_reference.lua')
local cmd=assert(commands.gsacalmpolicy)
for i,lang in ipairs({'en','pt'}) do
    notes={};cmd(players[i],'gsacalmpolicy',lang);assert(#notes==4)
    for _,n in ipairs(notes) do assert(n.to==players[i]) end
    assert(notes[1].line:find('2',1,true) and notes[1].line:find('0',1,true))
    assert(notes[2].line:find(lang=='pt' and '2,5' or '2.5',1,true))
    assert(notes[3].line:find(lang=='pt' and 'contrato calmo' or 'calm contract',1,true))
    assert(notes[4].line:find('0',1,true))
end
notes={};cmd({},'gsacalmpolicy','en');assert(#notes==0)
notes={};cmd(players[1],'gsacalmpolicy','bad');assert(#notes==1)
notes={};cmd(players[1],'gsacalmpolicy','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_CALM_POLICY_PASS 18 5 2')
