local resource=assert(arg[1])
GSA={};dofile(resource..'/core/gimbalina_recovery.lua')
local p,q,v={},{},{};root={}
local cb,quit;local calls={}
function addCommandHandler(name,f) assert(name=='gsagimbalinalab');cb=f end
function addEventHandler(name,_,f) assert(name=='onPlayerQuit');quit=f end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(s,x) assert(x==p or x==q);calls[#calls+1]={s,x} end
local function forbidden() error('Touched real state') end
getPlayerAccount,getAccountData,setAccountData,givePlayerMoney,createPed,createPickup,triggerEvent,setTimer=forbidden,forbidden,forbidden,forbidden,forbidden,forbidden,forbidden,forbidden
dofile(resource..'/server/gimbalina_lab.lua')
local function call(x,a,b)
    cb(x,nil,a,b)
    assert(calls[#calls][2]==x)
    return calls[#calls][1]
end
local function has(text,term) assert(text:find(term,1,true),text) end
cb(false,nil,'start');cb(v,nil,'start');assert(#calls==0)
has(call(p,'start'),'Stress 0.000/100');has(call(q,'start','pt'),'Estresse 0,000/100')
for _,kind in ipairs({'horn','pothole','dog','fireworks'}) do call(p,kind) end
has(call(p,'status'),'Stress 70.000/100')
local before=#calls
has(call(p,'corn'),'Stress 40.000/100')
assert(#calls==before+3 and calls[before+2][2]==p)
assert(calls[before+2][1]=='[GSA Gimbalina Lab] Original script (reference only): Gimbalina: Steady cluck! Gimbalina stabilized the gimbal and settled optical jitter.')
before=#calls;has(call(p,'corn'),'cooldown 10.000');assert(#calls==before+2)
has(calls[#calls-1][1],'Corn unavailable')
has(call(p,'wait','9.999'),'cooldown 0.001')
before=#calls;has(call(p,'corn'),'Stress 40.000/100');assert(#calls==before+2)
has(call(p,'wait','0.001'),'cooldown 0.000')
has(call(p,'corn'),'Stress 10.000/100')
has(call(p,'rest','2'),'Stress 0.000/100')
has(call(q,'status'),'Estresse 0,000/100')
for i=1,4 do call(p,'fireworks') end
has(call(p,'wait','4.999'),'hold 4.999 s');has(call(p,'rest','0.001'),'hold 0.000 s')
call(p,'horn');has(call(p,'wait','4.999'),'present')
has(call(p,'wait','0.001'),'retreated unharmed');before=#calls;has(call(p,'corn'),'safe retreats 1');assert(#calls==before+2)
has(call(p,'rest','120'),'retreated unharmed');has(call(p,'office'),'Stress 0.000/100')
has(call(p,'status'),'safe retreats 1')
has(call(q,'dog'),'Estresse 20,000/100')
has(call(q,'rest','0,5'),'Estresse 17,500/100')
for _,bad in ipairs({'0','-1','nan','inf','1e6','120.001','0.0001','bad'}) do
    has(call(q,'wait',bad),'Informe um tempo positivo')
    has(call(q,'status'),'Estresse 17,500/100')
end
source=p;quit();source=nil
has(call(p,'status'),'/gsagimbalinalab start')
has(call(q,'status'),'Estresse 17,500/100')
before=#calls;has(call(q,'corn'),'Estresse 0,000/100')
assert(#calls==before+3 and calls[before+2][2]==q)
assert(calls[before+2][1]=='[GSA Gimbalina Lab] Roteiro original (apenas referência): Gimbalina: Cocoricó estável! Gimbalina alinhou o cardã e zerou o tremor da câmera.')
before=#calls;has(call(q,'corn'),'Estresse 0,000/100');assert(#calls==before+2)
has(call(q,'stop'),'Exercício descartado')
has(call(q,'status'),'/gsagimbalinalab start')
print('GSA_MTA_GIMBALINA_LAB_PASS 2')
print('GSA_MTA_GIMBALINA_ORIGINAL_CORN_REACTION_PASS 2')
