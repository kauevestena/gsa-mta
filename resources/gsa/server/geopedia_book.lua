-- Derive the original M2 story-book entitlement from the committed
-- HIST-01 receipt, prerequisite for the present MTA story chain.
-- Reading a preview, active job, failed QC/write, or training never grants it.
local Book = {}
GSA.geopedia_book = Book
local entries={
    {id='geopedia_coverage',en="Coverage & Field vs Official QC",pt="Cobertura de Campo vs CQ Oficial"},
    {id='geopedia_exposure_blur',en="Exposure, Motion Blur, Glare & Rolling Shutter",pt="Exposição, Arrasto, Ofuscamento e Rolling Shutter"},
    {id='geopedia_control_vs_check',en="Control Targets vs Independent Checkpoints",pt="Pontos de Controle vs Checkpoints Independentes"},
    {id='geopedia_privacy',en="Mandatory Privacy Redaction",pt="Mascaramento Obrigatório de Privacidade"}
}
function Book.status(player)
    local campaign, _, reason=GSA.story.load(player,'HIST-01')
    if not campaign then return nil,reason end
    local open=campaign.state=='completed'
    local rows={}
    for _,row in ipairs(entries) do
        rows[#rows+1]={id=row.id,en=row.en,pt=row.pt,unlocked=open}
    end
    return rows
end
-- Original coordinator reference only. These ID sets are deliberately
-- distinct from the port's actual M2 receipt and never touch an account.
local milestones={
    M1={'geopedia_datum_projection','geopedia_heights'},
    M2={'geopedia_control_vs_check','geopedia_coverage','geopedia_exposure_blur','geopedia_privacy'},
    M3={'geopedia_gnss_dgnss','geopedia_overlap'},
    M4={'geopedia_base_rtk_ppk','geopedia_boresight','geopedia_camera_calibration','geopedia_historical_geodesy',
        'geopedia_imu_ins','geopedia_lever_arm','geopedia_rmse','geopedia_territory_attention','geopedia_time_sync'},
    M5={'geopedia_dmi_zupt','geopedia_lidar_density','geopedia_lidar_occlusion','geopedia_trajectory_drift'},
    M6={'geopedia_lidar_returns'},
}
local level_milestones={{3,'M4'},{4,'M5'},{5,'M6'}}
local function sorted_keys(set)
    local result={}
    for id in pairs(set) do result[#result+1]=id end
    table.sort(result)
    return result
end
function Book.reference_step(prior,action,value)
    -- Only valid noncollectible entry IDs from the original book may be
    -- copied into the prepared reference state; no live account is accepted.
    local valid={}
    for _,ids in pairs(milestones) do for _,id in ipairs(ids) do valid[id]=true end end
    local state={}
    for _,id in ipairs(prior or {}) do
        if not valid[id] then return nil,'unknown_reference_entry' end
        state[id]=true
    end
    local added={}
    local function grant(group)
        for _,id in ipairs(group) do
            if not state[id] then state[id]=true; added[id]=true end
        end
    end
    if action=='milestone' then
        if not milestones[value] then return nil,'unknown_reference_milestone' end
        grant(milestones[value])
    elseif action=='platform' then
        if type(value)~='number' or value~=math.floor(value) or value<0 or value>6 then
            return nil,'invalid_reference_platform_level'
        end
        for _,threshold in ipairs(level_milestones) do
            if value>=threshold[1] then grant(milestones[threshold[2]]) end
        end
    elseif action~='restore' or value~=nil then return nil,'unknown_reference_action' end
    return sorted_keys(state),sorted_keys(added)
end
function Book.reference_summary()
    local state,added={},{}
    local rows={}
    for _,step in ipairs({{'milestone','M1'},{'milestone','M2'},{'milestone','M3'},
        {'platform',2},{'platform',3},{'platform',4},{'platform',1},{'platform',5}}) do
        state,added=Book.reference_step(state,step[1],step[2])
        rows[#rows+1]={action=step[1],value=step[2],added=#added,total=#state}
    end
    return rows
end
local words={
    en={title='Geopédia M2: committed story delivery status only.',pending='Pending',earned='Unlocked',
        login='Sign in to inspect your campaign book.',invalid='Campaign receipt could not be verified. No entitlement inferred.',
        caution='Preview pages remain readable. Reading and training do not award these entries; other acquisition paths are not evaluated here.'},
    pt={title='Geopédia M2: apenas o estado da entrega de campanha registrada.',pending='Pendente',earned='Desbloqueado',
        login='Entre na sua conta para consultar o livro da campanha.',invalid='Não foi possível verificar o recibo da campanha. Nenhum direito inferido.',
        caution='As páginas de referência continuam legíveis. Leitura e treino não concedem entradas; outras aquisições não são avaliadas aqui.'}
}
local function tell(p,s) outputChatBox('[GSA Geopedia Book] '..s,p,180,230,255) end
local function reference(p,lang)
    local pt=lang=='pt'
    tell(p,pt and 'Cronologia de referência do livro original: não é seu livro de campanha.'
        or 'Original book chronology: prepared reference, not your campaign book.')
    for _,r in ipairs(Book.reference_summary()) do
        local step=r.action=='milestone' and r.value or ((pt and 'Nível ' or 'Level ')..r.value)
        tell(p,('%s: +%d, total %d.'):format(step,r.added,r.total))
    end
    tell(p,pt and '8 entradas de colecionáveis têm regras separadas; nenhum item é concedido por esta consulta.'
        or '8 collectible entries use separate rules; nothing is awarded by this preview.')
end

addCommandHandler('gsageobook',function(p,_,lang,extra)
    if not isElement(p) or getElementType(p)~='player' then return end
    if lang=='reference' then
        if extra and not words[extra] then return tell(p,'/gsageobook reference [en|pt]') end
        return reference(p,extra or 'en')
    end
    local w=words[lang or 'en']
    if not w or extra then return tell(p,'/gsageobook [en|pt] or /gsageobook reference [en|pt]') end
    local rows,reason=Book.status(p)
    if not rows then return tell(p,reason=='login_required' and w.login or w.invalid) end
    tell(p,w.title)
    for _,r in ipairs(rows) do tell(p,(r.unlocked and w.earned or w.pending)..' · '..r[lang or 'en']) end
    tell(p,w.caution)
end)
