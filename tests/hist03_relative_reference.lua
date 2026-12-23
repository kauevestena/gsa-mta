local resource, file=assert(arg[1]),assert(arg[2])
for _, module in ipairs({'codec','science','camera','platform','quality','facades',
    'story_images','story_survey','story_bundle','sidewalk'}) do
    dofile(resource..'/core/'..module..'.lua')
end
local W,J=GSA.sidewalk,GSA.codec
local f=assert(io.open(file,'rb'));local fixture=J.decode(assert(f:read('*a')));assert(f:close())
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(fixture.relative_rmse_limit_m==.20 and fixture.contract_id==W.contract_id)
local rows=W.reference_relative_examples()
assert(#rows==#fixture.cases and #rows==5)
for i, row in ipairs(rows) do
    local case=fixture.cases[i]
    assert(row.id==case.id and J.encode(row.measured_enu_m)==J.encode(case.measured_enu_m))
    local r=W.reference_relative_metric(case.measured_enu_m)
    assert(r.state==case.expected.state and r.evaluated_pairs==case.expected.evaluated_pairs)
    assert(row.result.state==r.state and row.result.evaluated_pairs==r.evaluated_pairs)
    if r.evaluated_pairs==0 then
        assert(r.relative_rmse_m==nil and row.result.relative_rmse_m==nil)
    else
        assert(math.abs(r.relative_rmse_m-case.expected.relative_rmse_m)<1e-12)
        assert(math.abs(row.result.relative_rmse_m-r.relative_rmse_m)<1e-12)
    end
end
local invalid=W.reference_relative_metric({curb={0,0,math.huge},foot={0,0,0}})
assert(invalid.state=='insufficient_data' and invalid.evaluated_pairs==0)
GSA.story={};GSA.story_vehicles={}
local commands,chat={},{}
local guest,other,vehicle={kind='player'},{kind='player'},{kind='vehicle'}
function addCommandHandler(name,handler) commands[name]=handler end
function isElement(x) return x==guest or x==other or x==vehicle end
function getElementType(x) return x.kind end
function getPlayerAccount() error('no account access') end
function getAccountData() error('no saved survey access') end
function setAccountData() error('no account writes') end
function outputChatBox(message,target)
    assert(target==guest or target==other,'private player output required')
    chat[#chat+1]={message=message,target=target}
end
dofile(resource..'/server/sidewalk.lua')
local cmd=assert(commands.gsasidewalkrelative)
cmd(false);cmd(vehicle);assert(#chat==0)
cmd(guest);assert(#chat==8)
local terms={'Practice only','0.000 m (passed)','0.200 m (passed)','0.212 m (failed)',
    '1 pair(s); RMSE 0.000 m (passed)','0 pair(s); insufficient data','signed Up difference','does not waive'}
for i, term in ipairs(terms) do assert(chat[i].message:find(term,1,true) and chat[i].target==guest,chat[i].message) end
cmd(other);assert(#chat==16)
for i=1,8 do assert(chat[i].message==chat[i+8].message and chat[i+8].target==other) end
print('GSA_MTA_SIDEWALK_RELATIVE_REFERENCE_PASS 5')
