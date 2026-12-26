local resource,source=assert(arg[1]),assert(arg[2])
local codecpath=assert(arg[3] or resource..'/core/codec.lua')
dofile(codecpath)
local p,other,vehicle={},{},{vehicle=true}
local chat,commands={},{}
function addCommandHandler(name,fn) assert(not commands[name]);commands[name]=fn end
function isElement(x) return type(x)=='table' end
function getElementType(x) return x.vehicle and 'vehicle' or 'player' end
function outputChatBox(message,recipient)
    assert(recipient==p or recipient==other)
    assert(#message<=256,message)
    chat[#chat+1]={message,recipient}
end
function getPlayerAccount() error('No account read') end
function getAccountData() error('No campaign read') end
function setAccountData() error('No campaign mutation') end
function setElementPosition() error('No proxy teleport') end
dofile(resource..'/server/m0_region_reference.lua')
local cmd=assert(commands.gsaregionproxy)
local prefix='[GSA M0] '
local function exact(i,s,who)
    assert(chat[i] and chat[i][1]==prefix..s and chat[i][2]==who, s)
end
local function vec(v) return ('[%.1f, %.1f, %.1f]'):format(v[1],v[2],v[3]) end
local total=0
for _,file in ipairs({'old-center.json','port.json','waterfront.json'}) do
    local handle=assert(io.open(source..'/'..file,'rb'))
    local region=GSA.codec.decode(handle:read('*a'));handle:close()
    for _,lang in ipairs({'en-US','pt-BR'}) do
        local pt=lang=='pt-BR';local who=pt and other or p
        local notice=pt and 'Proxy técnico original; não é mapa jogável, observação, acesso ou aprovação.' or 'Original technical proxy; not playable map, observation, access or approval.'
        chat={};cmd(who,'gsaregionproxy',region.id,lang)
        exact(1,region.id,who)
        exact(2,(pt and 'Limites E,N,U da fonte: ' or 'Source E,N,U bounds: ')..vec(region.bounds_enu.min)..' → '..vec(region.bounds_enu.max),who)
        exact(3,(pt and 'Áreas: ' or 'Areas: ')..#region.areas..(pt and '; feições: ' or '; features: ')..#region.features,who)
        for i,area in ipairs(region.areas) do exact(i+3,(pt and 'Área: ' or 'Area: ')..area.id,who) end
        local index=4+#region.areas
        for first=1,#region.features,6 do
            local ids={}
            for i=first,math.min(first+5,#region.features) do ids[#ids+1]=region.features[i].id end
            exact(index,table.concat(ids,' | '),who);index=index+1
        end
        exact(index,notice,who);assert(#chat==index)
        for _,f in ipairs(region.features) do
            chat={};cmd(who,'gsaregionproxy',f.id,lang)
            exact(1,f.id..' · '..region.id,who)
            exact(2,(pt and 'Área: ' or 'Area: ')..f.area_id..(pt and '; superfície: ' or '; surface: ')..f.surface_id,who)
            exact(3,(pt and 'Classe: ' or 'Class: ')..f.class..'; material: '..f.material,who)
            exact(4,(pt and 'E,N,U da fonte: ' or 'Source E,N,U: ')..vec(f.position_enu),who)
            exact(5,'Tags: '..table.concat(f.tags,', '),who)
            exact(6,(pt and 'Dinâmica na fonte: ' or 'Dynamic in source: ')..tostring(f.dynamic),who)
            exact(7,notice,who);assert(#chat==7)
            total=total+1
        end
    end
end
assert(total==142)
for _,bad in ipairs({'new_city','unknown_region','historical_layout'}) do chat={};cmd(p,'gsaregionproxy',bad,'en');assert(#chat==5) end
chat={};cmd(p,'gsaregionproxy','port','es');assert(#chat==5)
chat={};cmd(p,'gsaregionproxy','port','en','extra');assert(#chat==5)
chat={};cmd(vehicle,'gsaregionproxy','port','en');cmd(nil,'gsaregionproxy','port','en');assert(#chat==0)
print('GSA_MTA_ORIGINAL_M0_REGION_REFERENCE_PASS 3 71 142')
