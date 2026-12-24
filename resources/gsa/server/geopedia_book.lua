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
local words={
    en={title='Geopédia M2: committed story delivery status only.',pending='Pending',earned='Unlocked',
        login='Sign in to inspect your campaign book.',invalid='Campaign receipt could not be verified. No entitlement inferred.',
        caution='Preview pages remain readable. Reading and training do not award these entries; other acquisition paths are not evaluated here.'},
    pt={title='Geopédia M2: apenas o estado da entrega de campanha registrada.',pending='Pendente',earned='Desbloqueado',
        login='Entre na sua conta para consultar o livro da campanha.',invalid='Não foi possível verificar o recibo da campanha. Nenhum direito inferido.',
        caution='As páginas de referência continuam legíveis. Leitura e treino não concedem entradas; outras aquisições não são avaliadas aqui.'}
}
local function tell(p,s) outputChatBox('[GSA Geopedia Book] '..s,p,180,230,255) end
addCommandHandler('gsageobook',function(p,_,lang,extra)
    if not isElement(p) or getElementType(p)~='player' then return end
    local w=words[lang or 'en']
    if not w or extra then return tell(p,'/gsageobook [en|pt]') end
    local rows,reason=Book.status(p)
    if not rows then return tell(p,reason=='login_required' and w.login or w.invalid) end
    tell(p,w.title)
    for _,r in ipairs(rows) do tell(p,(r.unlocked and w.earned or w.pending)..' · '..r[lang or 'en']) end
    tell(p,w.caution)
end)
