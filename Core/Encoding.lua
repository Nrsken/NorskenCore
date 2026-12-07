---@class NorskenCore
local Core = select(2, ...)

local pcall = pcall
local type = type

local DecompressString = C_EncodingUtil.DecompressString
local DeserializeCBOR = C_EncodingUtil.DeserializeCBOR
local CompressString = C_EncodingUtil.CompressString
local SerializeCBOR = C_EncodingUtil.SerializeCBOR
local DecodeBase64 = C_EncodingUtil.DecodeBase64
local EncodeBase64 = C_EncodingUtil.EncodeBase64

local OPTIMIZE_SIZE = Enum.CompressionLevel.OptimizeForSize
local DEFLATE = Enum.CompressionMethod.Deflate

-- Our export strings and Blizzard's Cooldown Manager layouts are CBOR, Deflate, then Base64

---@param data table
---@param variant Enum.Base64Variant? Standard when nil, HidingBar's strings are StandardUrlSafe
---@return string? encoded nil when the data can't be packed
function Core:EncodeTable(data, variant)
    local ok, encoded = pcall(function()
        return EncodeBase64(CompressString(SerializeCBOR(data), DEFLATE, OPTIMIZE_SIZE), variant)
    end)
    if not ok then return nil end

    return encoded
end

---@param text string without any prefix
---@param variant Enum.Base64Variant? the one it was encoded with, Standard when nil
---@return table? data nil when the text isn't a packed table
function Core:DecodeTable(text, variant)
    -- Untrusted pasted text and these natives raise rather than return nil
    local ok, data = pcall(function()
        local compressed = DecodeBase64(text, variant)
        local serialized = compressed and DecompressString(compressed, DEFLATE)
        return serialized and DeserializeCBOR(serialized)
    end)

    -- A crafted string can deserialize cleanly into a scalar
    if not ok or type(data) ~= 'table' then return nil end

    return data
end
