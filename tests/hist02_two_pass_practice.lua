local resource,file=assert(arg[1]),assert(arg[2])
for _,module in ipairs({'codec','science','camera','platform','quality','facades',
    'story_images','story_survey','story_bundle','drainage'}) do
    dofile(resource..'/core/'..module..'.lua')
end
local D,J=GSA.drainage,GSA.codec
local f=assert(io.open(file,'rb'));local fixture=J.decode(assert(f:read('*a')));assert(f:close())
local ref=D.original_two_pass_reference()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(fixture.contract_id==D.contract_id and fixture.platform==ref.platform)
assert(#fixture.visits==2 and fixture.visits[1].next_stage=='protected_review' and fixture.visits[2].next_stage=='protected_review')
for i,offset in ipairs({ref.west,ref.east}) do
    for j=1,3 do assert(offset[j]==fixture.visits[i].platform_offset_enu_m[j]) end
end
assert(ref.east[1]-ref.west[1]==3 and ref.platform_height_m==100)
assert(ref.first_review==fixture.visits[1].original_witness and ref.second_review==fixture.visits[2].original_witness)
assert(ref.original_check_samples==fixture.original_final_absolute_rmse_sample_count)
for _,anchor in ipairs({{0,0,0},{100,-200,14}}) do
    local a=D.two_pass_practice(anchor)
    assert(a.first.images==12 and a.first.usable_images==12 and a.first.feature_count==0)
    assert(a.first.format_valid and a.first.privacy_redacted and a.first.result.reason=='missing_features')
    assert(a.first.raining==false and a.first.absolute_rmse_m==nil)
    assert(a.second.images==24 and a.second.usable_images==24 and a.second.feature_count==12)
    assert(a.second.raining and a.second.format_valid and a.second.privacy_redacted)
    assert(a.second.checkpoint_count==4 and math.abs(a.second.absolute_rmse_m-.44)<1e-8)
    assert(a.second.result.status=='approved')
    assert(a.earlier.images==a.first.images and a.earlier.usable_images==a.first.usable_images)
    assert(a.earlier.feature_count==0 and a.earlier.result.reason=='missing_features' and a.earlier.raining==false)
end
GSA.story={}
local commands,chat={},{}
local player,other,nonplayer={kind='player'},{kind='player'},{kind='vehicle'}
function addCommandHandler(name,handler) commands[name]=handler end
function isElement(x) return x==player or x==other or x==nonplayer end
function getElementType(x) return x.kind end
function getPlayerAccount() error('practice must not access accounts') end
function getAccountData() error('practice must not access saves') end
function setAccountData() error('practice must not write saves') end
function getElementPosition() error('practice must not read live position') end
function getRealTime() error('practice must not read live clock') end
function outputChatBox(message,target)
    assert(target==player or target==other,'private output required')
    chat[#chat+1]={message=message,target=target}
end
dofile(resource..'/server/drainage.lua')
local command=assert(commands.gsadraintwopass)
command(false);command(nonplayer);assert(#chat==0)
command(player);assert(#chat==6)
local en={'no campaign credit','3.0 m baseline','not camera centers','12/12 usable views, 0/12 reconstructed drains',
    '24/24 usable views, 12/12 drains; 4 checks, 3D RMSE 0.440 m','original recorded 12 RMSE samples'}
for i,v in ipairs(en) do assert(chat[i].message:find(v,1,true) and chat[i].target==player,chat[i].message) end
command(other,'gsadraintwopass','pt');assert(#chat==12)
local pt={'sem crédito de campanha','base 3.0 m','não centros de câmera','12/12 vistas utilizáveis, 0/12 drenos',
    '24/24 vistas utilizáveis, 12/12 drenos; 4 verificações, RMSE 3D 0.440 m','original registrou 12 amostras'}
for i,v in ipairs(pt) do assert(chat[i+6].message:find(v,1,true) and chat[i+6].target==other,chat[i+6].message) end
command(player,'gsadraintwopass','invalid');assert(#chat==13 and chat[13].message:find('[en|pt]',1,true))
command(player,'gsadraintwopass','en','extra');assert(#chat==14)
print('GSA_MTA_HIST02_TWO_PASS_PRACTICE_PASS 2 2')
