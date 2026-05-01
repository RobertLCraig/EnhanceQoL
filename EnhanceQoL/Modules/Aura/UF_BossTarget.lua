local parentAddonName = "EnhanceQoL"
local addonName, addon = ...

if _G[parentAddonName] then
	addon = _G[parentAddonName]
else
	error(parentAddonName .. " is not loaded")
end

addon.Aura = addon.Aura or {}
local UF = addon.Aura.UF or {}
addon.Aura.UF = UF
UF.BossTarget = UF.BossTarget or {}
local BossTarget = UF.BossTarget

local L = LibStub("AceLocale-3.0"):GetLocale("EnhanceQoL", true)
local After = C_Timer and C_Timer.After
local NewTicker = C_Timer and C_Timer.NewTicker
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
local issecretvalue = _G.issecretvalue

local MAX_BOSS_FRAMES = 5
local UPDATE_INTERVAL = 0.2

local DEFAULTS = {
	enabled = true,
	width = 130,
	healthHeight = 14,
	fontSize = 11,
	anchorPoint = "TOPLEFT",
	relativePoint = "TOPRIGHT",
	offsetX = 6,
	offsetY = 0,
	useClassColor = true,
}

local frames = {}
local ticker

local function getDefaultFontPath()
	if addon.functions and addon.functions.GetGlobalDefaultFontFace then
		local f = addon.functions.GetGlobalDefaultFontFace()
		if f then return f end
	end
	if addon.variables and addon.variables.defaultFont then return addon.variables.defaultFont end
	if LSM and LSM.Fetch then
		local fetched = LSM:Fetch("font", LSM.DefaultMedia and LSM.DefaultMedia.font or "Friz Quadrata TT")
		if fetched then return fetched end
	end
	return STANDARD_TEXT_FONT
end

local function getCfg()
	addon.db = addon.db or {}
	addon.db.ufFrames = addon.db.ufFrames or {}
	local cfg = addon.db.ufFrames.bosstarget
	if cfg == nil then
		cfg = {}
		addon.db.ufFrames.bosstarget = cfg
	end
	for k, v in pairs(DEFAULTS) do
		if cfg[k] == nil then cfg[k] = v end
	end
	return cfg
end
BossTarget.GetConfig = getCfg
BossTarget.GetDefaults = function() return DEFAULTS end

local function bossParent(i)
	return _G["EQOLUFBoss" .. i .. "Frame"]
end

local function isBossUFEnabled()
	local frames = addon.db and addon.db.ufFrames
	local cfg = frames and frames.boss
	return cfg and cfg.enabled == true
end

local function applyHealthColor(f, unit)
	if not unit or not UnitExists(unit) then return end
	local cfg = getCfg()
	if cfg.useClassColor and UnitIsPlayer(unit) then
		local _, class = UnitClass(unit)
		local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
		if color then
			f.health:SetStatusBarColor(color.r, color.g, color.b)
			return
		end
	end
	local r, g, b = UnitSelectionColor(unit)
	if r then
		f.health:SetStatusBarColor(r, g, b)
	else
		f.health:SetStatusBarColor(0.6, 0.6, 0.6)
	end
end

local function buildFrame(i)
	if frames[i] then return frames[i] end
	if InCombatLockdown() then return nil end
	local cfg = getCfg()
	local unit = "boss" .. i .. "target"
	local f = CreateFrame("Button", "EQOLUFBoss" .. i .. "TargetFrame", UIParent, "SecureUnitButtonTemplate,BackdropTemplate")
	f:SetSize(cfg.width, cfg.healthHeight + 4)
	f:SetAttribute("unit", unit)
	f:SetAttribute("*type1", "target")
	f:SetAttribute("*type2", "togglemenu")
	f:RegisterForClicks("AnyUp")
	f:Hide()

	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.6)
	f.bg = bg

	local health = CreateFrame("StatusBar", nil, f)
	health:SetPoint("TOPLEFT", 1, -1)
	health:SetPoint("BOTTOMRIGHT", -1, 1)
	health:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	health:SetStatusBarColor(0.6, 0.0, 0.0)
	health:SetMinMaxValues(0, 1)
	health:SetValue(0)
	f.health = health

	local nameText = health:CreateFontString(nil, "OVERLAY")
	nameText:SetFont(getDefaultFontPath(), cfg.fontSize, "OUTLINE")
	nameText:SetPoint("LEFT", 4, 0)
	nameText:SetPoint("RIGHT", -4, 0)
	nameText:SetJustifyH("LEFT")
	nameText:SetWordWrap(false)
	f.nameText = nameText

	local hpText = health:CreateFontString(nil, "OVERLAY")
	hpText:SetFont(getDefaultFontPath(), cfg.fontSize, "OUTLINE")
	hpText:SetPoint("RIGHT", -4, 0)
	hpText:SetJustifyH("RIGHT")
	f.hpText = hpText

	if _G.RegisterUnitWatch then
		pcall(_G.RegisterUnitWatch, f)
		f.EQOL_BossTargetUnitWatchRegistered = true
	end

	frames[i] = f
	return f
end

local function shortNumber(value)
	value = tonumber(value) or 0
	if value >= 1e9 then
		return ("%.1fB"):format(value / 1e9)
	elseif value >= 1e6 then
		return ("%.1fM"):format(value / 1e6)
	elseif value >= 1e3 then
		return ("%.1fk"):format(value / 1e3)
	end
	return tostring(math.floor(value + 0.5))
end

local anchorOne

local function updateOne(i)
	local f = frames[i]
	if not f or not f:IsShown() then return end
	if anchorOne then anchorOne(i) end
	local unit = "boss" .. i .. "target"
	if not UnitExists(unit) then
		f.nameText:SetText("")
		f.hpText:SetText("")
		f.health:SetMinMaxValues(0, 1)
		f.health:SetValue(0)
		return
	end
	local hp = UnitHealth(unit)
	local hpMax = UnitHealthMax(unit)
	local hpSecret = issecretvalue and issecretvalue(hp)
	local maxSecret = issecretvalue and issecretvalue(hpMax)
	if maxSecret then
		f.health:SetMinMaxValues(0, hpMax or 1)
	elseif type(hpMax) == "number" and hpMax > 0 then
		f.health:SetMinMaxValues(0, hpMax)
	else
		f.health:SetMinMaxValues(0, 1)
	end
	f.health:SetValue(hp or 0)
	applyHealthColor(f, unit)
	f.nameText:SetText(UnitName(unit) or "")
	if not hpSecret and not maxSecret and type(hp) == "number" and type(hpMax) == "number" and hpMax > 0 then
		local pct = math.floor((hp / hpMax) * 100 + 0.5)
		f.hpText:SetText(("%s  %d%%"):format(shortNumber(hp), pct))
	else
		f.hpText:SetText("")
	end
end

local function applyFrameLayout(i)
	local f = frames[i]
	if not f then return end
	local cfg = getCfg()
	f:SetSize(cfg.width, cfg.healthHeight + 4)
	if f.nameText then f.nameText:SetFont(getDefaultFontPath(), cfg.fontSize, "OUTLINE") end
	if f.hpText then f.hpText:SetFont(getDefaultFontPath(), cfg.fontSize, "OUTLINE") end
end

anchorOne = function(i)
	local f = frames[i]
	if not f then return end
	local parent = bossParent(i)
	if not parent then
		f:ClearAllPoints()
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		return
	end
	local cfg = getCfg()
	local desired = ("%s|%s|%s|%d|%d"):format(cfg.anchorPoint or "TOPLEFT", parent:GetName() or "", cfg.relativePoint or "TOPRIGHT", cfg.offsetX or 0, cfg.offsetY or 0)
	if f._anchorKey == desired then return end
	f:ClearAllPoints()
	f:SetPoint(cfg.anchorPoint, parent, cfg.relativePoint, cfg.offsetX or 0, cfg.offsetY or 0)
	f._anchorKey = desired
end

local function startTicker()
	if ticker or not NewTicker then return end
	ticker = NewTicker(UPDATE_INTERVAL, function()
		if BossTarget.UpdateAll then BossTarget.UpdateAll() end
	end)
end

local function stopTicker()
	if ticker and ticker.Cancel then ticker:Cancel() end
	ticker = nil
end

function BossTarget.UpdateAll()
	for i = 1, MAX_BOSS_FRAMES do
		updateOne(i)
	end
end

function BossTarget.RefreshAnchors()
	for i = 1, MAX_BOSS_FRAMES do
		anchorOne(i)
	end
end

function BossTarget.ApplyConfig()
	if InCombatLockdown() then
		BossTarget._pendingApply = true
		return
	end
	BossTarget._pendingApply = nil
	local cfg = getCfg()
	local active = cfg.enabled and isBossUFEnabled()
	if active then
		for i = 1, MAX_BOSS_FRAMES do
			if not frames[i] then buildFrame(i) end
			applyFrameLayout(i)
			anchorOne(i)
			local f = frames[i]
			if f and not f.EQOL_BossTargetUnitWatchRegistered and _G.RegisterUnitWatch then
				pcall(_G.RegisterUnitWatch, f)
				f.EQOL_BossTargetUnitWatchRegistered = true
			end
		end
		startTicker()
		BossTarget.UpdateAll()
	else
		stopTicker()
		for i = 1, MAX_BOSS_FRAMES do
			local f = frames[i]
			if f then
				if f.EQOL_BossTargetUnitWatchRegistered and _G.UnregisterUnitWatch then
					pcall(_G.UnregisterUnitWatch, f)
					f.EQOL_BossTargetUnitWatchRegistered = nil
				end
				f:Hide()
			end
		end
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
eventFrame:RegisterEvent("ENCOUNTER_START")
eventFrame:RegisterEvent("ENCOUNTER_END")
eventFrame:RegisterEvent("UNIT_TARGET")
eventFrame:RegisterEvent("UNIT_HEALTH")
eventFrame:RegisterEvent("UNIT_MAXHEALTH")
eventFrame:RegisterEvent("UNIT_NAME_UPDATE")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
	if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
		BossTarget.ApplyConfig()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if BossTarget._pendingApply then BossTarget.ApplyConfig() end
	elseif event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" or event == "ENCOUNTER_START" then
		BossTarget.RefreshAnchors()
		BossTarget.UpdateAll()
	elseif event == "ENCOUNTER_END" then
		BossTarget.UpdateAll()
	elseif event == "UNIT_TARGET" then
		if type(arg1) == "string" then
			local idx = arg1:match("^boss(%d+)$")
			if idx then
				idx = tonumber(idx)
				anchorOne(idx)
				updateOne(idx)
			end
		end
	elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_NAME_UPDATE" then
		if type(arg1) == "string" then
			local idx = arg1:match("^boss(%d+)target$")
			if idx then updateOne(tonumber(idx)) end
		end
	end
end)

if After then
	After(0, BossTarget.RefreshAnchors)
end
