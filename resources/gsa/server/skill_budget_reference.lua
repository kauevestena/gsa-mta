-- Original non-scientific skill budget; this port does not spend skill points.
local Q=GSA.originalSkillTree
local ids={'DefensiveDriving','Navigation','Calibration','Processing','Negotiation','NightShift'}
local names={
    en={'Defensive driving: impact/fine reduction','Navigation: autonomy efficiency','Calibration: fee reduction',
        'Processing: time reduction','Negotiation: eligible service discount','Night shift: night stamina bonus'},
    pt={'Direção defensiva: redução de impacto/multa','Navegação: eficiência da autonomia','Calibração: redução de taxa',
        'Processamento: redução de tempo','Negociação: desconto elegível em serviços','Turno noturno: bônus de energia noturna'}
}
local copy={
    en={career='Implemented committed career XP: story %d + University %d + City Hall %d = %d. Training excluded.',
        prepared='Prepared XP and ranks only; no saved XP or skill was changed.',
        budget='XP %d · earned %d · allocated in this preview %d · remaining %d (500 XP per point).',
        row='%s: rank %d/3; listed benefit %d%%.',cap='Already rank 3 (cap checked before budget).',
        short='No available skill point.',ok='Would reach rank %d, consuming one available point.',
        note='Reference only: no skill allocation, payment, implemented effect, or survey QC change.',
        unavailable='Could not verify committed career XP. Log in and check the career records.'},
    pt={career='XP confirmado da carreira implementada: história %d + Universidade %d + Prefeitura %d = %d. Treino excluído.',
        prepared='XP e níveis simulados; nenhum XP salvo ou habilidade foi alterado.',
        budget='XP %d · pontos ganhos %d · alocados na simulação %d · restantes %d (500 XP por ponto).',
        row='%s: nível %d/3; benefício previsto %d%%.',cap='Já está no nível 3 (limite verificado antes do saldo).',
        short='Não há ponto de habilidade disponível.',ok='Chegaria ao nível %d, consumindo um ponto disponível.',
        note='Apenas referência: sem alocação, pagamento, efeito implementado ou alteração do controle de qualidade.',
        unavailable='Não foi possível verificar XP confirmado. Entre na conta e confira os registros da carreira.'}
}
local function tell(player,line) outputChatBox('[GSA Skill Reference] '..line,player) end
local function zero()
    local out={};for _,id in ipairs(ids) do out[id]=0 end;return out
end
local function parse_ranks(text)
    if not text or not text:match('^[0-3],[0-3],[0-3],[0-3],[0-3],[0-3]$') then return nil end
    local out,i={},0
    for value in text:gmatch('[0-3]') do i=i+1;out[ids[i]]=tonumber(value) end
    return out
end
local function career(player)
    local story=0
    local account=getPlayerAccount(player)
    if not account or isGuestAccount(account) then return nil end
    for i=1,4 do
        local campaign,owner,why=GSA.story.load(player,string.format('HIST-%02d',i))
        if getPlayerAccount(player)~=account or (campaign and owner~=account) then return nil end
        if campaign then story=story+GSA.progression.view(campaign).story_xp
        elseif why~='mission_locked' then return nil end
    end
    local u,h=GSA.university_commission.earned(account),GSA.drainage_commission.earned(account)
    if not u or not h or type(u.xp)~='number' or type(h.xp)~='number' or getPlayerAccount(player)~=account then return nil end
    local total=story+u.xp+h.xp
    local ranks=zero()
    if not Q.inspect(total,ranks) then return nil end
    return total,story,u.xp,h.xp
end
local function usage(player)
    tell(player,'Use /gsaskillbook career [en|pt] or /gsaskillbook example en 3500 1,1,1,1,1,1 DefensiveDriving.')
    tell(player,'Rank order: DefensiveDriving, Navigation, Calibration, Processing, Negotiation, NightShift.')
end
addCommandHandler('gsaskillbook',function(player,_,mode,lang,xp_arg,ranks_arg,track,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    mode,lang=mode or 'career',lang or 'en'
    local words=copy[lang]
    if extra or not words or (mode~='career' and mode~='example') then return usage(player) end
    local xp,ranks,request
    if mode=='career' then
        if xp_arg or ranks_arg or track then return usage(player) end
        local story,u,h
        xp,story,u,h=career(player)
        if not xp then return tell(player,words.unavailable) end
        ranks=zero()
        tell(player,words.career:format(story,u,h,xp))
    else
        xp=tonumber(xp_arg);ranks=parse_ranks(ranks_arg)
        if not ranks or not Q.inspect(xp,ranks) or not track then return usage(player) end
        request=Q.reference(xp,ranks,track)
        if not request then return usage(player) end
        tell(player,words.prepared)
    end
    local view=Q.inspect(xp,ranks)
    tell(player,words.budget:format(xp,view.earned,view.spent,view.available))
    for i,row in ipairs(view.tracks) do
        tell(player,words.row:format(names[lang][i],row.rank,math.floor(row.benefit_fraction*100+0.5)))
    end
    if request then
        tell(player,request.success and words.ok:format(request.new_rank)
            or request.reason_key=='progression.error.track_maxed' and words.cap or words.short)
    end
    tell(player,words.note)
end)
