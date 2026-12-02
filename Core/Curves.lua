---@class NorskenCore
local Core = select(2, ...)

local CreateColor = CreateColor
local unpack = unpack

local CreateColorCurve = C_CurveUtil.CreateColorCurve
local CreateCurve = C_CurveUtil.CreateCurve

local Step = Enum.LuaCurveType.Step

-- One decimal below 3 seconds
-- Pulled in by 0.2, as odd timings made it flash 1.x
local DurationDecimals = CreateCurve()
DurationDecimals:SetType(Step)
DurationDecimals:AddPoint(0.09, 0)
DurationDecimals:AddPoint(0.1, 1)
DurationDecimals:AddPoint(2.8, 1)
DurationDecimals:AddPoint(2.9, 0)

-- Decimal places for a percentage, 2 below 10%, 1 below 100% and 0 at full
local PercentDecimals = CreateCurve()
PercentDecimals:SetType(Step)
PercentDecimals:AddPoint(0, 2)
PercentDecimals:AddPoint(0.1, 1)
PercentDecimals:AddPoint(1, 0)

-- Desaturated while a cooldown has time left
local ActionDesaturation = CreateCurve()
ActionDesaturation:SetType(Step)
ActionDesaturation:AddPoint(0, 0)
ActionDesaturation:AddPoint(0.001, 1)

-- Alpha from health percent, 0 at full and 1 when missing
local HealthMissingAlpha = CreateCurve()
HealthMissingAlpha:SetType(Step)
HealthMissingAlpha:AddPoint(0, 1)
HealthMissingAlpha:AddPoint(0.999, 1)
HealthMissingAlpha:AddPoint(1, 0)

-- A bar spark's alpha from its fill, hidden when empty or full
local BarSparkAlpha = CreateCurve()
BarSparkAlpha:SetType(Step)
BarSparkAlpha:AddPoint(0, 0)
BarSparkAlpha:AddPoint(0.001, 1)
BarSparkAlpha:AddPoint(1, 0)

-- A countdown text's alpha from its cooldown's duration, hidden for a GCD or lockout
local CountdownAlpha = CreateCurve()
CountdownAlpha:SetType(Step)
CountdownAlpha:AddPoint(0, 0)
CountdownAlpha:AddPoint(1.5, 1)

---@class NorskenCore.Curves
---@field DurationDecimals CurveObject
---@field PercentDecimals CurveObject
---@field ActionDesaturation CurveObject
---@field HealthMissingAlpha CurveObject
---@field BarSparkAlpha CurveObject
---@field CountdownAlpha CurveObject
---@field AuraDurationColor ColorCurveObject set by RefreshCurves, the settings don't exist while this file loads
Core.curves = {
    DurationDecimals = DurationDecimals,
    PercentDecimals = PercentDecimals,
    HealthMissingAlpha = HealthMissingAlpha,
    BarSparkAlpha = BarSparkAlpha,
    CountdownAlpha = CountdownAlpha,
    ActionDesaturation = ActionDesaturation,
}

function Core:RefreshCurves()
    local db = Core:GetSharedSettings().globalMedia
    local colors = db.profileColorCurve
    local points = db.profileBreakPoints

    local curve = CreateColorCurve()
    curve:AddPoint(points.pointOne.threshold, CreateColor(unpack(colors.colorOne)))
    curve:AddPoint(points.pointTwo.threshold, CreateColor(unpack(colors.colorTwo)))
    curve:AddPoint(points.pointThree.threshold, CreateColor(unpack(colors.colorThree)))
    curve:AddPoint(points.pointFour.threshold, CreateColor(unpack(colors.colorFour)))
    curve:AddPoint(points.pointFive.threshold, CreateColor(unpack(colors.colorFive)))
    curve:AddPoint(points.pointSix.threshold, CreateColor(unpack(colors.colorSix)))
    self.curves.AuraDurationColor = curve
end
