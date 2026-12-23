-- Small deterministic data-only JSON codec. Never executes serialized input.
GSA = GSA or {}
local C = {}
GSA.codec = C
C.null = {}
C.empty_object = {} -- An unmarked empty Lua table still encodes as a JSON array.
local escapes = { ['"']='\\"', ['\\']='\\\\', ['\b']='\\b', ['\f']='\\f', ['\n']='\\n', ['\r']='\\r', ['\t']='\\t' }
local function quote(s)
    return '"' .. s:gsub('[%z\1-\31\\"]', function(c)
        return escapes[c] or string.format('\\u%04x', c:byte())
    end) .. '"'
end
function C.encode(v)
    if v == C.null or v == nil then return 'null' end
    if v == C.empty_object then return '{}' end
    local t = type(v)
    if t == 'boolean' then return tostring(v) end
    if t == 'number' then
        assert(v == v and math.abs(v) < math.huge, 'nonfinite number')
        return string.format('%.17g', v)
    end
    if t == 'string' then return quote(v) end
    assert(t == 'table', 'unsupported JSON type')
    local parts, keys, n, array = {}, {}, 0, true
    for k in pairs(v) do
        n = n + 1
        if type(k) ~= 'number' or k < 1 or k % 1 ~= 0 then array = false end
        keys[#keys+1] = k
    end
    if array and n == #v then
        for i=1,n do parts[i] = C.encode(v[i]) end
        return '[' .. table.concat(parts, ',') .. ']'
    end
    for _, k in ipairs(keys) do assert(type(k)=='string', 'invalid object key') end
    table.sort(keys)
    for _, k in ipairs(keys) do parts[#parts+1] = quote(k)..':'..C.encode(v[k]) end
    return '{'..table.concat(parts, ',')..'}'
end
function C.decode(s, preserve_empty_objects)
    local i = 1
    local function ws() local _, e = s:find('^%s*', i); i=e+1 end
    local function take(c) ws(); assert(s:sub(i,i)==c, 'expected '..c); i=i+1 end
    local function str()
        take('"')
        local out={}
        while i<=#s do
            local c=s:sub(i,i); i=i+1
            if c=='"' then return table.concat(out) end
            if c=='\\' then
                local e=s:sub(i,i); i=i+1
                local map={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
                if e=='u' then
                    local hex=s:sub(i,i+3); assert(hex:match('^%x%x%x%x$'))
                    local cp=tonumber(hex,16); i=i+4
                    if cp>=0xD800 and cp<=0xDBFF then
                        assert(s:sub(i,i+1)=='\\u'); local low=tonumber(s:sub(i+2,i+5),16)
                        assert(low and low>=0xDC00 and low<=0xDFFF); i=i+6
                        cp=0x10000+(cp-0xD800)*1024+low-0xDC00
                    end
                    assert(cp<0xD800 or cp>0xDFFF)
                    if cp<128 then c=string.char(cp)
                    elseif cp<2048 then c=string.char(192+math.floor(cp/64),128+cp%64)
                    elseif cp<65536 then c=string.char(224+math.floor(cp/4096),128+math.floor(cp/64)%64,128+cp%64)
                    else c=string.char(240+math.floor(cp/262144),128+math.floor(cp/4096)%64,128+math.floor(cp/64)%64,128+cp%64) end
                else c=assert(map[e], 'invalid escape') end
            else assert(c:byte()>=32, 'control character') end
            out[#out+1]=c
        end
        error('unterminated string')
    end
    local val
    val=function()
        ws(); local c=s:sub(i,i)
        if c=='"' then return str() end
        if c=='{' or c=='[' then
            local obj, close = c=='{', c=='{' and '}' or ']'
            i=i+1; ws(); local v={}
            if s:sub(i,i)==close then i=i+1; return obj and preserve_empty_objects==true and C.empty_object or v end
            while true do
                if obj then local k=str(); take(':'); assert(v[k]==nil,'duplicate key'); v[k]=val()
                else v[#v+1]=val() end
                ws(); if s:sub(i,i)==close then i=i+1; return v end
                take(',')
            end
        end
        for _, word in ipairs({'true','false','null'}) do
            if s:sub(i,i+#word-1)==word then
                i=i+#word
                if word=='null' then return C.null end
                return word=='true'
            end
        end
        local token=s:match('^-?%d+%.?%d*[eE]?[+-]?%d*',i)
        local n=token and tonumber(token); assert(n and n==n and math.abs(n)<math.huge,'invalid number')
        i=i+#token; return n
    end
    local result=val(); ws(); assert(i>#s,'trailing JSON'); return result
end
