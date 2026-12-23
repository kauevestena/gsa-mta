-- Prepared original terminal/HQ presentation cases; never read or change live player data.
local cues={
    ["city.street.offload_prompt"]={en="[E] Upload Field Observations to Terminal",pt="[E] Descarregar Observações no Terminal"},
    ["city.street.office_prompt"]={en="[E] Deliver & Settle Contract at GSA Survey HQ",pt="[E] Entregar e Liquidar Contrato na Sede GSA"},
    ["city.street.office_recover_gimbalina"]={en="[E] GSA Survey HQ · Recover Gimbalina & Open Tablet",pt="[E] Sede GSA · Recuperar Gimbalina e Abrir Tablet"},
    ["city.street.office_upload_first_prompt"]={en="GSA Survey HQ · Upload field data at the amber Terminal first, or press [E] to open Office",pt="Sede GSA · Descarregue os dados no Terminal âmbar antes, ou aperte [E] para abrir Escritório"},
    ["city.street.office_open_prompt"]={en="[E] Open GSA Survey HQ Tablet (Contracts & Office)",pt="[E] Abrir Tablet da Sede GSA (Contratos e Escritório)"},
    ["city.street.unload_recover_gimbalina"]={en="[E] Data Offload Terminal · Recover Gimbalina",pt="[E] Terminal de Descarga · Recuperar Gimbalina"},
    ["city.street.unload_collect_first_prompt"]={en="Data Offload Terminal · Capture survey data ([C] / LiDAR) first, then press [E] here to upload",pt="Terminal de Descarga · Capture dados ([C] / LiDAR) em campo antes de descarregar com [E]"},
    ["city.street.unload_idle_prompt"]={en="Data Offload Terminal · Accept a contract first, then press [E] here to upload field data",pt="Terminal de Descarga · Aceite um contrato primeiro e aperte [E] aqui para proteger os dados"}
}
local cases={
    {id="idle-at-basic-terminal",active=false,pending={0,0,0},protected={0,0,0},fled=false,office=false,eligible_unload=true,basic_unload=true},
    {id="active-collect-first",active=true,pending={0,0,0},protected={0,0,0},fled=false,office=false,eligible_unload=true,basic_unload=true},
    {id="active-photo-pending",active=true,pending={1,0,0},protected={0,0,0},fled=false,office=false,eligible_unload=true,basic_unload=true},
    {id="active-lidar-pending-special-pad",active=true,pending={0,1,0},protected={0,0,0},fled=false,office=false,eligible_unload=true,basic_unload=false},
    {id="active-boundary-pending-special-pad",active=true,pending={0,0,2},protected={0,0,0},fled=false,office=false,eligible_unload=true,basic_unload=false},
    {id="active-pending-at-HQ",active=true,pending={0,1,0},protected={0,0,0},fled=false,office=true,eligible_unload=false,basic_unload=false},
    {id="idle-HQ-contracts",active=false,pending={0,0,0},protected={0,0,0},fled=false,office=true,eligible_unload=false,basic_unload=false},
    {id="active-empty-HQ",active=true,pending={0,0,0},protected={0,0,0},fled=false,office=true,eligible_unload=false,basic_unload=false},
    {id="active-protected-photo-HQ",active=true,pending={0,0,0},protected={1,0,0},fled=false,office=true,eligible_unload=false,basic_unload=false},
    {id="active-protected-lidar-HQ",active=true,pending={0,0,0},protected={0,1,0},fled=false,office=true,eligible_unload=false,basic_unload=false},
    {id="active-protected-boundary-HQ",active=true,pending={0,0,0},protected={0,0,2},fled=false,office=true,eligible_unload=false,basic_unload=false},
    {id="HQ-pending-and-protected",active=true,pending={1,0,0},protected={1,0,0},fled=false,office=true,eligible_unload=false,basic_unload=false},
    {id="recover-at-HQ",active=true,pending={0,0,0},protected={0,0,0},fled=true,office=true,eligible_unload=false,basic_unload=false},
    {id="recover-at-terminal",active=true,pending={0,0,0},protected={0,0,0},fled=true,office=false,eligible_unload=true,basic_unload=true},
    {id="pending-offload-before-recovery",active=true,pending={1,0,0},protected={0,0,0},fled=true,office=false,eligible_unload=true,basic_unload=true},
    {id="protected-HQ-before-recovery",active=true,pending={0,0,0},protected={1,0,0},fled=true,office=true,eligible_unload=false,basic_unload=false},
    {id="special-pad-with-no-pending",active=true,pending={0,0,0},protected={1,0,0},fled=false,office=false,eligible_unload=true,basic_unload=false},
    {id="pending-at-ineligible-basic-pad",active=true,pending={0,1,0},protected={0,0,0},fled=false,office=false,eligible_unload=false,basic_unload=true},
    {id="other-location-outside-slice",active=true,pending={1,0,0},protected={0,0,0},fled=false,office=false,eligible_unload=false,basic_unload=false}
}
local prefix='city.street.'
local function positive(a) return a[1]>0 or a[2]>0 or a[3]>0 end
local function choose(c)
    local pending,protected=positive(c.pending),positive(c.protected)
    if c.active then
        if pending and c.eligible_unload then return prefix..'offload_prompt' end
        if protected and c.office then return prefix..'office_prompt' end
    end
    if c.office then
        if c.fled then return prefix..'office_recover_gimbalina' end
        if c.active and pending then return prefix..'office_upload_first_prompt' end
        return prefix..'office_open_prompt'
    end
    if c.basic_unload then
        if c.fled then return prefix..'unload_recover_gimbalina' end
        return prefix..(c.active and 'unload_collect_first_prompt' or 'unload_idle_prompt')
    end
    return nil
end
local function read(language,id)
    if language~='en' and language~='pt' then return nil end
    for _,c in ipairs(cases) do
        if c.id==id then
            local cue=choose(c)
            return {id=c.id,active=c.active,pending={c.pending[1],c.pending[2],c.pending[3]},
                protected={c.protected[1],c.protected[2],c.protected[3]},fled=c.fled,office=c.office,
                eligible_unload=c.eligible_unload,basic_unload=c.basic_unload,cue=cue,text=cue and cues[cue][language]}
        end
    end
    return nil
end
local function ids()
    local r={};for _,c in ipairs(cases) do r[#r+1]=c.id end;return r
end
GSA.originalStreetHandoffPreview={read=read,ids=ids}
local function tell(player,text) outputChatBox('[GSA Handoff Preview] '..text,player,190,220,200,false) end
addCommandHandler('gsahandoff',function(player,_,language,id,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    language=language or 'en';id=id or 'list'
    if extra or (language~='en' and language~='pt') then return tell(player,'/gsahandoff [en|pt] [list|case-id]') end
    local pt=language=='pt'
    if id=='list' then
        tell(player,pt and 'Casos preparados; não estado atual:' or 'Prepared cases; not current state:')
        for _,value in ipairs(ids()) do tell(player,value) end
        return
    end
    local row=read(language,id)
    if not row then return tell(player,'/gsahandoff [en|pt] [list|case-id]') end
    tell(player,pt and 'Exemplo do jogo original, não ação nem aprovação:' or 'Original game example, not an action or approval:')
    local function yes(v) return v and (pt and 'sim' or 'yes') or (pt and 'não' or 'no') end
    tell(player,(pt and 'Ativo / Gimbalina fora: ' or 'Active / Gimbalina away: ')..yes(row.active)..' / '..yes(row.fled))
    tell(player,(pt and 'Pendentes / protegidos (fotos, LiDAR, divisas): ' or 'Pending / protected (photos, LiDAR, boundary): ')..table.concat(row.pending,',')..' / '..table.concat(row.protected,','))
    tell(player,(pt and 'Sede / descarga elegível / terminal básico: ' or 'HQ / eligible unload / basic terminal: ')..yes(row.office)..' / '..yes(row.eligible_unload)..' / '..yes(row.basic_unload))
    tell(player,row.text or (pt and 'Nenhum aviso deste recorte.' or 'No prompt from this slice.'))
end)
