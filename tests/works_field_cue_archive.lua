local resource,file=assert(arg[1]),assert(arg[2])
GSA={};dofile(resource..'/core/codec.lua')
local f=assert(io.open(file,'rb'));local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and fixture.mission_id=='HIST-10' and #fixture.cues==15)
local p,q,v={},{},{};local command;local calls={}
function addCommandHandler(n,h) assert(n=='gsaworksfield');command=h end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(s,x) assert(x==p or x==q);calls[#calls+1]={s,x} end
local function blocked() error('Accessed live career or hazard state') end
getPlayerAccount,getAccountData,setAccountData,getElementPosition,givePlayerMoney,triggerEvent,triggerClientEvent=
blocked,blocked,blocked,blocked,blocked,blocked,blocked
dofile(resource..'/server/works_field_cue_archive.lua')
local read=GSA.worksFieldCueArchive.read
local groups={briefing={1,2},transfer={3,4,5,6},recovery={7,8,9},review={10,11,12,13,14,15}}
for _,lang in ipairs({'en','pt'}) do
    local player=lang=='en' and p or q; local locale=lang=='en' and 'en-US' or 'pt-BR'
    for group,ids in pairs(groups) do
        local rows=assert(read(lang,group));assert(#rows==#ids)
        calls={};command(player,nil,lang,group)
        assert(#calls==#ids+2 and calls[1][1]:find(lang=='en' and 'not current state' or 'não estado atual',1,true))
        for j,i in ipairs(ids) do
            local expected=fixture.cues[i]
            assert(rows[j].id==expected.id and rows[j].kind==expected.kind and rows[j].text==expected.text[locale])
            local template=expected.kind=='conditional_feedback' or expected.kind=='status' or expected.kind=='review_label'
            local prefix=template and (lang=='en' and '[Template] ' or '[Modelo] ') or ''
            assert(calls[j+2][2]==player and calls[j+2][1]=='[GSA Works Archive] '..prefix..expected.text[locale])
        end
    end
end
local a=read('en','briefing');a[1].text='changed';assert(read('en','briefing')[1].text==fixture.cues[1].text['en-US'])
assert(not read('xx','field') and not read('en','bad'))
calls={};command(v,nil,'en','recovery');command(false,nil,'en','recovery');assert(#calls==0)
command(p,nil,'en','bad');assert(#calls==1 and calls[1][1]:find('/gsaworksfield',1,true))
command(q,nil,'pt','review','bad');assert(#calls==2)
print('GSA_MTA_HIST10_FIELD_CUE_ARCHIVE_PASS 15 2')
