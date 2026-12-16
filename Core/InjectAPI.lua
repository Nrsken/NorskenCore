---@class NorskenCore
local Core = select(2, ...)

local EnumerateFrames = EnumerateFrames
local getmetatable = getmetatable
local CreateFrame = CreateFrame
local pairs = pairs
local type = type

---Add methods to an object's widget type through its metatable, keeping names it has
---@param object table any widget of the type
---@param methods table<string, function>
function Core:InjectAPI(object, methods)
    local mt = getmetatable(object)
    local index = mt and mt.__index
    if type(index) ~= 'table' then return end

    for name, fn in pairs(methods) do
        if index[name] == nil then
            index[name] = fn
        end
    end
end

-- Inject --

-- Onto every widget type with an instance by now
do
    local methods = Core.FrameMethods
    local object = CreateFrame('Frame')
    Core:InjectAPI(object, methods)
    Core:InjectAPI(object:CreateTexture(), methods)
    Core:InjectAPI(object:CreateMaskTexture(), methods)
    Core:InjectAPI(object:CreateLine(), methods)
    Core:InjectAPI(object:CreateFontString(), methods)

    local injected = { Frame = true }
    object = EnumerateFrames()
    while object do
        local objectType = object:GetObjectType()
        if not object:IsForbidden() and not injected[objectType] then
            Core:InjectAPI(object, methods)
            injected[objectType] = true
        end
        object = EnumerateFrames(object)
    end

    -- None of these exist this early, the wardrobe's models load on demand
    Core:InjectAPI(CreateFrame('ScrollFrame'), methods)
    Core:InjectAPI(CreateFrame('DressUpModel'), methods)
end
