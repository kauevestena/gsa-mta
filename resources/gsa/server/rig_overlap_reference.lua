-- Private, read-only original overlap reference. No live sampling or progression.
local R=GSA.originalRigOverlapReference
local null=GSA.codec.null
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function pct(n,pt)
    local s=string.format('%.1f%%',n*100)
    return pt and (s:gsub('%.',',')) or s
end
addCommandHandler('gsarigoverlap',function(player,_,case,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    local example=R.example(case or 'partial_geometry_is_not_complete')
    if not example or extra or (locale and not locales[locale:lower()]) then
        tell(player,'Usage: /gsarigoverlap [all_pairs_pass|mean_hides_bad_pair|partial_geometry_is_not_complete|no_measurable_pairs|one_sample|disjoint_geometry] [en|pt]')
        return
    end
    local row=R.summary(example)
    local pt=lang=='pt'
    local values={}
    for i,n in ipairs(row.pair_overlap) do values[i]=n==null and (pt and 'ausente' or 'missing') or pct(n,pt) end
    tell(player,(pt and 'Pares consecutivos: ' or 'Consecutive pairs: ')..(#values>0 and table.concat(values,', ') or (pt and 'nenhum' or 'none')))
    tell(player,(pt and 'Média original: ' or 'Original mean: ')..pct(row.original_mean,pt)..(pt and ' | resumo original: ' or ' | original summary: ')..(row.original_summary_pass and (pt and 'passa' or 'passes') or (pt and 'falha' or 'fails')))
    tell(player,(pt and 'Pares ausentes: ' or 'Missing pairs: ')..row.missing_pair_count..(row.complete and (pt and ' | geometria completa' or ' | complete geometry') or (pt and ' | evidência incompleta' or ' | incomplete evidence')))
    tell(player,pt and 'Diagnóstico de referência: não é aprovação de missão. Ausente não equivale a zero.' or 'Diagnostic reference: not mission acceptance. Missing does not mean zero.')
end)
