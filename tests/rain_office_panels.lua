local resource,dir=assert(arg[1]),assert(arg[2])
for _,name in ipairs({'codec','rain_recipe','rain_reference_layout','rain_office_density','rain_office_panels'}) do
    dofile(resource..'/core/'..name..'.lua')
end
local J,P=GSA.codec,GSA.rain_office_panels
local function read(name)
    local f=assert(io.open(dir..'/'..name,'rb'))
    local data=J.decode(assert(f:read('*a')))
    assert(f:close())
    return data
end
local target,expected=read('inputs.json'),read('expected.json')
assert(target.suite=='hist-08-original-office-panels/0.1.0' and target.suite==expected.suite and #target.cases==7)
for _,case in ipairs(target.cases) do
    local samples=P.prepared_example(case.residuals_by_panel_m,case.additional_enu_m)
    local before=J.encode(samples)
    local got=P.review(samples)
    assert(J.encode(samples)==before,case.id)
    for key,value in pairs(expected.cases[case.id]) do
        if value==J.null then
            assert(got[key]==nil,case.id..' '..key)
        elseif key=='worst_plane_rmse_m' or key=='relative_rmse_m' then
            assert(math.abs(got[key]-value)<1e-12,case.id..' '..key)
        else
            assert(J.encode(got[key])==J.encode(value),case.id..' '..key)
        end
    end
end
print('GSA_MTA_RAIN_OFFICE_PANELS_PASS 7')

local guest,ped={},{}
local handler,lines
function isElement(v) return v==guest or v==ped end
function getElementType(v) return v==ped and 'ped' or 'player' end
function addCommandHandler(n,h) assert(n=='gsarainpractice' and not handler);handler=h end
function outputChatBox(text,player) assert(player==guest and #text<=256);lines[#lines+1]=text end
function getPlayerAccount() error('a read-only panel lesson cannot access account state') end
function getElementPosition() error('a read-only panel lesson cannot access map position') end
function getPedOccupiedVehicle() error('a read-only panel lesson cannot access a vehicle') end
function getTime() error('a read-only panel lesson cannot access clock or weather') end
dofile(resource..'/server/rain_practice.lua')
lines={}
handler(false,'gsarainpractice','layout','accuracy')
handler(ped,'gsarainpractice','layout','accuracy')
assert(#lines==0)
handler(guest,'gsarainpractice','layout','accuracy')
assert(#lines==4 and lines[1]:find('0.25 m (failed); relative RMSE 0.00 m (passed)',1,true))
assert(lines[2]:find('0.07 m (passed); relative 0.14 m (failed)',1,true))
assert(lines[3]:find('five are needed',1,true) and lines[4]:find('cannot approve a delivery',1,true))
print('GSA_MTA_RAIN_OFFICE_PANELS_PRACTICE_PASS')
