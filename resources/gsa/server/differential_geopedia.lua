-- Player-facing prepared DGNSS/PPK numerical readings. Original references
-- gsa-spec #250-253, consumed through the conformance-tested pure modules.
-- No account access, live observations, equipment rental, processing or credit.
local D,R,P,C=GSA.originalDgnssReference,GSA.originalDgnssRoverGates,
    GSA.originalPpkPreflight,GSA.originalPpkControlGate
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function number(lang,fmt,value)
    local text=string.format(fmt,value)
    if lang=='pt' then text=text:gsub('%.',',') end
    return text
end
local function quote(calm,balance)
    return assert(D.freshRental({calm=calm,balance_coords=balance,apply_calm_subsidy=true,minimum_openness=.8}))
end
local mark={mark_id='mark_pracamatriz',window_start_s=0,window_end_s=120}
local function gate(offset,matched)
    return assert(R.preparedGate(mark,mark.mark_id,{rover_available=true,rover_position_present=true,
        timestamp_s=60,measured_offset_from_known_base_enu=offset,base_interpolation_available=matched}))
end
local function sigma(profile)
    return assert(P.preparedSigma({profile_id=profile,baseline_m=5000,openness=.8}))
end
local function control(residual,cov,declared,checkpoint,reserved)
    return assert(C.reference({point_id='CTRL_A',residual_enu_m=residual,prior_position_covariance_m2=cov,
        declared_sigma_m=declared,is_checkpoint=checkpoint,reserved_ids=reserved}))
end
local function rental(lang)
    local ordinary,calm49,calm50=quote(false,100),quote(true,49),quote(true,50)
    local c=assert(D.correction({500100,7400100,100},{500100.6,7400099.6,100.2}))
    local correction=table.concat({number(lang,'%+.2f',c[1]),number(lang,'%+.2f',c[2]),number(lang,'%+.2f',c[3])},'; ')
    if lang=='pt' then return {
        'DGNSS: aluguel e registro da base.',
        ('Preço normal %d Coords; subsídio opcional no modo Calmo: saldo 49 paga %d, saldo 50 paga %d.'):format(ordinary.effective_fee_coords,calm49.effective_fee_coords,calm50.effective_fee_coords),
        'ENU conhecido menos medido: ('..correction..') m.',
        'Abertura 0,8 atende ao mínimo da base. Sem uma observação elegível, nada é registrado; aluguel não garante correção.'
    } end
    return {
        'DGNSS: base rental and recording.',
        ('Normal fee %d Coords; optional Calm subsidy: balance 49 pays %d, balance 50 pays %d.'):format(ordinary.effective_fee_coords,calm49.effective_fee_coords,calm50.effective_fee_coords),
        'Known minus measured ENU: ('..correction..') m.',
        'Base openness 0.8 meets the minimum. Without an eligible observation nothing is recorded; renting does not guarantee correction.'
    }
end
local function rover(lang)
    local r=gate({3000,4000,600},true)
    local at,over,missing=gate({10000,0,1000},true),gate({10000.001,0,0},true),gate({3000,4000,0},false)
    assert(at.differential_applied and not over.differential_applied and missing.original_observation_retained)
    if lang=='pt' then return {
        'DGNSS: alcance e retorno do rover.',
        ('3 km Leste, 4 km Norte: %d m na horizontal; sigma residual modelado %s m.'):format(r.baseline_m,number(lang,'%.2f',r.residual_sigma_m)),
        'Exatamente 10 km é elegível; acima disso, não. Sem correção da base, retém-se a observação original.',
        'Multipath local permanece. O sigma residual não é o RMSE total.'
    } end
    return {
        'DGNSS: rover range and fallback.',
        ('3 km East, 4 km North: %d m horizontal baseline; modeled residual sigma %s m.'):format(r.baseline_m,number(lang,'%.2f',r.residual_sigma_m)),
        'Exactly 10 km is eligible; farther is not. Without a base correction, retain the original observation.',
        'Local multipath remains. Residual sigma is not total RMSE.'
    }
end
local function ppk(lang)
    local code,phase=number(lang,'%.5f',sigma('gnss_navigation')),number(lang,'%.5f',sigma('gnss_rtk_fix'))
    local missing=assert(P.reference({base_samples_s=GSA.codec.null,rover_epochs={}}))
    assert(missing.live_trajectory_retained_on_failure)
    if lang=='pt' then return {
        'PPK: verificação do log e sigma modelado.',
        'A 5 km e abertura 0,8: sigma de código '..code..' m; de fase '..phase..' m.',
        'O log da base deve cobrir o intervalo disponível do rover a até 2 s; logs mais longos servem. Requer ao menos uma época elegível com correção.',
        missing.diagnostic_code..': mantém-se a trajetória original. São termos do modelo, não acurácia medida.'
    } end
    return {
        'PPK: log preflight and modeled sigma.',
        'At 5 km and openness 0.8: code sigma '..code..' m; phase sigma '..phase..' m.',
        'The base log must cover the available rover span to within 2 s; longer logs are fine. At least one eligible matched epoch is needed.',
        missing.diagnostic_code..': retain the original trajectory. These are model terms, not measured accuracy.'
    }
end
local function controls(lang)
    local corr={{.96,.8,0},{.8,.96,0},{0,0,.96}}
    local a,b=control({2,2,0},corr,.2,false,{}),control({2,-2,0},corr,.2,false,{})
    local cq=control({1,1,1},corr,-1,false,{'CTRL_A'})
    assert(a.applied and b.flagged_as_outlier and cq.rejected_as_cq_checkpoint)
    if lang=='pt' then return {
        'PPK: controle versus checkpoint independente.',
        'Covariância positiva E/N 0,8 m², variâncias 1 m²: resíduos (2, 2, 0) dão D '..number(lang,'%.3f',a.mahalanobis_distance)..'; (2, -2, 0) dão D '..number(lang,'%.3f',b.mahalanobis_distance)..'.',
        'O segundo falha: rejeita-se se qualquer eixo excede 3 sigmas OU D excede 3,76.',
        cq.reason_key..': checkpoint independente fica fora da estimação.'
    } end
    return {
        'PPK: control versus independent checkpoint.',
        'Positive E/N covariance 0.8 m², unit variances: residuals (2, 2, 0) give D '..number(lang,'%.3f',a.mahalanobis_distance)..'; (2, -2, 0) give D '..number(lang,'%.3f',b.mahalanobis_distance)..'.',
        'The second fails: reject if any axis exceeds 3 sigma OR D exceeds 3.76.',
        cq.reason_key..': exclude independent checkpoints from estimation.'
    }
end
local pages={rental=rental,rover=rover,ppk=ppk,control=controls}
addCommandHandler('gsadifferential',function(player,_,page,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    local lesson=page and pages[page:lower()]
    if extra or not lesson or (locale and not locales[locale:lower()]) then
        return tell(player,'Usage: /gsadifferential rental|rover|ppk|control [en|pt]')
    end
    for _,line in ipairs(lesson(lang)) do tell(player,line) end
    tell(player,lang=='pt' and 'Exemplo preparado. Não aluga base, corrige observações, ajusta trajetória nem concede crédito.'
        or 'Prepared example only. No base rental, corrected observation, trajectory adjustment or credit.')
end)
