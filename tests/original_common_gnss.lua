local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_common_gnss_reference.lua')
local A,J=GSA.originalCommonGnssReference,GSA.codec
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local d=J.decode(read(fixture))
assert(d.scope=='original_synthesis_reference_not_mission_gate' and d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#d.sequences==2)
local count=0
for _,seq in ipairs(d.sequences) do
 local before=J.encode(seq)
 local q=assert(A.sequence(seq),seq.id)
 assert(#q==#seq.steps)
 for i,c in ipairs(seq.steps) do
    count=count+1
    local actual=q[i]
    for k,v in pairs(c.expected) do
        if type(v)=='number' then assert(math.abs(actual[k]-v)<1e-10,seq.id..':'..i..':'..k)
        elseif k=='common_enu_m' and v~=J.null then
            assert(#actual[k]==3)
            for j=1,3 do assert(math.abs(actual[k][j]-v[j])<1e-10,seq.id..':'..i..':'..j) end
        else assert(actual[k]==v,seq.id..':'..i..':'..k) end
    end
    for k in pairs(actual) do assert(c.expected[k]~=nil) end
 end
 assert(J.encode(seq)==before)
 if seq.sigma_m>0 then q[1].common_enu_m[1]=99;assert(q[2].common_enu_m[1]==.5) end
end
assert(count==9 and A.sequence({})==nil)
assert(A.sequence({sigma_m=-1,tau_s=30,steps={}})==nil)
assert(A.sequence({sigma_m=1,tau_s=0,steps={}})==nil)
assert(A.sequence({sigma_m=1,tau_s=30,steps={{time_s=1,prepared_standard_normals={1,2}}}})==nil)
assert(A.sequence({sigma_m=1,tau_s=30,steps={{time_s=-1}}})[1].accepted==false)
assert(GSA.ledger==nil and GSA.progression==nil)
assert(read(resource..'/meta.xml'):find('<script src="server/common_gnss_reference.lua" type="server" />',1,true))
local players={{kind='player'},{kind='player'}}
local notes,registered={},{}
function isElement(p) return type(p)=='table' and p.kind~=nil end
function getElementType(p) return p.kind end
function addCommandHandler(name,f) assert(not registered[name]);registered[name]=f end
function outputChatBox(line,to) assert(to==players[1] or to==players[2]);assert(#line<=256);notes[#notes+1]={line=line,to=to} end
function getAccountData() error('No account access') end
function setAccountData() error('No account writes') end
function triggerClientEvent() error('No event changes') end
function getElementPosition() error('No live GNSS access') end
dofile(resource..'/server/common_gnss_reference.lua')
local f=assert(registered.gsacommonerror)
local function has(s,t) assert(s:find(t,1,true),s..' missing '..t) end
for i,lang in ipairs({'en','pt'}) do
 notes={};f(players[i],'gsacommonerror',lang);assert(#notes==4)
 for _,n in ipairs(notes) do assert(n.to==players[i]) end
 has(notes[1].line,'0.50, -0.50, 0.25');has(notes[2].line,'0.367879');has(notes[2].line,'0.464937')
 has(notes[3].line,'0 '..(lang=='pt' and 'sorteios' or 'draws'))
 has(notes[4].line,lang=='pt' and 'Exemplos preparados' or 'Prepared examples')
end
notes={};f({},'gsacommonerror','en');assert(#notes==0)
notes={};f(players[1],'gsacommonerror','bad');assert(#notes==1);has(notes[1].line,'Usage:')
notes={};f(players[1],'gsacommonerror','en','extra');assert(#notes==1)
print('GSA_MTA_ORIGINAL_COMMON_GNSS_PASS 9 2')
