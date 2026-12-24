local root, fixture = assert(arg[1]), assert(arg[2])
for _,m in ipairs({'codec','science','navigation','calibration'}) do dofile(root..'/core/'..m..'.lua') end
local h=assert(io.open(fixture,'rb'));local shared=GSA.codec.decode(h:read('*a'));h:close()
assert(shared.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(shared.scope=='original_workshop_reference_not_port_certification')
assert(shared.original_limits.extrinsics_held_out_rmse_m==GSA.calibration.validation_limit_m)
local p,q,v={},{},{}
local cb
function addCommandHandler(n,f) assert(n=='gsacalibrationlab' and not cb);cb=f end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
local writes={}
function outputChatBox(s,who) assert(who==p or who==q);writes[#writes+1]={s,who} end
local function blocked() error('Practice touched live state') end
getPlayerAccount,setAccountData,getAccountData,givePlayerMoney,createVehicle,triggerEvent,setTimer=blocked,blocked,blocked,blocked,blocked,blocked,blocked
GSA.calibration.commit_calibration=blocked
GSA.calibration.new_rig=blocked
dofile(root..'/server/calibration_lab.lua')
local lab=GSA.calibrationPractice
for _,mode in ipairs({'constant','parallel'}) do
    local r,reason=lab.run(mode);assert(not r and reason=='unobservable_configuration')
end
local solve=GSA.calibration.solve_extrinsics
GSA.calibration.solve_extrinsics=function(train,val,initial,mask)
    assert(#train==18 and #val==6)
    for _,a in ipairs(train) do for _,b in ipairs(val) do assert(a~=b and a.sensor_time_s<b.sensor_time_s) end end
    for i=1,7 do assert(mask[i]) end
    return solve(train,val,initial,mask)
end
local r=assert(lab.run('diverse'))
GSA.calibration.solve_extrinsics=solve
assert(r.approved and r.validation_rmse_m<1e-5 and r.train_rmse_m<1e-5)
assert(math.abs(r.mount.lever_arm_body_m[1]-0.325)<1e-5)
assert(math.abs(r.mount.time_offset_s-0.004)<1e-5)
cb(v,'gsacalibrationlab','diverse');assert(#writes==0)
cb(p,'gsacalibrationlab','constant','en');assert(#writes==3 and writes[3][2]==p and writes[3][1]:find('unobservable configuration',1,true))
cb(q,'gsacalibrationlab','parallel','pt');assert(#writes==6 and writes[6][2]==q and writes[6][1]:find('não observável',1,true))
cb(p,'gsacalibrationlab','diverse','en');assert(#writes==11 and writes[11][1]:find('not certification',1,true))
assert(writes[9][1]:find('held-out RMSE',1,true))
cb(q,'gsacalibrationlab','diverse','pt');assert(#writes==16 and writes[16][2]==q and writes[16][1]:find('Não é certificação',1,true))
cb(q,'gsacalibrationlab','diverse','bad');assert(#writes==17 and writes[17][1]:find('/gsacalibrationlab',1,true))
print('GSA_MTA_CALIBRATION_LAB_PASS 3 2')
