local resource,fixture_path=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/tunnel_vertical.lua')
local f=assert(io.open(fixture_path,'rb'))
local cases={}
for _,row in ipairs(GSA.codec.decode(f:read('*a')).cases) do cases[row.id]=row.plate_residuals_m end
assert(f:close())
local wanted={pooled='pooled-would-pass',relative='relative-only-fails',
    sparse='sparse-middle-plate',boundary='absolute-boundaries'}
local player,other,car={kind='player'},{kind='player'},{kind='vehicle'}
local target,call,messages,checked=nil,nil,{},0
local original=GSA.tunnel_vertical.evaluate
local expected
GSA.tunnel_vertical.evaluate=function(rows)
    assert(GSA.codec.encode(rows)==GSA.codec.encode(cases[expected]), tostring(expected) .. ":" .. GSA.codec.encode(rows) .. " vs " .. GSA.codec.encode(cases[expected]))
    checked=checked+1
    return original(rows)
end
function isElement(x) return x==player or x==other or x==car end
function getElementType(x) return x.kind end
function addCommandHandler(name,fn) assert(name=='gsatunnelpractice' and not call); call=fn end
function outputChatBox(text,who) assert(target==who and #text<200); messages[#messages+1]=text end
function setAccountData() error('tunnel practice wrote campaign data') end
function getPlayerAccount() error('tunnel practice read an account') end
function triggerClientEvent() error('tunnel practice broadcast an event') end
dofile(resource..'/server/tunnel_plate_practice.lua')
local function run(who,n,...)
    messages={}
    target=who
    expected=wanted[(...)]
    call(who,'gsatunnelpractice',...)
    assert(#messages==n)
    return table.concat(messages,'\n')
end
local function has(x,y) assert(x:find(y,1,true),x) end
run(false,0,'pooled')
run(car,0,'relative')
has(run(player,2),'each plate must have RMSE')
has(run(other,1,'pooled','extra'),'Use /gsatunnelpractice')
has(run(other,1,'unknown'),'Use /gsatunnelpractice')
assert(checked==0)
local pooled=run(player,3,'pooled')
has(pooled,'0.000 / 0.210 / 0.000 m. Per-plate check: fail')
has(pooled,'Adjacent height RMSE: 0.000 m. Difference check: pass')
local relative=run(other,3,'relative')
has(relative,'0.000 / 0.110 / 0.000 m. Per-plate check: pass')
has(relative,'Adjacent height RMSE: 0.110 m. Difference check: fail')
local sparse=run(player,3,'sparse')
has(sparse,'0.000 / 0.000 / 0.000 m. Per-plate check: pass')
has(sparse,'insufficient evidence (need at least five eligible returns per plate)')
local boundary=run(other,3,'boundary')
has(boundary,'0.200 / 0.100 / 0.000 m. Per-plate check: pass')
has(boundary,'Adjacent height RMSE: 0.100 m. Difference check: pass')
has(boundary,'coverage and the two portal stops are separate')
assert(checked==4)
print('GSA_MTA_TUNNEL_PLATE_PRACTICE_PASS')
