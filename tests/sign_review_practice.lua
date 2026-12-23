GSA={}
dofile('resources/gsa/core/codec.lua')
local f=assert(io.open('tests/fixtures/hist04-original-field-office-presentation.json','rb'))
local spec=GSA.codec.decode(f:read('*a')); f:close()
assert(spec.schema=='hist-04-original-field-office-presentation/0.1.0' and spec.mission_id=='HIST-04')
assert(spec.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #spec.cases==6)
local player,other,vehicle,lines,command={},{},{},{},nil
function isElement(p) return p==player or p==other or p==vehicle end
function getElementType(p) return p==vehicle and 'vehicle' or 'player' end
function addCommandHandler(n,fn) assert(n=='gsasignreview' and not command);command=fn end
function outputChatBox(line,p,r,g,b,color)
    assert(p==player and color==false and #line<190,line)
    lines[#lines+1]=line
end
local function forbidden() error('prepared display accessed live state') end
getPlayerAccount,getAccountData,setAccountData,givePlayerMoney=forbidden,forbidden,forbidden,forbidden
getElementPosition,getTime,setTime,triggerClientEvent=forbidden,forbidden,forbidden,forbidden
dofile('resources/gsa/server/sign_review_practice.lua')
local function call(...)
    lines={};command(player,'gsasignreview',...);return table.concat(lines,'\n')
end
local function has(s,v) assert(s:find(v,1,true),s..'\\nmissing: '..v) end
local cues={}
for _,c in ipairs(spec.cues) do cues[c.id]=c.text end
local function render(key,locale,args)
    return (cues[key][locale]:gsub('{(%d+)}',function(i) return tostring(args[tonumber(i)+1]) end))
end
for i,c in ipairs(spec.cases) do
    for _,lang in ipairs({'en','pt'}) do
        local locale=lang=='en' and 'en-US' or 'pt-BR'
        local out=call(lang,tostring(i))
        has(out,render('city.story.capture_status',locale,c.expected.field_args))
        has(out,(lang=='en' and 'Photos protected: ' or 'Fotos protegidas: ')..c.field.protected)
        if type(c.expected.office_args)=='table' and type(c.expected.office_args[1])=='number' then
            has(out,render('city.office.survey_review',locale,c.expected.office_args))
            has(out,cues[c.expected.feedback][locale])
        else
            assert(not out:find(locale=='en-US' and 'Office review ·' or 'Revisão do escritório ·',1,true))
            has(out,cues['city.office.collect_inventory'][locale])
        end
        has(out,lang=='en' and 'No mission acceptance' or 'Não aceita missão')
    end
end
assert(call('2')==call('en','2'))
for _,bad in ipairs({{'en','7'},{'pt','0'},{'xx','1'},{'en','1','start'},{'en'},{'1.0'}}) do
    has(call((table.unpack or unpack)(bad)),'Use /gsasignreview')
end
lines={}
command(vehicle,'gsasignreview','1')
command(nil,'gsasignreview','1')
assert(#lines==0)
local meta=assert(io.open('resources/gsa/meta.xml','rb'))
assert(meta:read('*a'):find('server/sign_review_practice.lua',1,true));meta:close()
print('GSA_MTA_HIST04_PREPARED_REVIEW_PASS 6 2')
