-- Private server-requested local geometry, not a camera or campaign receipt.
-- There is intentionally no event sent back to the server.
local owned
local function kit()
    local resource=getResourceFromName('gsa_bus_course')
    return resource and getResourceState(resource)=='running' and exports.gsa_bus_course or nil
end
local function mount(corner,port,waterfront,dimension)
    if source~=resourceRoot then return end
    if owned and isElement(owned) then return end
    owned=nil
    local course=kit()
    if not course then return end
    -- Never use an older unconditional mounting API without an identity.
    local called,mounted,token=pcall(function()
        return course:mountBusCourseCheck(corner,port,waterfront,dimension)
    end)
    if called and mounted and token and isElement(token) then owned=token end
end
local function unmount()
    if source~=resourceRoot then return end
    local token=owned
    owned=nil
    if not token or not isElement(token) then return end
    local course=kit()
    if course then course:unmountBusCourse(token) end
end
addEvent('gsa:busCourseMount',true)
addEventHandler('gsa:busCourseMount',resourceRoot,mount,false)
addEvent('gsa:busCourseUnmount',true)
addEventHandler('gsa:busCourseUnmount',resourceRoot,unmount,false)
addEventHandler('onClientResourceStop',resourceRoot,unmount,false)
