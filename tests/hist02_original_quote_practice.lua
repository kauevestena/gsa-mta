local resource,file=assert(arg[1]),assert(arg[2])
for _, module in ipairs({'codec','science','camera','platform','quality','facades',
    'story_images','story_survey','story_bundle','drainage'}) do
    dofile(resource..'/core/'..module..'.lua')
end
local D,J=GSA.drainage,GSA.codec
local f=assert(io.open(file,'rb'));local fixture=J.decode(assert(f:read('*a')));assert(f:close())
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(fixture.contract_id==D.contract_id and fixture.contract.partial_mode=='disabled')
local examples=D.original_quote_examples()
assert(#examples==7 and #examples==#fixture.cases)
for i,x in ipairs(examples) do
    local e=fixture.cases[i]
    assert(x.id==e.id and x.time==e.delivery_game_seconds and x.quality==e.quality and x.request==e.request)
    local r=assert(D.original_quote_reference(fixture.acceptance_game_seconds,e.delivery_game_seconds,e.quality,e.request))
    assert(x.result.eligible==r.eligible and x.result.reason==r.reason)
    assert(r.eligible==(e.reason==nil) and r.expired==(e.expired==true))
    for _,k in ipairs({'coords','xp','reputation','stars','reason'}) do
        assert(r[k]==e[k],e.id..' '..k..': '..tostring(r[k]))
        assert(x.result[k]==r[k])
    end
end
assert(not D.original_quote_reference(1,0,1,'auto') and not D.original_quote_reference(0,math.huge,1,'auto'))
assert(not D.original_quote_reference(0,0,1.01,'auto') and not D.original_quote_reference(0,0,.5,'unknown'))
GSA.story={}
local commands,chat={},{}
local player,other,nonplayer={kind='player'},{kind='player'},{kind='vehicle'}
function addCommandHandler(name,handler) commands[name]=handler end
function isElement(x) return x==player or x==other or x==nonplayer end
function getElementType(x) return x.kind end
function getPlayerAccount() error('practice must not access accounts') end
function getAccountData() error('practice must not access saves') end
function setAccountData() error('practice must not write saves') end
function outputChatBox(message,target)
    assert(target==player or target==other,'private player output required')
    chat[#chat+1]={message=message,target=target}
end
dofile(resource..'/server/drainage.lua')
local command=assert(commands.gsadrainquotepractice)
command(false);command(nonplayer);assert(#chat==0)
command(player);assert(#chat==9)
local en={'no campaign credit','400 Coords, 100 XP, reputation +3, 5 stars',
    '399 Coords, 100 XP','380 Coords, 100 XP','370 Coords, 100 XP',
    '0 Coords, 0 XP, reputation -1, 0 stars (expired)','342 Coords, 90 XP',
    '0 Coords, 0 XP, reputation +0, 0 stars (partial not permitted)','rules and rewards are unchanged'}
for i,v in ipairs(en) do assert(chat[i].message:find(v,1,true) and chat[i].target==player,chat[i].message) end
command(other,'gsadrainquotepractice','pt');assert(#chat==18)
assert(chat[10].message:find('sem crédito de campanha',1,true))
assert(chat[12].message:find('399 Coords, 100 XP',1,true))
assert(chat[15].message:find('(expirado)',1,true))
assert(chat[17].message:find('(parcial não permitido)',1,true))
for i=10,18 do assert(chat[i].target==other) end
command(player,'gsadrainquotepractice','invalid');assert(#chat==19 and chat[19].message:find('[en|pt]',1,true))
print('GSA_MTA_DRAINAGE_ORIGINAL_QUOTE_PRACTICE_PASS 7 2')
