local root,filename=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_sensor_quotes.lua')
local Q,J=GSA.originalSensorQuotes,GSA.codec
local f=assert(io.open(filename,'rb'));local d=J.decode(f:read('*a'));f:close()
assert(d.scope=='original_core_sensor_quote_reference_before_debit')
assert(d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.catalog_constants.navigation_gnss_upgrade_price_coords==180 and d.catalog_constants.lidar_basic_upgrade_price_coords==5000)
assert(d.catalog_constants.lidar_required_level==4 and d.catalog_constants.discount_cap==0.15)
assert(#d.cases==22)
for _,case in ipairs(d.cases) do
    local before=J.encode(case)
    local q=assert(Q.reference(case),case.id)
    for k,v in pairs(case.expected) do
        if k=='discount_fraction' then assert(math.abs(q[k]-v)<1e-15,case.id)
        else assert(q[k]==v,case.id..':'..k) end
    end
    for k in pairs(q) do assert(case.expected[k]~=nil) end
    q.final_price_coords=-999
    assert(Q.reference(case).final_price_coords==case.expected.final_price_coords)
    assert(J.encode(case)==before)
end
local basic=d.cases[1];local grade
for _,case in ipairs(d.cases) do if case.id=='rtk_original_test' then grade=case end end
assert(grade)
local function changed(case,k,v)
    local copy={};for key,value in pairs(case) do copy[key]=value end;copy[k]=v;return copy
end
for _,pair in ipairs({{'kind','unknown'},{'base_price_coords',-1},{'base_price_coords',math.huge},
    {'platform_level',7},{'global_reputation',0/0},{'client_reputation',1.5},{'client_id',17},
    {'sensor_upgrade_id','  '},{'sensor_upgrade_id','?'},{'requires_lidar_slot',1},{'target_grade','wrong'},
    {'minimum_platform_level',1}}) do assert(not Q.reference(changed(basic,pair[1],pair[2])),pair[1]) end
assert(not Q.reference(changed(grade,'target_grade',J.null)))
assert(not Q.reference(changed(grade,'minimum_platform_level',-1)))
assert(not Q.reference(changed(grade,'target_grade',' ')))
assert(GSA.ledger==nil and GSA.progression==nil and GSA.quality==nil)
for k in pairs(Q) do assert(k=='reference') end
print('GSA_MTA_ORIGINAL_SENSOR_QUOTES_PASS 22')

local commands,lines={},{}
local player={account={}}
function addCommandHandler(name,handler) commands[name]=handler end
function isElement(p) return p==player end
function getElementType(_) return 'player' end
function getPlayerAccount(p) return p.account end
function isGuestAccount(a) return a.guest==true end
function outputChatBox(s,p) assert(p==player and #s<200);lines[#lines+1]=s end
function setAccountData() error('Sensor quote cannot write') end
GSA.story={load=function(p,id)
    if p.account.broken then return nil,nil,'invalid_save' end
    return {rep=id=='HIST-04' and 10 or 2},p.account
end}
GSA.progression={view=function(c) return {story_reputation=c.rep} end}
GSA.story_shop={inspect=function(p,platform) return {owned=platform=='car' and not p.account.unowned},p.account end}
dofile(root..'/server/sensor_quote_reference.lua')
local cmd=assert(commands.gsasensorquote)
local function invoke(...)
    lines={};cmd(player,'gsasensorquote',...);return lines
end
for _,lang in ipairs({'en','pt'}) do
    for _,pair in ipairs({{0,0},{1,10},{3,10},{4,150},{6,600}}) do
        local rows=invoke('example',lang,tostring(pair[1]),tostring(pair[2]))
        assert(#rows==5)
        for i,source in ipairs({{'navigation_gnss',180,false},{'lidar_basic',5000,true}}) do
            local expected=Q.reference({kind='basic',sensor_upgrade_id=source[1],target_grade=J.null,base_price_coords=source[2],
                platform_level=pair[1],global_reputation=pair[2],client_reputation=0,client_id=J.null,requires_lidar_slot=source[3],minimum_platform_level=0})
            assert(rows[i+2]:find(('%d → %d Coords'):format(source[2],expected.final_price_coords),1,true))
            assert(rows[i+2]:find(expected.eligible and (lang=='pt' and 'Nível original permite' or 'Original platform gate passes')
                or (lang=='pt' and 'Bloqueado' or 'Blocked'),1,true))
        end
    end
end
local rows=invoke('career','en','car')
assert(#rows==5 and rows[2]:find('global reputation 16',1,true) and rows[3]:find('180 → 177',1,true) and rows[4]:find('5000 → 4920',1,true))
player.account.unowned=true;assert(#invoke('career','en','car')==1 and lines[1]:find('Could not verify',1,true))
player.account.unowned=nil;player.account.broken=true;assert(#invoke('career','en','handcart')==1 and lines[1]:find('Could not verify',1,true))
player.account.broken=nil
assert(#invoke('example','en','7','0')==1 and lines[1]:find('Use /gsasensorquote',1,true))
print('GSA_MTA_SENSOR_QUOTE_COMMAND_PASS 10 2')
