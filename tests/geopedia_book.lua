local root,fixture,index=assert(arg[1]),assert(arg[2]),assert(arg[3])
for _,m in ipairs({'codec','science','camera','platform','quality','facades','progression','story_images',
    'story_survey','story_bundle', 'story_photo_custody','drainage','drainage_story_custody','sidewalk','sidewalk_story_custody','signs','signs_story_custody'}) do
    dofile(root..'/core/'..m..'.lua')
end
local function read(path) local h=assert(io.open(path,'rb'));local x=GSA.codec.decode(h:read('*a'));h:close();return x end
local shared,titles=read(fixture),read(index)
assert(shared.scope=='original_geopedia_unlock_reference_not_port_awards')
assert(shared.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local key='gsa.story.hist01.v1'
local commands,chat={},{}
local writes,fail=0,false
local p={account={['gsa.facade.training.v1']='unrelated training'}}
local other,guest,bad={account={}},{account={guest=true}},{account={[key]='bad-json'}}
function addCommandHandler(n,fn) commands[n]=fn end
function isElement(x) return type(x)=='table' end
function getElementType(x) return x.vehicle and 'vehicle' or 'player' end
function getPlayerAccount(x) return x.account end
function isGuestAccount(x) return x.guest==true end
function getAccountData(a,k) assert(k==key,'Unexpected account read: '..k);return a[k] or false end
function setAccountData(a,k,v) assert(k==key);if fail then return false end;writes=writes+1;a[k]=v;return true end
function outputChatBox(s,who) chat[#chat+1]={s,who} end
dofile(root..'/server/story.lua')
dofile(root..'/server/geopedia_book.lua')
local Book,Story=GSA.geopedia_book,GSA.story
local expected={}
for _,row in ipairs(shared.entries) do
    if row.milestone=='M2' and not row.collectible then
        for _,title in ipairs(titles.entries) do
            if title.concept==row.concept then expected[#expected+1]={id=row.id,en=title.original_title['en-US'],pt=title.original_title['pt-BR']} end
        end
    end
end
assert(#expected==4)
local function status(person,open)
    local prior,count=GSA.codec.encode(person.account),writes
    local rows=assert(Book.status(person));assert(#rows==4)
    for i,row in ipairs(rows) do assert(row.id==expected[i].id and row.en==expected[i].en and row.pt==expected[i].pt and row.unlocked==open) end
    assert(writes==count and GSA.codec.encode(person.account)==prior)
end
status(p,false);status(other,false)
assert(Story.start(p,'ordinary','HIST-01')=='started');status(p,false)
local report={delivery_format='gsa_bundle_v1',format_valid=true,privacy_redacted=false,
    cell_size_m=2,area_coverage=.90,valid_image_fraction=.80,feature_ids={}}
for i=1,20 do report.feature_ids[i]=string.format('facade_%02d',i) end
assert(Story.deliver(p,'contract_hist_01',report)=='qc_failed');status(p,false)
report.privacy_redacted=true;fail=true
assert(Story.deliver(p,'contract_hist_01',report)=='save_failed');status(p,false)
fail=false
assert(Story.deliver(p,'contract_hist_01',report)=='settled')
status(p,true);status({account=p.account},true);status(other,false)
assert(Story.deliver(p,'contract_hist_01',report)=='already_settled');status(p,true)
local _,why=Book.status(guest);assert(why=='login_required')
local _,problem=Book.status(bad);assert(problem=='invalid_save')
local before=writes
commands.gsageobook(p,'gsageobook','en')
assert(#chat==6 and chat[2][1]:find('Unlocked · '..expected[1].en,1,true))
commands.gsageobook(other,'gsageobook','pt')
assert(#chat==12 and chat[8][1]:find('Pendente · '..expected[1].pt,1,true))
commands.gsageobook(guest,'gsageobook','en');assert(#chat==13 and chat[13][1]:find('Sign in',1,true))
commands.gsageobook(bad,'gsageobook','en');assert(#chat==14 and chat[14][1]:find('could not be verified',1,true))
commands.gsageobook(p,'gsageobook','es');assert(#chat==15 and chat[15][1]:find('/gsageobook',1,true))
commands.gsageobook({vehicle=true},'gsageobook','en');assert(#chat==15 and writes==before)
print('GSA_MTA_GEOPEDIA_M2_COMMITTED_BOOK_PASS 4')
local state={}
for _,step in ipairs(shared.prepared_replay) do
    local prior=GSA.codec.encode(state)
    local value=step.value
    if value==GSA.codec.null then value=nil end
    local next_state,added=Book.reference_step(state,step.action,value)
    assert(next_state and #next_state==step.unlocked_count)
    assert(GSA.codec.encode(added)==GSA.codec.encode(step.added_ids))
    assert(GSA.codec.encode(state)==prior)
    state=next_state
end
assert(GSA.codec.encode(state)==GSA.codec.encode(shared.final_unlocked_ids))
for _,invalid in ipairs({-1,7,2.5,'3'}) do
    assert(not Book.reference_step(state,'platform',invalid))
end
assert(not Book.reference_step({'geopedia_card_mercator'},'platform',6))
assert(not Book.reference_step(state,'milestone','unknown'))
local before_reference=#chat
local original_read=getAccountData
getAccountData=function() error('Reference chronology may not read account state') end
commands.gsageobook(guest,'gsageobook','reference','en')
assert(#chat==before_reference+10 and chat[before_reference+1][1]:find('not your campaign book',1,true))
assert(chat[before_reference+2][1]:find('M1: +2, total 2.',1,true))
assert(chat[before_reference+3][1]:find('M2: +4, total 6.',1,true))
assert(chat[before_reference+6][1]:find('Level 3: +9, total 17.',1,true))
assert(chat[before_reference+8][1]:find('Level 1: +0, total 21.',1,true))
assert(chat[before_reference+9][1]:find('Level 5: +1, total 22.',1,true))
assert(chat[before_reference+10][1]:find('8 collectible',1,true))
for i=before_reference+1,#chat do assert(chat[i][2]==guest) end
commands.gsageobook(other,'gsageobook','reference','pt')
assert(chat[before_reference+16][1]:find('Nível 3: +9, total 17.',1,true))
assert(chat[#chat][1]:find('nenhum item é concedido',1,true))
assert(writes==before)
getAccountData=original_read
print('GSA_MTA_GEOPEDIA_REFERENCE_REPLAY_PASS 13 22')
