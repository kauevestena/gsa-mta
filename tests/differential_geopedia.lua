local resource=assert(arg[1])
local root=assert(arg[2])
local function read(path)
    local f=assert(io.open(path,'rb')); local s=f:read('*a');f:close();return s
end
dofile(resource..'/core/codec.lua')
for _,name in ipairs({'original_dgnss_reference','original_dgnss_rover_gates','original_ppk_preflight','original_ppk_control_gate'}) do
    dofile(resource..'/core/'..name..'.lua')
end
local function fixture(name) return GSA.codec.decode(read(root..'/'..name..'.json')) end
local rents=fixture('original-dgnss-base-rental')
local rovers=fixture('original-dgnss-rover-gates')
local ppk=fixture('original-ppk-preflight')
local controls=fixture('original-ppk-control-gate')
assert(read(resource..'/meta.xml'):find('<script src="server/differential_geopedia.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to)
    assert(to==players[1] or to==players[2])
    assert(#line<=256,'Chat line exceeds MTA length: '..line)
    notes[#notes+1]={line=line,to=to}
end
function getAccountData() error('No account access in reference') end
function setAccountData() error('No account mutation in reference') end
function triggerClientEvent() error('No client event in reference') end
function createObject() error('No objects in reference') end
dofile(resource..'/server/differential_geopedia.lua')
local f=assert(registered.gsadifferential)
local function contains(line,s) assert(line:find(s,1,true),line..' missing '..s) end
local function fmt(lang,pattern,value)
    local s=string.format(pattern,value)
    if lang=='pt' then s=s:gsub('%.',',') end
    return s
end
for _,lang in ipairs({'en','pt'}) do
    local actor=players[lang=='en' and 1 or 2]
    for _,topic in ipairs({'rental','rover','ppk','control'}) do
        notes={};f(actor,'gsadifferential',topic,lang)
        assert(#notes==5,topic)
        for _,n in ipairs(notes) do assert(n.to==actor) end
        contains(notes[5].line,lang=='pt' and 'Exemplo preparado' or 'Prepared example only')
        if topic=='rental' then
            contains(notes[2].line,tostring(rents.rental_cases[1].expected.effective_fee_coords))
            contains(notes[2].line,lang=='pt' and 'saldo 49 paga 0, saldo 50 paga 20' or 'balance 49 pays 0, balance 50 pays 20')
            for _,v in ipairs(rents.correction_example.expected_correction_enu) do contains(notes[3].line,fmt(lang,'%+.2f',v)) end
        elseif topic=='rover' then
            contains(notes[2].line,tostring(rovers.cases[2].expected.baseline_m))
            contains(notes[2].line,fmt(lang,'%.2f',rovers.cases[2].expected.residual_sigma_m))
            contains(notes[3].line,lang=='pt' and 'Exatamente 10 km' or 'Exactly 10 km')
        elseif topic=='ppk' then
            for i=1,2 do contains(notes[2].line,fmt(lang,'%.5f',ppk.sigma_cases[i].expected_sigma_m)) end
            contains(notes[4].line,ppk.cases[1].expected.diagnostic_code)
            contains(notes[3].line,lang=='pt' and 'logs mais longos servem' or 'longer logs are fine')
        else
            for _,i in ipairs({7,6}) do contains(notes[2].line,fmt(lang,'%.3f',controls.cases[i].expected.mahalanobis_distance)) end
            contains(notes[4].line,controls.cases[12].expected.reason_key)
        end
    end
end
for _,case in ipairs({{'bogus','en'}, {'rental','invalid'}, {'rental','en','extra'}}) do
    notes={};f(players[1],'gsadifferential',case[1],case[2],case[3])
    assert(#notes==1);contains(notes[1].line,'Usage:')
end
notes={};f({},'gsadifferential','ppk','en');assert(#notes==0)
notes={};f(players[1],'gsadifferential','ppk');assert(#notes==5)
notes={};f(players[2],'gsadifferential','PPK','PT-BR');assert(#notes==5);contains(notes[1].line,'verificação')
print('GSA_MTA_DIFFERENTIAL_GEOPEDIA_PASS 4 8')
