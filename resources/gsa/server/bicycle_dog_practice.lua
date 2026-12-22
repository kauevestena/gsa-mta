-- Prepared original dog encounter. No NPC, actor, trait, photograph or file mutations.
local P = {}
GSA.bicycle_dog_practice = P

function P.replay(start, inputs)
    local distance, platform, calm = start[1], start[2], start[3]
    local stage = (platform ~= 'bicycle' or calm) and 'no_offer'
        or (distance <= 30 and 'warning' or 'out_of_range')
    local elapsed = 0
    local trace = {{stage, elapsed}}
    for i, input in ipairs(inputs) do
        local action = input[1]
        if action == 'reload' then
            -- Serialise a transient practice snapshot, not a game save.
            local state = GSA.codec.decode(GSA.codec.encode({stage=stage, elapsed=elapsed}))
            stage, elapsed = state.stage, state.elapsed
        elseif stage == 'warning' or stage == 'following' then
            if action == 'step' then
                elapsed = elapsed + input[2]
                if input[3] > 40 then stage = 'out_of_range'
                elseif elapsed >= 10 then stage = 'timeout'
                elseif elapsed >= 2 then stage = 'following' end
            elseif action == 'treat' then stage = 'pacified_by_treat'
            elseif action == 'dismount' then stage = 'no_bicycle'
            elseif action == 'calm' then stage = 'suppressed_by_calm'
            else return nil end
        end
        trace[i+1] = {stage, elapsed}
    end
    return trace
end

local samples = {
    start={'inclusive-admission', {30,'bicycle',false}, {}},
    outside={'outside-admission', {30.001,'bicycle',false}, {}},
    foot={'not-on-foot', {5,'foot',false}, {}},
    protected={'suppressed-on-admission', {5,'bicycle',true}, {}},
    distance={'elapsed-and-distance', {30,'bicycle',false},
        {{'step',1.999,40},{'step',0.001,40},{'reload'},{'step',0.1,40.001}}},
    time={'timeout', {30,'bicycle',false}, {{'step',9,40},{'step',1,40},{'step',5,1}}},
    tied={'same-tick-outside-precedes-timeout', {30,'bicycle',false}, {{'step',10,40.001}}},
    treat={'free-treat', {5,'bicycle',false}, {{'step',2.5,8},{'treat'},{'reload'},{'step',1,2}}},
    dismount={'dismount', {5,'bicycle',false}, {{'dismount'},{'step',3,2}}},
    calm={'calm-mid-warning', {5,'bicycle',false}, {{'step',1,8},{'calm'},{'step',10,2}}},
}

function P.prepared_trace(case)
    local sample = samples[case]
    if sample then return sample[1], P.replay(sample[2], sample[3]) end
end

local labels = {
    en={warning='warning',following='following',no_offer='no encounter',
        out_of_range='out of range',timeout='time limit',pacified_by_treat='settled by a free treat',
        no_bicycle='rider dismounted',suppressed_by_calm='ended by Calm'},
    pt={warning='aviso',following='seguindo',no_offer='sem encontro',
        out_of_range='fora do alcance',timeout='tempo limite',pacified_by_treat='acalmado com petisco gratuito',
        no_bicycle='ciclista desmontou',suppressed_by_calm='encerrado pelo modo Calmo'},
}

local function tell(player, line)
    outputChatBox('[GSA Bicycle Practice] ' .. line, player, 180, 230, 255, false)
end

addCommandHandler('gsadogpractice', function(player, _, key, lang)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    if not key or not samples[key] or (lang and not labels[lang]) then
        tell(player, 'Use /gsadogpractice [start|outside|foot|protected|distance|time|tied|treat|dismount|calm] [en|pt].')
        return
    end
    local pt = lang == 'pt'
    local _, trace = P.prepared_trace(key)
    local last = trace[#trace]
    tell(player, pt and 'Bicicleta: começa até 30 m. O aviso ocupa 2 dos 10 segundos; só acima de 40 m termina por distância.'
        or 'Bicycle: starts within 30 m. The warning takes 2 of the 10 seconds; distance ends it only beyond 40 m.')
    tell(player, string.format(pt and 'Resultado simulado: %s após %.3f s.' or 'Simulated result: %s after %.3f s.',
        labels[lang or 'en'][last[1]], last[2]))
    tell(player, pt and 'Só treino: Gimbalina fica ilesa; nenhuma foto, saldo, save ou progresso muda.'
        or 'Practice only: Gimbalina is unharmed; no photos, balance, save, or progress changes.')
end)
