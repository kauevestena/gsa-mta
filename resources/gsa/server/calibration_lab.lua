-- Private synthetic workshop practice. Never create or commit a live rig.
-- The original F13 workshop reference is documented separately in gsa-spec #240.
local K = GSA.calibration
local P = {}
GSA.calibrationPractice = P
function P.run(mode)
    local initial = K.mount_params({0.30, 0.0, 1.15})
    local physical = K.mount_params(
        {0.325, -0.020, 1.165},
        {math.rad(0.35), math.rad(-0.40), math.rad(0.45)},
        0.004,
        {0, 0, 0, 1}
    )
    local normals = {{1,0,0},{0,1,0},{0,0,1}}
    local function makeTrajectory(t)
        -- Variable speed and curved attitude so all 7 parameters are observable.
        local x = 2 * t + 0.8 * t * t
        local y = 1.5 * math.sin(0.7 * t)
        local z = 0.3 * math.cos(0.5 * t)
        local q = K.rpy_to_quat(0.12 * math.sin(t), 0.10 * math.cos(0.8 * t), 0.4 * math.sin(0.6 * t))
        return {
            {time_s = t - 0.1, position_enu_m = {x - 0.1 * (2 + 1.6 * t), y - 0.1 * (1.05 * math.cos(0.7 * t)), z + 0.1 * (0.15 * math.sin(0.5 * t))}, body_to_map_xyzw = q},
            {time_s = t + 0.1, position_enu_m = {x + 0.1 * (2 + 1.6 * t), y + 0.1 * (1.05 * math.cos(0.7 * t)), z - 0.1 * (0.15 * math.sin(0.5 * t))}, body_to_map_xyzw = q}
        }
    end
    local function makeSample(t, planeIdx, sensorPt)
        local tr = makeTrajectory(t)
        local pTrue = assert(K.georeference(tr, physical, sensorPt, t))
        local normal = normals[planeIdx]
        return {
            trajectory = tr,
            sensor_point_m = sensorPt,
            sensor_time_s = t,
            plane_point_enu_m = pTrue, -- generated reference point, not a real surveyed surface
            plane_normal_enu = normal
        }
    end
    local sensorGrid = {
        {6, 2, -1}, {-5, 8, 2}, {3, -6, 4}, {7, 5, -3},
        {-4, 7, 1}, {2, 9, -2}, {-6, -4, 3}, {5, -3, -4}
    }
    local train, val = {}, {}
    for i = 1, 18 do
        local t = 0.5 + 0.35 * i
        local sp = sensorGrid[((i - 1) % #sensorGrid) + 1]
        train[#train + 1] = makeSample(t, ((i - 1) % 3) + 1, sp)
    end
    for i = 1, 6 do
        local t = 7.2 + 0.3 * i
        local sp = sensorGrid[((i + 2) % #sensorGrid) + 1]
        val[#val + 1] = makeSample(t, ((i - 1) % 3) + 1, sp)
    end
    if mode == 'diverse' then
        return K.solve_extrinsics(train, val, initial, {true,true,true,true,true,true,true})
    end
    local constant = {
        {time_s=0, position_enu_m={0,0,0}, body_to_map_xyzw={0,0,0,1}},
        {time_s=2, position_enu_m={20,0,0}, body_to_map_xyzw={0,0,0,1}}
    }
    local rows = {}
    if mode ~= 'constant' and mode ~= 'parallel' then return nil,'unknown_case' end
    for i=1,8 do
        local t=0.2*i
        local p=assert(K.georeference(constant,physical,sensorGrid[i],t))
        rows[i]={trajectory=constant,sensor_point_m=sensorGrid[i],sensor_time_s=t,
            plane_point_enu_m=p,plane_normal_enu={1,0,0}}
    end
    -- Constant-speed case estimates lever X and time; parallel normal case
    -- estimates three lever coordinates. Held-out data is not part of fit.
    local mask = mode=='constant' and {true,false,false,false,false,false,true}
        or {true,true,true,false,false,false,false}
    return K.solve_extrinsics(rows,val,initial,mask)
end
local words={
    en={intro='Synthetic workshop only: no real mount, payment, certification or career progress.',
        diverse='18 training residuals, 6 held-out residuals; varied speed and attitude, 3 normal directions.',
        constant='Constant speed: lever X and time offset cannot be distinguished in these observations.',
        parallel='Parallel normals: three lever components cannot be distinguished in these observations.',
        rejected='Solver rejected: unobservable configuration.', unexpected='Unexpected practice solver result.',
        rmse='Training RMSE %.6f m; held-out RMSE %.6f m; iterations %d.',
        result='Convergence reported: %s; held-out residual <= 0.05 m: %s. This is not certification.',
        estimate='Estimated lever (%.3f, %.3f, %.3f) m; time offset %.4f s.',
        yes='yes',no='no'},
    pt={intro='Oficina simulada: não altera montagem real, pagamento, certificação nem carreira.',
        diverse='18 resíduos de treinamento, 6 de validação; velocidade e atitude variadas, 3 direções normais.',
        constant='Velocidade constante: braço X e deslocamento temporal são indistinguíveis nestas observações.',
        parallel='Normais paralelas: três componentes do braço são indistinguíveis nestas observações.',
        rejected='Ajuste rejeitado: configuração não observável.',unexpected='Resultado inesperado do ajuste simulado.',
        rmse='RMSE de treinamento %.6f m; RMSE de validação %.6f m; iterações %d.',
        result='Convergência informada: %s; resíduo de validação <= 0.05 m: %s. Não é certificação.',
        estimate='Braço estimado (%.3f, %.3f, %.3f) m; deslocamento temporal %.4f s.',
        yes='sim',no='não'}
}
local function tell(p,s) outputChatBox('[GSA Calibration Lab] '..s,p,180,230,255) end
addCommandHandler('gsacalibrationlab',function(p,_,mode,lang,extra)
    if not isElement(p) or getElementType(p)~='player' then return end
    local w=words[lang or 'en']
    if extra or not w or not (mode=='constant' or mode=='parallel' or mode=='diverse') then
        return tell(p,'/gsacalibrationlab <constant|parallel|diverse> [en|pt]')
    end
    tell(p,w.intro);tell(p,w[mode])
    local r,reason=P.run(mode)
    if not r then return tell(p,reason=='unobservable_configuration' and w.rejected or w.unexpected) end
    local m=r.mount
    tell(p,w.rmse:format(r.train_rmse_m,r.validation_rmse_m,r.iterations))
    tell(p,w.estimate:format(m.lever_arm_body_m[1],m.lever_arm_body_m[2],m.lever_arm_body_m[3],m.time_offset_s))
    tell(p,w.result:format(r.converged and w.yes or w.no,r.approved and w.yes or w.no))
end)
