-- One site, one prepared vehicle. This rehearsal has no world, wallet or save hooks.
local P = {}
GSA.parking_practice = P
local MOTOR = {car=true, kombi=true, pickup=true, van=true}
local SCOPE = {
    radius=8, stopped=0.1, tip=10, warning=3, scratch=5, cooldown=30,
}

function P.replay(balance, damage, steps)
    local now, unlock = 0, 0
    local stage, platform, warning = 'none', nil, 0
    local result = {}
    for i, step in ipairs(steps) do
        local action, close = step[1], false
        if action == 'offer' then
            local distance, speed, vehicle = step[2], step[3], step[4]
            if stage == 'none' and now >= unlock and MOTOR[vehicle]
                and distance <= SCOPE.radius and math.abs(speed) < SCOPE.stopped then
                stage, platform = 'offered', vehicle
            end
        elseif action == 'pay' then
            if stage == 'offered' and balance >= SCOPE.tip then
                balance, close = balance - SCOPE.tip, true
            end
        elseif action == 'refuse' then
            if stage == 'offered' then stage, warning = 'refused', SCOPE.warning end
        elseif action == 'step' then
            local delta, distance, vehicle, calm = step[2], step[3], step[4], step[5]
            now = now + delta
            if stage ~= 'none' then
                if calm or distance > SCOPE.radius or vehicle ~= platform then
                    close = true
                elseif stage == 'refused' then
                    warning = warning - delta
                    if warning <= 1e-9 then
                        damage, close = math.min(100, damage + SCOPE.scratch), true
                    end
                end
            end
        elseif action == 'reload' then
            -- Only a local synthetic snapshot is round-tripped.
            local encoded = GSA.codec.encode({now=now, unlock=unlock, stage=stage,
                platform=platform, warning=warning, balance=balance, damage=damage})
            local snapshot = GSA.codec.decode(encoded)
            now, unlock, stage, platform, warning, balance, damage =
                snapshot.now, snapshot.unlock, snapshot.stage, snapshot.platform,
                snapshot.warning, snapshot.balance, snapshot.damage
        else
            return nil
        end
        if close then
            stage, platform, warning, unlock = 'none', nil, 0, now + SCOPE.cooldown
        end
        result[i] = {stage, balance, damage}
    end
    return result
end

local prepared = {
    pay={id='pay_once_with_reload', balance=100, damage=0,
        steps={{'offer',8,0.099,'car'},{'pay'},{'reload'},{'pay'}},
        en='Payment costs 10 Coords once. Repeating it after a reload does not charge again.',
        pt='O pagamento custa 10 Coords uma vez. Repeti-lo após recarregar não cobra de novo.'},
    funds={id='insufficient_is_not_refusal', balance=5, damage=0,
        steps={{'offer',0,0,'car'},{'pay'},{'step',4,0,'car',false}},
        en='Too few Coords leaves the offer open. It does not count as refusal.',
        pt='Sem Coords suficientes, a oferta continua aberta. Isso não conta como recusa.'},
    refuse={id='refusal_warning_survives_reload', balance=100, damage=0,
        steps={{'offer',0,0,'car'},{'refuse'},{'step',2,8,'car',false},
            {'reload'},{'step',1,8,'car',false},{'step',5,8,'car',false}},
        en='The three-second warning survives a reload. One cosmetic scratch follows; it never changes survey QC.',
        pt='O aviso de três segundos persiste após recarregar. O arranhão é só estético; não altera o CQ.'},
    leave={id='leave_at_warning_cutoff', balance=100, damage=0,
        steps={{'offer',0,0,'car'},{'refuse'},{'step',3,8.001,'car',false}},
        en='Moving the car past 8 m cancels the warning before any scratch. Walking away alone does not move the car.',
        pt='Mover o carro para além de 8 m cancela o aviso antes do arranhão. Sair a pé não move o carro.'},
    calm={id='calm_at_warning_cutoff_preserves_existing_scratches', balance=100, damage=20,
        steps={{'offer',0,0,'car'},{'refuse'},{'step',3,0,'car',true},
            {'step',29,0,'car',false},{'offer',0,0,'car'},{'step',1,0,'car',false},{'offer',0,0,'car'}},
        en='Calm cancels the warning without erasing old scratches. The site is available again after 30 seconds.',
        pt='O modo Calmo cancela o aviso sem apagar os arranhões anteriores. O local reabre após 30 segundos.'},
    eligibility={id='offer_eligibility_is_not_any_parked_platform', balance=100, damage=0,
        steps={{'offer',0,0,'bicycle'},{'offer',0,0.1,'car'},{'offer',8.001,0,'car'},{'offer',8,0,'car'}},
        en='A car at 8 m can receive the offer if it rolls slower than 0.1 m/s; bicycles are excluded.',
        pt='Um carro a 8 m recebe a oferta se estiver abaixo de 0,1 m/s; bicicletas ficam de fora.'},
}

function P.prepared_trace(key)
    local lesson = prepared[key]
    if lesson then return lesson.id, P.replay(lesson.balance, lesson.damage, lesson.steps) end
end

local function tell(player, line)
    outputChatBox('[GSA Parking Practice] ' .. line, player, 180, 230, 255, false)
end

addCommandHandler('gsaparkingpractice', function(player, _, name, language)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local lesson = name and prepared[name]
    if not lesson or (language and language ~= 'en' and language ~= 'pt') then
        tell(player, 'Use /gsaparkingpractice [pay|funds|refuse|leave|calm|eligibility] [en|pt].')
        return
    end
    local pt = language == 'pt'
    local _, trace = P.prepared_trace(name)
    local result = trace[#trace]
    local phases = pt and {none='sem oferta', offered='oferta aberta', refused='aviso ativo'}
        or {none='no offer', offered='offer open', refused='warning active'}
    tell(player, pt and lesson.pt or lesson.en)
    tell(player, string.format(pt and 'Resultado simulado: %s, %d Coords, %d pontos cosméticos.'
        or 'Simulated result: %s, %d Coords, %d cosmetic points.', phases[result[1]], result[2], result[3]))
    tell(player, pt and 'Só treino: não altera saldo, veículo, save nem progresso.'
        or 'Practice only: no balance, vehicle, save, or progression changes.')
end)
