-- Prepared examples only. Never reads campaign or inventory state.
local Recovery = GSA.gimbalinaRecovery

local function startle(kind) return {op = 'startle', kind = kind} end
local function tick(seconds, resting) return {op = 'tick', elapsed_s = seconds, resting = resting} end
local function corn() return {op = 'corn'} end
local scripts = {
    ordinary = {startle('horn'), startle('pothole'), startle('dog'), startle('fireworks'), corn(),
        corn(), tick(9.75, false), corn(), tick(0.25, false), corn(), tick(2, true)},
    retreat = {tick(4.75, false), tick(0.25, true), startle('horn'), tick(4.75, false), {op = 'restore'},
        tick(0.25, false), corn(), tick(10, true), startle('dog'), {op = 'office'}},
}

local function replay(name)
    local script = scripts[name]
    if not script then return nil end
    local state = {stress = name == 'ordinary' and 0 or 100, cooldown_s = 0, max_hold_s = 0,
        fled = false, retreat_count = 0, injured = false}
    local steps = {}
    for i, event in ipairs(script) do
        local fed
        if event.op == 'restore' then
            state = assert(Recovery.restore(state))
        else
            local problem
            state, problem, fed = Recovery.apply(state, event)
            assert(state, problem)
        end
        local row = assert(Recovery.restore(state))
        row.fed = fed
        steps[i] = row
    end
    return steps
end

-- Original prepared head-attitude witnesses (angles supplied in degrees).
-- Reuse the actual Park Sprint compensation AND scorer; no live samples.
local cases = {
    {'calm-inside-sprint-limit',0,1/60,49.9,-49.9},
    {'calm-outside-sprint-limit',0,1/60,50.1,0},
    {'two-axis-limit-is-not-an-angle-norm',0,1/60,49,-49},
    {'stress-can-cross-the-limit',80,1/18,49,0},
}
local function attitude_examples()
    local rows = {}
    for _,c in ipairs(cases) do
        local pitch,roll=GSA.park_sprint.head_attitude(c[2],0,c[3],math.rad(c[4]),math.rad(c[5]))
        local run=GSA.park_sprint.new()
        assert(run.step(1,{-1,0},{0,0},'bicycle',0,0,false))
        assert(run.step(c[3],{0,0},{1,0},'bicycle',math.deg(pitch),math.deg(roll),false))
        local result=run.summary()
        assert(result.samples==1)
        rows[#rows+1]={id=c[1],stress=c[2],body={c[4],c[5]},residual={pitch,roll},steady=result.stable==1}
    end
    return rows
end

-- Original prepared bicycle/handcart bank witnesses. Units are radians,
-- seconds and m/s, as in the shared Park Sprint model.
local bank_cases = {
    {'bicycle-wrap-short-turn','bicycle',true,math.rad(179),math.rad(-179),1/60,7,-1,0},
    {'bicycle-unwinds-when-straight','bicycle',true,0,0,1/60,5,0,0.25},
    {'handcart-does-not-use-coordinated-turn','handcart',true,0,0,1/60,3,-0.6,0.25},
    {'approach-is-not-a-timed-coordinated-turn','bicycle',false,0,0.2,1/60,6,1,0.5},
}
local function bank_examples()
    local rows = {}
    for _,c in ipairs(bank_cases) do
        rows[#rows+1]={id=c[1],mode=c[2],riding=c[3],old_heading=c[4],heading=c[5],dt_s=c[6],
            speed=c[7],steer=c[8],old_bank=c[9],
            roll=GSA.park_sprint.body_roll(c[2],c[3],c[4],c[5],c[6],c[7],c[8],c[9])}
    end
    return rows
end

GSA.gimbalinaPractice = {replay = replay, attitude_examples=attitude_examples, bank_examples=bank_examples}

local lang_for = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local help = '/gsagimbalina <corn|retreat|office|subtitle|attitude|bank> [en|pt]'
local words = {
    en = {
        subtitle = 'Original script subtitle after corn (read-only):',
        cluck = 'Gimbalina: Steady cluck! Gimbalina stabilized the gimbal and settled optical jitter.',
        banner = 'Prepared practice only. No campaign, inventory or camera changes.',
        attitude = 'Head compensates up to 45 degrees per axis. Sprint checks each residual axis against 5 degrees, not their vector magnitude.',
        attitude_row = 'Stress %d; body tilt (%+.1f, %+.1f) deg -> head (%+.1f, %+.1f) deg: %s.',
        steady='steady',unsteady='unsteady',
        bank = 'Riding a bicycle uses the shortest heading change and a gradual roll response. Other modes and the approach use bounded steering tilt.',
        bank_rows = {
            'Bicycle +179 to -179 degrees is a +2 degree turn; bank %+.2f deg.',
            'Straight bicycle: previous %+.2f deg relaxes to %+.2f deg.',
            'Handcart: steering -0.6 at 3 m/s gives %+.2f deg.',
            'Bicycle approach (not riding): bounded steering gives %+.2f deg.',
        },
        corn = 'Corn reduces stress from %d to %d. It is still blocked at %.2f s remaining; moving time counts. Two seconds at rest reduce %d to %d.',
        retreat = 'Rest resets the %.2f s hold to %.2f. Only a fresh %.0f consecutive seconds at maximum stress makes her leave safely.',
        office = 'Waiting or offering corn does not bring her back. The Office returns her unharmed at %d stress and preserves %d recorded retreat(s).',
    },
    pt = {
        subtitle = 'Legenda do roteiro original após o milho (somente leitura):',
        cluck = 'Gimbalina: Cocoricó estável! Gimbalina alinhou o cardã e zerou o tremor da câmera.',
        banner = 'Exercício simulado. Não altera campanha, inventário nem câmera.',
        attitude = 'A cabeça compensa até 45 graus por eixo. O sprint compara cada eixo residual com 5 graus, não a magnitude do vetor.',
        attitude_row = 'Estresse %d; corpo (%+.1f, %+.1f) graus -> cabeça (%+.1f, %+.1f) graus: %s.',
        steady='estável',unsteady='instável',
        bank = 'Ao pedalar, usa-se a menor variação de rumo e uma resposta gradual de inclinação. Outros modos e a aproximação usam inclinação limitada pelo comando de direção.',
        bank_rows = {
            'Bicicleta de +179 a -179 graus: giro de +2 graus; inclinação %+.2f graus.',
            'Bicicleta em linha reta: inclinação anterior %+.2f graus diminui para %+.2f graus.',
            'Carrinho: comando -0.6 a 3 m/s resulta em %+.2f graus.',
            'Aproximação da bicicleta (sem pedalar): inclinação limitada de %+.2f graus.',
        },
        corn = 'O milho baixa o estresse de %d para %d. Ainda faltam %.2f s para poder dar milho; o tempo em movimento conta. Dois segundos de repouso baixam de %d para %d.',
        retreat = 'O repouso zera a contagem de %.2f s (vai a %.2f). Ela só se afasta em segurança após %.0f segundos consecutivos de estresse máximo.',
        office = 'Esperar ou oferecer milho não a traz de volta. No Escritório ela volta ilesa, com estresse %d, e o histórico mantém %d afastamento(s).',
    },
}

local function tell(player, message)
    outputChatBox('[GSA Reference] ' .. message, player)
end

addCommandHandler('gsagimbalina', function(player, _, chapter, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    chapter = chapter and chapter:lower()
    local lang = locale and lang_for[locale:lower()] or (not locale and 'en')
    if extra or not lang or (chapter ~= 'corn' and chapter ~= 'retreat' and chapter ~= 'office' and chapter ~= 'subtitle' and chapter ~= 'attitude' and chapter ~= 'bank') then
        tell(player, help)
        return
    end
    local text = words[lang]
    if chapter == 'subtitle' then
        tell(player, text.subtitle)
        tell(player, text.cluck)
        return
    end
    if chapter == 'attitude' then
        tell(player,text.banner)
        tell(player,text.attitude)
        for _,row in ipairs(attitude_examples()) do
            tell(player,text.attitude_row:format(row.stress,row.body[1],row.body[2],
                math.deg(row.residual[1]),math.deg(row.residual[2]),row.steady and text.steady or text.unsteady))
        end
        return
    end
    if chapter == 'bank' then
        local rows=bank_examples()
        tell(player,text.banner)
        tell(player,text.bank)
        for i,row in ipairs(rows) do
            if i==2 then
                tell(player,text.bank_rows[i]:format(math.deg(row.old_bank),math.deg(row.roll)))
            else
                tell(player,text.bank_rows[i]:format(math.deg(row.roll)))
            end
        end
        return
    end
    local r = replay(chapter == 'corn' and 'ordinary' or 'retreat')
    tell(player, text.banner)
    if chapter == 'corn' then
        tell(player, text.corn:format(r[4].stress, r[5].stress, r[8].cooldown_s, r[10].stress, r[11].stress))
    elseif chapter == 'retreat' then
        tell(player, text.retreat:format(r[1].max_hold_s, r[2].max_hold_s, r[6].max_hold_s))
    else
        tell(player, text.office:format(r[10].stress, r[10].retreat_count))
    end
end)
