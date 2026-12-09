---@meta

---What MakeUnlockElement takes, the fields we use
---@class EllesmereUIUnlockElementOptions
---@field key string
---@field label string
---@field group string
---@field order number
---@field getFrame fun(key: string): Frame
---@field getSize fun(key: string): number, number
---@field savePos fun(key: string, point: string, relPoint: string, x: number, y: number)
---@field loadPos fun(key: string): table?
---@field clearPos fun(key: string)
---@field applyPos fun(key: string)
---@field isPositionHeld? fun(key: string): boolean
---@field noInitHook? boolean
---@field noAnchorTo? boolean
---@field noResize? boolean

---@class EllesmereUIAddon
---@field RegisterUnlockElements fun(self: EllesmereUIAddon, elements: table[], folder?: string)
---@field MakeUnlockElement fun(opts: EllesmereUIUnlockElementOptions): table

---ElvUI's AceDB object, the profile parts we use
---@class ElvUIData
---@field profiles table<string, table>
---@field GetCurrentProfile fun(self: ElvUIData): string
---@field RegisterCallback fun(owner: table, event: string, handler: fun(event: string, ...: any))

---@class ElvUIMoverHolder
---@field mover { textString: string, configString: string? }
---@field types table<string, true> the filters ElvUI lists it under, SOLO for the single unit frames and their parts

---@class ElvUIEngine
---@field db { movers: table<string, string>? }
---@field data ElvUIData
---@field CreatedMovers table<string, ElvUIMoverHolder>
---@field DisabledMovers table<string, ElvUIMoverHolder>
---@field SetMoverPoints fun(self: ElvUIEngine, name: string, parent?: Frame)

---@class _G
---@field EllesmereUI EllesmereUIAddon
---@field ElvUI { [1]: ElvUIEngine }
