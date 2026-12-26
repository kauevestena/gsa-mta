local resource, source=assert(arg[1]),assert(arg[2])
local file=assert(io.open(source,'rb'))
assert(file:read('*l')=='term_id,pt_BR,en_US,definition_pt_BR,definition_en_US,usage_note')
local rows={}
for line in file:lines() do
    if line~='' then
        local row={}
        for field in (line..','):gmatch('(.-),') do row[#row+1]=field end
        assert(#row==6);rows[#rows+1]=row
    end
end
file:close()
assert(#rows==31)
local p,other,vehicle={},{},{vehicle=true}
local chat,commands={},{}
function addCommandHandler(name,fn) assert(not commands[name]);commands[name]=fn end
function isElement(value) return type(value)=='table' end
function getElementType(value) return value.vehicle and 'vehicle' or 'player' end
function outputChatBox(message,recipient)
    assert(recipient==p or recipient==other)
    assert(#message<=256)
    chat[#chat+1]={message,recipient}
end
function getAccountData() error('glossary read campaign data') end
function setAccountData() error('glossary wrote campaign data') end
function getPlayerAccount() error('glossary read account') end
dofile(resource..'/server/original_glossary.lua')
local cmd=assert(commands.gsaglossary)
local prefix='[GSA Geopédia] '
local function exact(index,text,person)
    assert(chat[index][1]==prefix..text and chat[index][2]==person)
end
local contexts={overlap=true,dgnss=true,density=true}
for _,row in ipairs(rows) do
    for _,locale in ipairs({'en-US','pt-BR'}) do
        local pt=locale=='pt-BR';local who=pt and other or p
        chat={}
        cmd(who,'gsaglossary',row[1],locale)
        exact(1,row[pt and 2 or 3],who)
        exact(2,row[pt and 4 or 5],who)
        exact(3,(pt and 'Nota original: ' or 'Original usage note (PT-BR): ')..row[6],who)
        assert(#chat==(contexts[row[1]] and 5 or 4))
        exact(#chat,pt and 'Consulta de referência; nenhum progresso ou item é concedido.'
            or 'Reference reading only; no progress or item is awarded.',who)
        for _,line in ipairs(chat) do assert(line[2]==who) end
    end
end
chat={}
cmd(p,'gsaglossary')
assert(#chat==6)
local ids={}
for i=2,5 do
    for id in chat[i][1]:sub(#prefix+1):gmatch('[a-z_]+') do ids[#ids+1]=id end
end
assert(#ids==31)
for i,row in ipairs(rows) do assert(ids[i]==row[1]) end
for _,invalid in ipairs({'unknown','DENSITY_GRID'}) do
    chat={};cmd(p,'gsaglossary',invalid,'en');assert(#chat==6)
end
chat={};cmd(p,'gsaglossary','gnss','es');assert(#chat==6)
chat={};cmd(p,'gsaglossary','gnss','pt','extra');assert(#chat==6)
chat={};cmd(vehicle,'gsaglossary','gnss','en');cmd(nil,'gsaglossary','gnss','en');assert(#chat==0)
chat={};cmd(p,'gsaglossary','GNSS');exact(1,'GNSS',p)
print('GSA_MTA_ORIGINAL_BILINGUAL_GLOSSARY_PASS 31 62')
