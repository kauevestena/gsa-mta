-- Original F18 album order and explicit replacement. IDs only: no images, files or awards.
local capacity = 30
local messages = {
    added = 'album.status.saved', already_present = 'album.status.already_saved',
    needs_confirmation = 'album.prompt.full_confirm_replacement', replaced = 'album.status.replaced',
}
local function id_ok(id)
    return type(id) == 'string' and id:find('%S') ~= nil
end

local function restore(album)
    if type(album) ~= 'table' then return nil end
    local next_album, ids = {}, {}
    local count, maximum = 0, 0
    for index, id in pairs(album) do
        if type(index) ~= 'number' or index < 1 or index > capacity or index ~= math.floor(index)
            or not id_ok(id) or ids[id] then return nil end
        ids[id], next_album[index] = index, id
        count, maximum = count + 1, math.max(maximum, index)
    end
    if count ~= maximum then return nil end
    return next_album, ids
end

local function apply(album, request)
    local entries, ids = restore(album)
    if not entries or type(request) ~= 'table' or not id_ok(request.entry_id) then return nil end
    local id = request.entry_id
    local result = {entries = entries}
    if request.op == 'remove' then
        local index = ids[id]
        if index then table.remove(entries, index) end
        result.removed = index ~= nil
        return result
    end
    if request.op ~= 'add' or request.prepared_masked ~= true
        or (request.confirm ~= nil and type(request.confirm) ~= 'boolean')
        or (request.replace_id ~= nil and type(request.replace_id) ~= 'string') then return nil end

    local status = 'needs_confirmation'
    if ids[id] then
        status = 'already_present'
    elseif #entries < capacity then
        entries[#entries + 1] = id
        status = 'added'
    elseif request.confirm and id_ok(request.replace_id) then
        local index = ids[request.replace_id]
        if index then
            entries[index] = id
            result.replaced_id = request.replace_id
            status = 'replaced'
        else
            result.message_key = 'album.error.replace_target_not_found'
        end
    end
    result.status = status
    result.message_key = result.message_key or messages[status]
    result.privacy_masked = true -- From the prepared input, not a new privacy verdict.
    return result
end

GSA.blooperAlbum = {restore = restore, apply = apply}
