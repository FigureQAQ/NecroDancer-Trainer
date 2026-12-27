local event = require "necro.event.Event"
local fileIO = require "system.game.FileIO"
local entities = require "system.game.Entities"
local okLogger, Logger = pcall(require, "core.Logger")
local okDebug, DebugCommands = pcall(require, "necro.debug.DebugCommands")
local okProgression, Progression = pcall(require, "necro.game.system.Progression")
local okInventory, Inventory = pcall(require, "necro.game.item.Inventory")
local okCurrency, Currency = pcall(require, "necro.game.item.Currency")
local okCharacterSwitch, CharacterSwitch = pcall(require, "necro.game.character.CharacterSwitch")
local okCurrent, Current = pcall(require, "necro.game.level.CurrentLevel")
local okSkinTemplate, SkinTemplate = pcall(require, "CharacterSkins.SkinTemplate")
local okSkinStorage, SkinStorage = pcall(require, "CharacterSkins.SkinStorage")
local okSkinNetworkSync, SkinNetworkSync = pcall(require, "CharacterSkins.SkinNetworkSync")
local okRhythm, Rhythm = pcall(require, "necro.game.character.Rhythm")
local okPerspective, Perspective = pcall(require, "necro.game.system.Perspective")
local okMarker, Marker = pcall(require, "necro.game.tile.Marker")
local okHealth, Health = pcall(require, "necro.game.character.Health")
local okDig, Dig = pcall(require, "necro.game.tile.Dig")
local okVision, Vision = pcall(require, "necro.game.vision.Vision")
local okAction, Action = pcall(require, "necro.game.system.Action")
local okFollower, Follower = pcall(require, "necro.game.character.Follower")
local okConsumable, Consumable = pcall(require, "necro.game.item.Consumable")

local CONFIG_PATHS = {
	"user_data_transient://mods/NecroDancerTrainer/config.txt",
	"user_data://mods/NecroDancerTrainer/config.txt",
	"mods/NecroDancerTrainer/config.txt",
}
local CONFIG_SIZE = 16384
local config = {
	forceBeat = false,
	indicateExit = false,
	invincible = false,
	oneHit = false,
	doubleDamage = false,
	freeShop = false,
	infiniteBombs = false,
	globalVision = false,
	minHealthValue = 0,
	digAll = false,
	unlockAll = false,
	keepCoinsOnTransition = false,
	maxHealthValue = 0,
	currentHealthValue = 0,
	coinsValue = 999999,
	coinsMultiplier = 1,
	visionRadius = 0,
	coinsRequestId = 0,
	healthRequestId = 0,
	levelRequestId = 0,
	itemRequestId = 0,
	characterRequestId = 0,
	characterSkinRequestId = 0,
	characterSkinCatalogRequestId = 0,
	levelRequest = 0,
	itemRequest = "",
	characterRequest = "",
	characterSkinRequest = "",
	characterSkinCharacter = "",
	characterSkinCatalogRequest = "",
	requestId = 0,
}

local tickCounter = 0
local lastRequestId = -1
local lastCoinsRequestId = nil
local lastHealthRequestId = nil
local lastLevelRequestId = nil
local lastItemRequestId = nil
local lastCharacterRequestId = nil
local lastCharacterSkinRequestId = nil
local lastCharacterSkinCatalogRequestId = nil
local lastConfigText = ""
local healthReported = {}
local rhythmReported = false
local rhythmUpdateUnavailableReported = false
local rhythmUpdateFailedReported = false
local pendingRhythmUpdates = {}
local lastAppliedExitDirection = nil
local exitDirectionApiReported = false
local exitDirectionRefreshFailedReported = false
local coinMultiplierOverrides = {}
local coinMultiplierMissingReported = false
local digReported = false
local unlockAllApplied = false
local pendingCoinRestore = nil
local coinRestoreDelay = 0
local coinRestoreAttempts = 0
local lastKnownCoinAmounts = nil
local unpackArgs = table.unpack or unpack
local logger = nil
if okLogger and type(Logger.createLoggerForScript) == "function" then
	logger = Logger.createLoggerForScript()
end

local function report(message)
	if logger and type(logger.info) == "function" then
		logger.info(message)
	else
		print(message)
	end
end

local function addEvent(name, id, options, handler)
	local lookupOK, group = pcall(function() return event[name] end)
	if not lookupOK or not group or type(group.add) ~= "function" then
		report(string.format("[NecroDancerTrainer] event unavailable: %s", tostring(name)))
		return false
	end
	local ok, err = pcall(group.add, id, options or {}, handler)
	if not ok then
		report(string.format("[NecroDancerTrainer] event registration failed: %s (%s)", tostring(name), tostring(err)))
	end
	return ok
end

local function numberValue(value, default)
	local number = tonumber(value)
	if number == nil or number ~= number or number == math.huge or number == -math.huge then
		return default
	end
	return number
end

local function readConfigText()
	for _, path in ipairs(CONFIG_PATHS) do
		local success, text = pcall(fileIO.readFileToString, path, CONFIG_SIZE)
		if success and type(text) == "string" and #text > 0 then
			return text, path
		end
	end
	return nil, nil
end

local function enabled(values, primary, legacy)
	if values[primary] ~= nil then
		return values[primary] == "1" or values[primary] == "true"
	end
	return legacy and (values[legacy] == "1" or values[legacy] == "true") or false
end

local function itemEntityType(itemId)
	local parts = {}
	for part in tostring(itemId):gmatch("[^_]+") do
		parts[#parts + 1] = string.upper(string.sub(part, 1, 1)) .. string.sub(part, 2)
	end
	return table.concat(parts)
end

local function readConfig()
	local text, source = readConfigText()
	if type(text) ~= "string" or text == lastConfigText then
		return
	end
	lastConfigText = text

	local values = {}
	for key, value in text:gmatch("([%w_]+)=([^\r\n]*)") do
		values[key] = value
	end

	config.forceBeat = enabled(values, "forceBeat", "skipMissedBeat")
	config.indicateExit = enabled(values, "indicateExit")
	config.invincible = enabled(values, "invincible")
	config.oneHit = enabled(values, "oneHit")
	config.doubleDamage = enabled(values, "doubleDamage")
	config.freeShop = enabled(values, "freeShop", "infiniteCoins")
	config.infiniteBombs = enabled(values, "infiniteBombs")
	config.globalVision = enabled(values, "globalVision")
	config.worldRequest = values.worldRequest or ""
	config.worldRequestId = values.worldRequestId or "0"
	config.digAll = enabled(values, "digAll")
	config.unlockAll = enabled(values, "unlockAll")
	config.keepCoinsOnTransition = enabled(values, "keepCoinsOnTransition")
	config.maxHealthValue = math.max(0, math.floor(numberValue(
		values.maxHealthValue,
		numberValue(values.healthValue, 0)
	)))
	config.maxHealthValue = math.min(config.maxHealthValue, 999)
	config.minHealthValue = math.max(0, math.min(999, math.floor(numberValue(values.minHealthValue, 0))))
	config.currentHealthValue = math.max(0, math.floor(numberValue(values.currentHealthValue, 0)))
	config.coinsValue = math.max(0, math.floor(numberValue(values.coinsValue, 999999)))
	config.coinsMultiplier = math.max(1, math.min(100, numberValue(
		values.coinsMultiplier,
		numberValue(values.speed, 1)
	)))
	config.visionRadius = math.max(0, math.min(20, math.floor(numberValue(
		values.visionRadius,
		numberValue(values.visionMultiplier, numberValue(values.vision, 0))
	))))
	config.coinsRequestId = math.max(0, math.floor(numberValue(values.coinsRequestId, 0)))
	config.healthRequestId = math.max(0, math.floor(numberValue(values.healthRequestId, 0)))
	config.levelRequestId = math.max(0, math.floor(numberValue(
		values.levelRequestId, values.requestId and numberValue(values.requestId, 0) or 0
	)))
	config.itemRequestId = math.max(0, math.floor(numberValue(
		values.itemRequestId, values.requestId and numberValue(values.requestId, 0) or 0
	)))
	config.characterRequestId = math.max(0, math.floor(numberValue(
		values.characterRequestId, values.requestId and numberValue(values.requestId, 0) or 0
	)))
	config.characterSkinRequestId = math.max(0, math.floor(numberValue(
		values.characterSkinRequestId, 0
	)))
	config.characterSkinCatalogRequestId = math.max(0, math.floor(numberValue(
		values.characterSkinCatalogRequestId, 0
	)))
	config.levelRequest = math.max(0, math.floor(numberValue(values.levelRequest, 0)))
	config.itemRequest = values.itemRequest or ""
	config.characterRequest = values.characterRequest or ""
	config.characterSkinRequest = values.characterSkinRequest or ""
	config.characterSkinCharacter = values.characterSkinCharacter or ""
	config.characterSkinCatalogRequest = values.characterSkinCatalogRequest or ""
	config.requestId = math.max(0, math.floor(numberValue(values.requestId, 0)))

	report(string.format(
		"[NecroDancerTrainer] config applied from %s (forceBeat=%s indicateExit=%s invincible=%s oneHit=%s doubleDamage=%s freeShop=%s infiniteBombs=%s digAll=%s unlockAll=%s keepCoins=%s maxHealth=%s currentHealth=%s coinsValue=%s coinsMultiplier=%s visionRadius=%s)",
		source or "unknown",
		tostring(config.forceBeat),
		tostring(config.indicateExit),
		tostring(config.invincible),
		tostring(config.oneHit),
		tostring(config.doubleDamage),
		tostring(config.freeShop),
		tostring(config.infiniteBombs),
		tostring(config.digAll),
		tostring(config.unlockAll),
		tostring(config.keepCoinsOnTransition),
		tostring(config.maxHealthValue),
		tostring(config.currentHealthValue),
		tostring(config.coinsValue),
		tostring(config.coinsMultiplier),
		tostring(config.visionRadius)
	))
end

readConfig()
lastCoinsRequestId = config.coinsRequestId
lastHealthRequestId = config.healthRequestId
local lastWorldRequestId = config.worldRequestId
lastLevelRequestId = config.levelRequestId
lastItemRequestId = config.itemRequestId
lastCharacterRequestId = config.characterRequestId
lastCharacterSkinRequestId = config.characterSkinRequestId
lastCharacterSkinCatalogRequestId = config.characterSkinCatalogRequestId - 1
report("[NecroDancerTrainer] script initialized")

local function isPlayer(entity)
	return entity and entity.playableCharacter
end

local function isLivingEnemy(entity)
	return entity and entity.health and not isPlayer(entity)
end

local function players()
	return entities.entitiesWithComponents {"playableCharacter"}
end

local function callDebug(name, ...)
	if not okDebug then
		return false
	end
	local lookupOK, command = pcall(function()
		return DebugCommands[name]
	end)
	if not lookupOK or type(command) ~= "function" then
		return false
	end
	local args = {...}
	local ok, result = pcall(function()
		return command(unpackArgs(args))
	end)
	return ok and result ~= false
end

local function setExisting(target, fieldName, value)
	if not target then
		return false
	end
	local readOK, current = pcall(function()
		return target[fieldName]
	end)
	if not readOK or current == nil then
		return false
	end
	local writeOK = pcall(function()
		target[fieldName] = value
	end)
	if not writeOK then
		return false
	end
	local verifyOK, appliedValue = pcall(function()
		return target[fieldName]
	end)
	return verifyOK and appliedValue == value
end

local function component(entity, name)
	if not entity then
		return nil
	end
	local ok, value = pcall(function()
		return entity[name]
	end)
	if ok then
		return value
	end
	return nil
end

local function field(target, name)
	if not target then
		return nil
	end
	local ok, value = pcall(function()
		return target[name]
	end)
	if ok then
		return value
	end
	return nil
end

local function cursedHealthUnits(entity)
	local cursed = component(entity, "cursedHealth")
	local value = field(cursed, "health")
	return type(value) == "number" and value or 0
end

-- Health.getHearts also builds world bars and other previews. Only replace
-- the list requested by the current player's native HUD healthBar pass.
do
	local okHUD, HUD = pcall(require, "necro.render.hud.HUD")
	local renderingPlayer
	local renderErrorReported = false

	local function hearts(units)
		return tostring(math.floor(units / 2)) .. (units % 2 == 0 and "" or ".5")
	end

	local function drawCounter(player)
		local maximum = Health.getMaxHealth(player)
		if maximum <= 20 then return false end
		local current = Health.getCurrentHealth(player)
		if field(component(player, "killable"), "dead") then current = 0 end
		-- Slot mirroring is a numeric 0/1 flag (both are truthy in Lua).
		local mirrored = HUD.getActiveLayout().isSlotMirrored("health") == 1
		-- Five native heart slots per row. Reserve one for the icon.
		HUD.drawText {
			element = "health", slot = {mirrored and 5 or 2, 1},
			rect = {0, 0, 4.2, 1}, alignX = 0.5, alignY = 0.5,
			text = hearts(math.max(0, current)) .. " / " .. hearts(maximum),
		}
		HUD.drawSprite {
			element = "health", slot = {1, 1}, rect = {0, 0, 1, 1},
			image = current > 0 and "ext/gui/heart.png" or "ext/gui/heart_empty.png",
		}
		return true
	end

	if okHUD and okHealth then
		addEvent("renderPlayerHUD", "trainerBeginHealthHUD", {
			order = "healthBar", sequence = -1000, filter = "healthBarHUD",
		}, function(player)
			renderingPlayer = player
		end)
		addEvent("objectGetHealthBar", "trainerCompactHealthHUD", {
			order = "stash", sequence = 1000, filter = "playableCharacter",
		}, function(ev)
			if not renderingPlayer or ev.entity.id ~= renderingPlayer.id then return end
			renderingPlayer = nil
			local ok, drawn = pcall(drawCounter, ev.entity)
			if ok and drawn then
				ev.hearts = {}
			elseif not ok and not renderErrorReported then
				report("[NecroDancerTrainer] numeric health HUD unavailable: " .. tostring(drawn))
				renderErrorReported = true
			end
		end)
		addEvent("renderPlayerHUD", "trainerEndHealthHUD", {
			order = "healthBar", sequence = 1000, filter = "healthBarHUD",
		}, function()
			renderingPlayer = nil
		end)
	end
end

local function enforceConfiguredMaxHealth(entity)
	if not isPlayer(entity) or config.maxHealthValue <= 0 then return end
	local health = component(entity, "health")
	local currentMax = field(health, "maxHealth")
	if type(currentMax) ~= "number" then return end
	local cap = config.maxHealthValue * 2
	local cursed = cursedHealthUnits(entity)
	if cursed > cap then
		setExisting(component(entity, "cursedHealth"), "health", cap)
		cursed = cursedHealthUnits(entity)
	end
	local red = math.max(0, cap - cursed)
	if currentMax ~= red then setExisting(health, "maxHealth", red) end
	if (field(health, "health") or 0) > red then setExisting(health, "health", red) end
end

local function applyMaxHealth()
	if config.maxHealthValue <= 0 then
		return
	end
	local targetHealth = config.maxHealthValue * 2 -- One full heart is two health units.
	for entity in players() do
		local health = component(entity, "health")
		local cursed = cursedHealthUnits(entity)
		local targetRedHealth = math.max(0, targetHealth - cursed)
		local currentMax = field(health, "maxHealth")
		local healthLimit = component(entity, "healthLimit")
		if okHealth and type(Health.increaseMaxHealth) == "function"
			and type(currentMax) == "number" and currentMax < targetRedHealth then
			local amount = targetRedHealth - currentMax
			local success, err = pcall(Health.increaseMaxHealth, entity, amount)
			if not success then
				report(string.format(
					"[NecroDancerTrainer] native heart-container health increase failed amount=%d error=%s",
					amount, tostring(err)
				))
			end
		end
		enforceConfiguredMaxHealth(entity)
		local effectiveRedMax = field(health, "maxHealth")
		cursed = cursedHealthUnits(entity)
		local effectiveMax = type(effectiveRedMax) == "number" and effectiveRedMax + cursed or nil
		local healthKey = field(entity, "id") or entity
		local healthState = table.concat({
			tostring(config.maxHealthValue), tostring(currentMax), tostring(effectiveMax),
			tostring(cursed), tostring(field(healthLimit, "limit")),
		}, ":")
		if healthReported[healthKey] ~= healthState then
			report(string.format(
				"[NecroDancerTrainer] maximum hearts requested=%d targetHealth=%d previousRed=%s effective=%s cursed=%s healthLimit=%s",
				config.maxHealthValue,
				targetHealth,
				tostring(currentMax),
				tostring(effectiveMax),
				tostring(cursed),
				tostring(field(healthLimit, "limit"))
			))
			healthReported[healthKey] = healthState
		end
	end
end

-- Limit incoming damage before the game subtracts either kind of health.
-- Never resurrect dead players or turn a minimum into extra containers.
local function limitPlayerDamage(ev)
	if config.minHealthValue == 0 or not isPlayer(ev.entity) then return end
	local health = field(component(ev.entity, "health"), "health")
	if type(health) ~= "number" then return end
	local available = math.max(0, health + cursedHealthUnits(ev.entity) - config.minHealthValue * 2)
	if type(ev.damage) == "number" then ev.damage = math.min(ev.damage, available) end
	if type(ev.remainingDamage) == "number" then
		ev.remainingDamage = math.min(ev.remainingDamage, available)
	end
end

for _, name in ipairs({"objectTakeDamage", "objectEarthquake"}) do
	addEvent(name, "trainerMinimumLife", {order = "health", sequence = -900}, limitPlayerDamage)
end

local function applyMinimumHealth()
	if config.minHealthValue <= 0 then return end
	for player in players() do
		local health = component(player, "health")
		local red = field(health, "health")
		local maximum = field(health, "maxHealth")
		if type(red) == "number" and type(maximum) == "number"
			and not field(component(player, "killable"), "dead") then
			local floor = math.min(maximum, config.minHealthValue * 2 - cursedHealthUnits(player))
			if red < floor then setExisting(health, "health", floor) end
		end
	end
end

local function applyCurrentHealth()
	if config.healthRequestId == lastHealthRequestId or config.currentHealthValue <= 0 then
		return
	end
	local targetHealth = math.max(config.currentHealthValue, config.minHealthValue) * 2
	local applied = false
	for entity in players() do
		local health = component(entity, "health")
		local cursed = component(entity, "cursedHealth")
		local currentRed = field(health, "health")
		local currentCursed = cursedHealthUnits(entity)
		local maximum = field(health, "maxHealth")
		if okHealth and type(Health.getMaxHealth) == "function" then
			local ok, value = pcall(Health.getMaxHealth, entity)
			if ok and type(value) == "number" then maximum = value end
		elseif type(maximum) == "number" then
			maximum = maximum + currentCursed
		end
		if type(currentRed) == "number" and type(maximum) == "number" then
			local effectiveTarget = math.min(targetHealth, maximum)
			local desiredCursed = math.min(currentCursed, effectiveTarget)
			local desiredRed = effectiveTarget - desiredCursed
			local changed = currentRed == desiredRed and currentCursed == desiredCursed
			if currentCursed ~= desiredCursed then
				changed = setExisting(cursed, "health", desiredCursed) or changed
			end
			if currentRed ~= desiredRed then
				local delta = desiredRed - currentRed
				if delta > 0 and okHealth and type(Health.heal) == "function" then
					local healed, result = pcall(Health.heal, {
						entity = entity,
						health = delta,
						invincibility = 0,
						silent = true,
						noParticles = true,
					})
					changed = (healed and result ~= nil) or changed
				else
					changed = setExisting(health, "health", desiredRed) or changed
				end
			end
			if changed then
				applied = true
				local currentTotal = desiredRed + desiredCursed
				if okHealth and type(Health.getCurrentHealth) == "function" then
					local ok, value = pcall(Health.getCurrentHealth, entity)
					if ok and type(value) == "number" then currentTotal = value end
				end
				report(string.format(
					"[NecroDancerTrainer] current hearts requested=%d targetHealth=%d effective=%s max=%s cursed=%s",
					config.currentHealthValue, targetHealth,
					tostring(currentTotal), tostring(maximum), tostring(currentCursed)
				))
			end
		end
	end
	if applied then
		lastHealthRequestId = config.healthRequestId
	end
end

addEvent("objectHeal", "trainerHealthLimitOverride", {
	order = "maxHealth",
	sequence = -1000,
}, function(ev)
	if config.maxHealthValue > 0 and isPlayer(ev.entity) then
		ev.limitOverride = config.maxHealthValue * 2
	end
end)

addEvent("objectHeal", "trainerHealthAfterLimit", {
	order = "limit",
	sequence = 1000,
}, function(ev)
	enforceConfiguredMaxHealth(ev.entity)
end)

addEvent("objectSpawn", "trainerHealthOnSpawn", {
	order = "healthBonus",
	sequence = 1000,
}, function(ev)
	enforceConfiguredMaxHealth(ev.entity)
end)

local visionReported = {}
local visionOverrides = {}
local lastQueuedVisionRadius = nil
local visionComponentReported = false
local visionTorchGrantAttempted = {}
local function restoreVisionSource(sourceSaved)
	local radial = component(sourceSaved.entity, "visionRadial")
	if not radial then
		return true
	end
	local restored = true
	if field(radial, "radius") ~= sourceSaved.radius then
		restored = setExisting(radial, "radius", sourceSaved.radius) and restored
	end
	if sourceSaved.active ~= nil and field(radial, "active") ~= sourceSaved.active then
		restored = setExisting(radial, "active", sourceSaved.active) and restored
	end
	return restored
end

local function playerVisionSources(entity)
	local sources = {}
	local seen = {}
	local function add(source)
		if type(source) == "number" and type(entities.getEntityByID) == "function" then
			local ok, resolved = pcall(entities.getEntityByID, source)
			if ok then source = resolved end
		end
		if source and component(source, "visionRadial") then
			local key = field(source, "id") or source
			if not seen[key] then
				seen[key] = true
				sources[#sources + 1] = source
			end
		end
	end
	add(entity)
	if okInventory and type(Inventory.getItemInSlot) == "function" then
		local ok, item = pcall(Inventory.getItemInSlot, entity, "torch", 1)
		if ok then add(item) end
	end
	return sources
end

local function equipVisionTorchIfEmpty(entity)
	if not okInventory or type(Inventory.getItemInSlot) ~= "function"
		or type(Inventory.grant) ~= "function" then
		return false
	end
	local ok, item = pcall(Inventory.getItemInSlot, entity, "torch", 1)
	if not ok or (item ~= nil and item ~= false and item ~= 0) then
		return false
	end
	local torchType = itemEntityType("torch_3")
	local success, result = pcall(Inventory.grant, torchType, entity)
	if success and result ~= nil and result ~= false then
		local key = field(entity, "id") or entity
		visionTorchGrantAttempted[key] = true
		report(string.format(
			"[NecroDancerTrainer] equipped torch_3 entityType=%s because the player had no torch vision source",
			torchType
		))
		return true
	end
	return false
end

local function applyVisionRadius()
	local changed = false
	local seen = {}
	local radiusChanged = lastQueuedVisionRadius ~= config.visionRadius
	for entity in players() do
		local key = field(entity, "id") or entity
		seen[key] = true
		local saved = visionOverrides[key]
		local sources = playerVisionSources(entity)
		local entityChanged = false
		if config.visionRadius <= 0 then
			visionTorchGrantAttempted[key] = nil
		end
		if config.visionRadius > 0 and #sources == 0 and not visionTorchGrantAttempted[key] then
			if equipVisionTorchIfEmpty(entity) then
				sources = playerVisionSources(entity)
			end
		end
		if config.visionRadius > 0 then
			if not saved then
				saved = {sources = {}}
				visionOverrides[key] = saved
			end
			local activeSources = {}
			for _, source in ipairs(sources) do
				local sourceKey = field(source, "id") or source
				activeSources[sourceKey] = true
				local radial = component(source, "visionRadial")
				local original = field(radial, "radius")
				local sourceSaved = saved.sources[sourceKey]
				if not sourceSaved and type(original) == "number" then
					sourceSaved = {
						entity = source,
						radius = original,
						unitsPerTile = original >= 256 and 256 or 1,
						active = field(radial, "active"),
					}
					saved.sources[sourceKey] = sourceSaved
				end
				if sourceSaved then
					local target = math.max(sourceSaved.radius, config.visionRadius * sourceSaved.unitsPerTile)
					if field(radial, "radius") ~= target then
						local applied = setExisting(radial, "radius", target)
						entityChanged = applied or entityChanged
					end
					if field(radial, "active") == false then
						local activated = setExisting(radial, "active", true)
						entityChanged = activated or entityChanged
					end
				end
			end
			for sourceKey, sourceSaved in pairs(saved.sources) do
				if not activeSources[sourceKey] then
					local radial = component(sourceSaved.entity, "visionRadial")
					if not radial or (field(radial, "radius") == sourceSaved.radius
						and (sourceSaved.active == nil or field(radial, "active") == sourceSaved.active)) then
						saved.sources[sourceKey] = nil
					else
						local restored = restoreVisionSource(sourceSaved)
						entityChanged = restored or entityChanged
						if restored then saved.sources[sourceKey] = nil end
					end
				end
			end
		elseif saved then
			for sourceKey, sourceSaved in pairs(saved.sources) do
				local radial = component(sourceSaved.entity, "visionRadial")
				if not radial or (field(radial, "radius") == sourceSaved.radius
					and (sourceSaved.active == nil or field(radial, "active") == sourceSaved.active)) then
					saved.sources[sourceKey] = nil
				else
					local restored = restoreVisionSource(sourceSaved)
					entityChanged = restored or entityChanged
					if restored then saved.sources[sourceKey] = nil end
				end
			end
			if next(saved.sources) == nil then
				visionOverrides[key] = nil
			end
		end
		if saved and next(saved.sources) == nil then
			visionOverrides[key] = nil
		end
		if entityChanged then
			changed = true
			if okPerspective and type(Perspective.update) == "function" then
				pcall(Perspective.update, entity)
			end
		end
		local radiusState = {}
		for _, source in ipairs(sources) do
			local radial = component(source, "visionRadial")
			radiusState[#radiusState + 1] = table.concat({
				tostring(field(source, "id")), tostring(field(radial, "radius")),
			}, ":")
		end
		local currentState = table.concat({
			tostring(config.visionRadius), table.concat(radiusState, ";"),
		}, ":")
		if visionReported[key] ~= currentState then
			if config.visionRadius > 0 and #sources > 0 then
				report(string.format(
					"[NecroDancerTrainer] native torch vision radius requested=%d tiles (torch scale applied) sources=%s",
					config.visionRadius, table.concat(radiusState, ";")
				))
			elseif config.visionRadius > 0 and not visionComponentReported then
				report("[NecroDancerTrainer] no visionRadial component found on player or equipped torch")
				visionComponentReported = true
			end
			visionReported[key] = currentState
		end
	end
	for key in pairs(visionOverrides) do
		if not seen[key] then visionOverrides[key] = nil end
	end
	if okVision and type(Vision.queueFieldOfViewUpdate) == "function"
		and (changed or radiusChanged) then
		local queued = pcall(Vision.queueFieldOfViewUpdate)
		if queued then lastQueuedVisionRadius = config.visionRadius end
	end
end

local function applyCoinMultiplier()
	local seen = {}
	for entity in players() do
		local key = field(entity, "id") or entity
		seen[key] = true
		local multiplier = component(entity, "coinMultiplier")
		local current = field(multiplier, "multiplier")
		local original = coinMultiplierOverrides[key]
		if config.coinsMultiplier > 1 and type(current) == "number" then
			if original == nil then
				original = current
				coinMultiplierOverrides[key] = original
			end
			if current ~= config.coinsMultiplier then
				local applied = setExisting(multiplier, "multiplier", config.coinsMultiplier)
				local effective = field(multiplier, "multiplier")
				if applied and tickCounter % 60 == 0 then
					report(string.format(
						"[NecroDancerTrainer] kill coin multiplier requested=%s previous=%s effective=%s",
						tostring(config.coinsMultiplier), tostring(current), tostring(effective)
					))
				end
			end
		elseif original ~= nil then
			if type(current) == "number" and current ~= original then
				setExisting(multiplier, "multiplier", original)
			end
			if field(multiplier, "multiplier") == original then
				report(string.format(
					"[NecroDancerTrainer] kill coin multiplier restored native value=%s",
					tostring(original)
				))
				coinMultiplierOverrides[key] = nil
			end
		elseif config.coinsMultiplier > 1 and not coinMultiplierMissingReported then
			report("[NecroDancerTrainer] player has no mutable coinMultiplier.multiplier component")
			coinMultiplierMissingReported = true
		end
	end
	for key in pairs(coinMultiplierOverrides) do
		if not seen[key] then coinMultiplierOverrides[key] = nil end
	end
end

local function playerKey(entity, fallback)
	local controllable = component(entity, "controllable")
	local id = controllable and controllable.playerID
	if type(id) == "number" or type(id) == "string" then
		return tostring(id)
	end
	if type(entity) == "table" and entity.id ~= nil then
		return tostring(entity.id)
	end
	return tostring(fallback)
end

local function snapshotCoins()
	if not config.keepCoinsOnTransition or not okCurrency
		or type(Currency.get) ~= "function" or not Currency.Type then
		return nil
	end
	local amounts = {}
	local count = 0
	for entity in players() do
		local success, amount = pcall(Currency.get, entity, Currency.Type.GOLD)
		if success and type(amount) == "number" then
			count = count + 1
			amounts[playerKey(entity, count)] = amount
		end
	end
	return count > 0 and amounts or nil
end

local function captureTransitionCoins()
	pendingCoinRestore = snapshotCoins() or lastKnownCoinAmounts
	coinRestoreDelay = pendingCoinRestore and 2 or 0
	coinRestoreAttempts = 0
end

local function restoreTransitionCoins()
	if not config.keepCoinsOnTransition or not pendingCoinRestore
		or not okCurrency or type(Currency.set) ~= "function" or not Currency.Type then
		pendingCoinRestore = nil
		coinRestoreDelay = 0
		coinRestoreAttempts = 0
		return
	end
	coinRestoreAttempts = coinRestoreAttempts + 1
	local restored = 0
	local count = 0
	for entity in players() do
		count = count + 1
		local key = playerKey(entity, count)
		local amount = pendingCoinRestore[key]
		if amount ~= nil then
			local ok, result = pcall(Currency.set, entity, Currency.Type.GOLD, amount)
			if ok and result ~= false then
				restored = restored + 1
				pendingCoinRestore[key] = nil
			end
		end
	end
	if restored == 0 then
		if coinRestoreAttempts < 15 then
			coinRestoreDelay = 1
		else
			pendingCoinRestore = nil
			coinRestoreDelay = 0
			coinRestoreAttempts = 0
		end
		return
	end
	local remaining = next(pendingCoinRestore) ~= nil
	if remaining and coinRestoreAttempts < 15 then
		coinRestoreDelay = 1
	else
		pendingCoinRestore = nil
		coinRestoreDelay = 0
		coinRestoreAttempts = 0
	end
end

local function applyCoinsValue()
	if config.coinsRequestId == lastCoinsRequestId then
		return
	end
	local applied = false
	if okCurrency and type(Currency.set) == "function" and Currency.Type then
		for entity in players() do
			local ok, result = pcall(Currency.set, entity, Currency.Type.GOLD, config.coinsValue)
			if ok and result ~= false then
				applied = true
			end
		end
	end
	if applied then
		lastCoinsRequestId = config.coinsRequestId
	end
end


local characterNames = {
	"Cadence", "Aria", "Melody", "Dorian", "Eli", "Monk", "Coda", "Bolt",
	"Bard", "Nocturna", "Diamond", "Mary", "Tempo", "Dove", "Reaper",
	"Chaunter", "Klarinetta", "Suzu", "Kento", "Beastmaster", "Merlin",
	"Goldman_Goldman", "Coldsteel_Coldsteel",
}

local function unlockOne(unlockType, name)
	if not okProgression or type(Progression.setUnlocked) ~= "function" or unlockType == nil then
		return false
	end
	return pcall(Progression.setUnlocked, unlockType, name, true)
end

local function applyUnlockAll()
	if not config.unlockAll then
		unlockAllApplied = false
		return
	end
	if unlockAllApplied then
		return
	end
	local applied = false
	if okProgression and Progression.UnlockType then
		local types = Progression.UnlockType
		local function unlockKnownNames(unlockType)
			if type(Progression.getAllUnlocks) ~= "function" or unlockType == nil then
				return
			end
			local ok, all = pcall(Progression.getAllUnlocks, unlockType)
			if not ok or type(all) ~= "table" then
				return
			end
			for key, value in pairs(all) do
				local name = nil
				if type(key) == "string" then
					name = key
				elseif type(value) == "string" then
					name = value
				end
				if name and name ~= "" then
					applied = unlockOne(unlockType, name) or applied
				end
			end
		end

		for depth = 2, 4 do
			local depthOK, depthType = pcall(Progression.getDepthUnlockType, depth)
			if depthOK and depthType ~= nil then
				for _, name in ipairs(characterNames) do
					applied = unlockOne(depthType, name) or applied
				end
				unlockKnownNames(depthType)
			end
		end
		if types.PLAYABLE_CHARACTER ~= nil then
			for _, name in ipairs(characterNames) do
				applied = unlockOne(types.PLAYABLE_CHARACTER, name) or applied
			end
			unlockKnownNames(types.PLAYABLE_CHARACTER)
		end
		for _, key in ipairs({"LOBBY_NPC", "EXTRA_MODE"}) do
			if types[key] ~= nil then
				unlockKnownNames(types[key])
			end
		end
		if types.EXTRA_MODE ~= nil then
			for _, name in ipairs({"ZONE_2", "ZONE_3", "ZONE_4", "HARDMODE", "AMPLIFIED"}) do
				applied = unlockOne(types.EXTRA_MODE, name) or applied
			end
		end
	end
	if applied and okProgression and type(Progression.persist) == "function" then
		pcall(Progression.persist)
	end
	unlockAllApplied = true
end

local okLevels, Levels = pcall(require, "necro.client.GameSession")
local okSequence, Sequence = pcall(require, "necro.game.level.LevelSequence")
local pendingLevel, pendingCharacter
local pendingHealth = {}
local function snapshotPlayerHealth(entity)
    local health = component(entity, "health")
    local cursed = component(entity, "cursedHealth")
    return {
        health = field(health, "health"), maxHealth = field(health, "maxHealth"),
        cursed = field(cursed, "health") or 0,
    }
end
local function restorePlayerHealth(entity, saved)
    if not saved then return end
    local health = component(entity, "health")
    local cursed = component(entity, "cursedHealth")
    if saved.maxHealth and field(health, "maxHealth") and field(health, "maxHealth") < saved.maxHealth then
        setExisting(health, "maxHealth", saved.maxHealth)
    end
    if saved.cursed and cursed then setExisting(cursed, "health", saved.cursed) end
    local maximum = field(health, "maxHealth") or saved.maxHealth
    if saved.health and maximum then setExisting(health, "health", math.min(saved.health, maximum)) end
end
local function currentLevelValue(name)
    local fn = okCurrent and field(Current, name)
    if type(fn) == "function" then
        local ok, value = pcall(fn)
        if ok then return value end
    end
end

-- Keep the old config key so existing switch settings survive the upgrade.
local function isPlayerConsumable(ev, consuming)
	if not config.infiniteBombs or not isPlayer(ev.holder) then return false end
	local item = ev.item
	if component(item, "itemConsumeOnPickup") then return false end
	local slot = field(component(item, "itemSlot"), "name")
	return slot == "bomb" or (consuming and slot == "action") or component(item, "activeItemConsumable")
		or component(item, "itemSpawnFollower") or component(item, "itemConsumeOnIncomingDamage")
end

addEvent("itemConsume", "trainerInfiniteConsumables", {
	order = "stack", sequence = -1000, filter = "item",
}, function(ev)
	if isPlayerConsumable(ev, true) then
		ev.amount = 0
		ev.last = false
	end
end)

addEvent("inventoryHUDRenderSlot", "trainerInfiniteConsumableLabel", {
	order = "stackQuantity", sequence = -1000, filter = "item",
}, function(ev)
	if not isPlayerConsumable(ev) or not okInventory then return end
	local label = component(ev.item, "itemStackQuantityLabelHUD")
	local text = Inventory.formatQuantity(Inventory.INFINITY)
	ev.labels[#ev.labels + 1] = {
		text = text, quantity = true, alignX = 1, alignY = 1,
		offsetX = 0, offsetY = field(label, "offsetY") or 0,
	}
	ev.showQuantity = false
end)

local emptyBombSlots = {}
local function supplyMissingBombs()
	if not okInventory or currentLevelValue("isLoading") then return end
	for player in players() do
		if component(player, "inventory") and component(player, "controllable")
			and not field(component(player, "killable"), "dead") then
			local id = player.id
			local ok, item = pcall(Inventory.getItemInSlot, player, "bomb", 1)
			if not config.infiniteBombs then
				emptyBombSlots[id] = nil
				local stack = ok and component(item, "itemStack")
				local count = field(stack, "quantity")
				if type(count) == "number" and count >= Inventory.INFINITY then
					local changed = setExisting(stack, "quantity", 1)
					report("[NecroDancerTrainer] finite bomb reset item=" .. tostring(field(item,"name"))
						.. " player=" .. tostring(player.name) .. " success=" .. tostring(changed))
				end
			elseif ok and item then
				emptyBombSlots[id] = nil
			elseif ok and not emptyBombSlots[id] then
				-- Do not keep spawning items if this character cannot equip bombs.
				emptyBombSlots[id] = true
				local granted, result = pcall(Inventory.grant, "Bomb", player)
				if not granted or not result then
					report("[NecroDancerTrainer] could not supply bomb: " .. tostring(result))
				end
			end
		end
	end
end

-- A map command is an edge-triggered action, never replayed on mod load.
local okObject, Object = pcall(require, "necro.game.object.Object")
local okMap, Map = pcall(require, "necro.game.object.Map")
local okTile, Tile = pcall(require, "necro.game.tile.Tile")
local okSingle, SinglePlayer = pcall(require, "necro.client.SinglePlayer")
local function nameSet(names)
	local result = {}
	for name in names:gmatch("%S+") do result[name] = true end
	return result
end
local placeable = {
	boss = {
		NextBoss="NEXT", Deathmetal="DEATH_METAL", KingConga="KING_CONGA", Coralriff="CORAL_RIFF",
		Fortissimole="FORTISSIMOLE", King="DEEP_BLUES", DeadRinger="DEAD_RINGER",
		Necrodancer="NECRODANCER", Conductor="CONDUCTOR", Frankensteinway="FRANKENSTEINWAY",
		Necrodancer2="NECRODANCER_2", GoldenLute="GOLDEN_LUTE",
	},
	enemy = nameSet([[
		Slime Slime2 Slime3 Slime4 Slime5 Slime6 Bat Bat2
		Bat3 Bat4 Skeleton Skeleton2 Skeleton3 Zombie Ghost Wraith
		Monkey Monkey2 Monkey3 Monkey4 Armadillo Armadillo2 Armadillo3 Armoredskeleton
		Armoredskeleton2 Armoredskeleton3 Mole Mushroom Mushroom2 MushroomExploding MushroomLight Golem
		Golem2 Golem3 Tarmonster Wight Skeletonmage Skeletonmage2 Skeletonmage3 Clone
		Fireelemental Iceelemental Beetle Beetle2 Goblin Goblin2 Hellhound Shovemonster
		Shovemonster2 Yeti Ghast Skeletonknight Skeletonknight2 Skeletonknight3 Blademaster Blademaster2
		Lich Lich2 Lich3 Harpy Ghoul Mommy Mummy Ogre
		Pixie Spider GoblinBomber SleepingGoblin Warlock Warlock2 Wraith2 ZombieElectric
		ElectricMage ElectricMage2 ElectricMage3 Gorgon Gorgon2 Devil Devil2 Metrognome
		Metrognome2 Orc Orc2 Skull Skull2 Skull3 Evileye Evileye2
		WaterBall BatMiniboss BatMiniboss2 Dragon Dragon2 Dragon3 Dragon4 Minotaur
		Minotaur2 Banshee Banshee2 Nightmare Nightmare2
	]]),
	wall = nameSet([[
		DirtWall StoneWall CatacombWall ShopWall DarkShopWall ShopWallCracked DirtWallWithDiamonds UnbreakableWall
	]]),
}

local function vacantFloor(x, y)
	if not Tile.isInBounds(x, y) or not Tile.exists(x, y) or Tile.isSolid(x, y) then return false end
	local info = Tile.getInfo(x, y)
	-- Tile.type is the category ("floor"); name is the tileset key.
	if not info or not (info.isFloor or info.type == "floor") then return false end
	if info.name ~= "Floor" and info.name ~= "Grass1" and info.name ~= "Grass2"
		and info.name ~= "Grass3" then return false end
	-- Map.get returns the first entity ID, or nil for a free square.
	return Map.get(x, y) == nil
end

local function placementPosition(px, py, dx, dy, distance)
	if dx ~= 0 or dy ~= 0 then
		local x, y = px + dx * distance, py + dy * distance
		if vacantFloor(x, y) then return x, y end
		return
	end
	-- Auto tries the selected distance first, then closer squares.
	for r = distance, 1, -1 do
		for _, delta in ipairs({{0,-r},{r,0},{0,r},{-r,0}}) do
			local x, y = px + delta[1], py + delta[2]
			if vacantFloor(x, y) then return x, y end
		end
		for i = -r, r do
			for _, delta in ipairs({{i,-r},{i,r},{-r,i},{r,i}}) do
				local x, y = px + delta[1], py + delta[2]
				if vacantFloor(x, y) then return x, y end
			end
		end
	end
end

local okBoss, Boss = pcall(require, "necro.game.level.Boss")
local okBossLevel, BossLevel = pcall(require, "necro.game.data.level.BossLevel")
local bossTrip
local function finishBossTrip(code)
	local trip = bossTrip
	if not trip then return end
	bossTrip = nil
	if trip.entry and trip.entry.boss == trip.id then
		trip.entry.boss, trip.entry.type = trip.oldBoss, trip.oldType
	end
	report("[NecroDancerTrainer] worldResult=" .. trip.request .. ":" .. code .. ":" .. trip.target .. ":" .. trip.id)
end

local function travelToBoss(name)
	if not okBoss or not okSequence or not okLevels then return "api" end
	if bossTrip or (Levels.hasPendingTransition and Levels.hasPendingTransition()) then return "busy" end
	local nextOnly = name == "NextBoss"
	local wanted = not nextOnly and Boss.Type[placeable.boss[name]]
	if not nextOnly and not wanted then return "unavailable" end
	local current = currentLevelValue("getNumber")
	if not current then return "level" end
	if not nextOnly and currentLevelValue("getBossType") == wanted then return "already" end
	local target, previous, upcoming, last
	for i = 1, Sequence.getLength() do
		local entry = Sequence.get(i)
		local id = entry and entry.boss
		if id and id ~= 0 then
			if i > current then upcoming = upcoming or i else last = i end
			if nextOnly or id == wanted then
				if i > current then target = i; break end
				if not nextOnly then previous = i end
			end
		end
	end
	if nextOnly and not target then return "absent" end
	target = target or previous or upcoming or last
	if not target then
		if not okBossLevel or not currentLevelValue("isProcedural") then return "absent" end
		target = math.min(current + 1, Sequence.getLength())
	end
	local entry = Sequence.get(target)
	if not entry then return "absent" end
	local id = wanted or entry.boss
	local trip = {target=target, id=id, request=config.worldRequestId, deadline=tickCounter+900}
	-- GameSession reads this entry asynchronously. Restore it after the transition.
	if entry.boss ~= id then
		if not okBossLevel or not BossLevel.GENERATOR_TYPE then return "api" end
		trip.entry, trip.oldBoss, trip.oldType = entry, entry.boss, entry.type
		entry.type, entry.boss = BossLevel.GENERATOR_TYPE, id
	end
	bossTrip = trip
	local ok, accepted = pcall(Levels.goToLevel, target)
	if not ok or not accepted then
		finishBossTrip("failed")
		return "failed"
	end
	return "travel", target, id
end

local function runWorldRequest()
	local kind, name, dx, dy, distance = config.worldRequest:match("^(%a+):(%w+):(%-?%d):(%-?%d):([1-8])$")
	dx, dy, distance = tonumber(dx), tonumber(dy), tonumber(distance)
	if not placeable[kind] or not placeable[kind][name] or math.abs(dx) > 1 or math.abs(dy) > 1 then
		return "invalid"
	end
	if not okSingle or not SinglePlayer.isActive() then return "offline" end
	if currentLevelValue("isLoading") or currentLevelValue("isLobby") then return "level" end
	if kind == "boss" then return travelToBoss(name) end
	if not okMap or not okTile or not okObject then return "api" end
	for player in players() do
		local pos = component(player, "position")
		if pos and component(player, "controllable") and not field(component(player, "killable"), "dead") then
			local x, y = placementPosition(pos.x, pos.y, dx, dy, distance)
			if not x then return "blocked" end
			if kind == "wall" then
				Tile.setType(x, y, name)
				if Tile.getInfo(x, y).name ~= name then return "failed" end
			else
				if not entities.isValidEntityType(name) then return "unavailable" end
				local spawned = Object.spawn(name, x, y)
				if not spawned then return "failed" end
			end
			if okVision and type(Vision.queueFieldOfViewUpdate) == "function" then
				pcall(Vision.queueFieldOfViewUpdate)
			end
			return "ok", x, y
		end
	end
	return "player"
end

local function applyWorldRequest()
	if config.worldRequestId == lastWorldRequestId then return end
	lastWorldRequestId = config.worldRequestId
	if not lastWorldRequestId:match("^%d+$") or lastWorldRequestId == "0" then return end
	local success, result, x, y = pcall(runWorldRequest)
	if not success then
		report("[NecroDancerTrainer] map operation error: " .. tostring(result))
		result = "failed"
	end
	report("[NecroDancerTrainer] worldResult=" .. lastWorldRequestId .. ":" .. result ..
		(x and (":" .. tostring(x) .. ":" .. tostring(y)) or ""))
end

local function applyLevel()
    if bossTrip then return end
    local n = config.levelRequest
    if n <= 0 or config.levelRequestId == lastLevelRequestId then return end
    if currentLevelValue("isLoading") then return end
    lastLevelRequestId = config.levelRequestId
    pendingLevel = nil
    local length = okSequence and field(Sequence, "getLength")
    local valid, count = pcall(length)
    if currentLevelValue("isLobby") or (valid and type(count) == "number" and n > count) then
        report("[NecroDancerTrainer] level request rejected: lobby or outside run, requested=" .. n .. " length=" .. tostring(count))
        return
    end
    local jump = okLevels and field(Levels, "goToLevel")
    local ok, result
    if type(jump) == "function" then
        ok, result = pcall(jump, n)
    else
        ok = callDebug("level", n)
    end
    if ok and result ~= false then
        pendingLevel = {target=n, deadline=tickCounter+600}
        report("[NecroDancerTrainer] level request submitted=" .. n)
    else
        report("[NecroDancerTrainer] level request failed=" .. n .. " result=" .. tostring(result))
    end
end

local function checkRequests()
    if bossTrip and not currentLevelValue("isLoading") then
        if currentLevelValue("getNumber") == bossTrip.target and currentLevelValue("getBossType") == bossTrip.id then
            finishBossTrip("arrived")
        elseif tickCounter >= bossTrip.deadline or currentLevelValue("isLobby") then
            finishBossTrip("unconfirmed")
        end
    end
    if pendingLevel and not currentLevelValue("isLoading") then
        local actual = currentLevelValue("getNumber")
        local match = actual == pendingLevel.target
        if match or tickCounter >= pendingLevel.deadline then
            report("[NecroDancerTrainer] level " .. (match and "confirmed=" or "unconfirmed=") .. pendingLevel.target .. " actual=" .. tostring(actual))
            pendingLevel = nil
        end
    end
    if pendingCharacter then
        local actual
        for player in players() do
            if field(component(player, "controllable"), "playerID") == pendingCharacter.id then
                actual = field(player, "name") or field(player, "characterType")
                restorePlayerHealth(player, pendingHealth[pendingCharacter.id])
                pendingHealth[pendingCharacter.id] = nil
                break
            end
        end
        local match = actual == pendingCharacter.target
        if match or tickCounter >= pendingCharacter.deadline then
            report("[NecroDancerTrainer] character " .. (match and "confirmed=" or "unconfirmed=") .. pendingCharacter.target .. " actual=" .. tostring(actual))
            pendingCharacter = nil
        end
    end
end

local function deployFamiliar(item, holder)
	if not okFollower or type(Follower.create) ~= "function"
		or not okConsumable or type(Consumable.consume) ~= "function" then
		return false, "familiar deployment API is unavailable"
	end
	local spawn = component(item, "itemSpawnFollower")
	if not spawn or type(spawn.type) ~= "string" then
		return false, "granted item is not a familiar token"
	end
	local dx, dy = 0, 0
	local facing = component(holder, "facingDirection")
	local direction = field(facing, "direction")
	if okAction and type(Action.getMovementOffset) == "function" and type(direction) == "number" then
		local ok, offsetX, offsetY = pcall(Action.getMovementOffset, direction)
		if ok and type(offsetX) == "number" and type(offsetY) == "number" then
			dx, dy = offsetX, offsetY
		end
	end
	report(string.format(
		"[NecroDancerTrainer] familiar deployment started item=%s type=%s direction=%d,%d",
		tostring(field(item, "name")), tostring(spawn.type), dx, dy
	))
	local spawned, followerEntity = pcall(Follower.create, holder, spawn.type, dx, dy)
	if not spawned or not followerEntity then
		return false, tostring(followerEntity)
	end
	local consumed, consumeError = pcall(Consumable.consume, item, 1, holder)
	if not consumed then
		report(string.format(
			"[NecroDancerTrainer] familiar deployed but token cleanup failed error=%s",
			tostring(consumeError)
		))
	end
	report(string.format(
		"[NecroDancerTrainer] familiar deployment finished type=%s consumed=%s",
		tostring(spawn.type), tostring(consumed)
	))
	return true
end

local function applyItem()
	if config.itemRequest == "" or config.itemRequestId == lastItemRequestId or not okInventory then
		return
	end
	if type(Inventory.grant) ~= "function" then
		lastItemRequestId = config.itemRequestId
		report(string.format(
			"[NecroDancerTrainer] item request failed type=%s: Inventory.grant is unavailable",
			tostring(config.itemRequest)
		))
		return
	end
	local target = nil
	for entity in players() do
		target = entity
		break
	end
	if not target then
		return
	end
	local entityType = itemEntityType(config.itemRequest)
	local isFamiliar = string.sub(config.itemRequest, 1, 9) == "familiar_"
	local success, result = pcall(Inventory.grant, entityType, target)
	success = success and result ~= nil and result ~= false
	if success then
		if isFamiliar then
			local deployed, deployError = deployFamiliar(result, target)
			if not deployed then
				pcall(Consumable.consume, result, 1, target)
				report(string.format(
					"[NecroDancerTrainer] familiar deployment failed request=%s error=%s",
					tostring(config.itemRequestId), tostring(deployError)
				))
				lastItemRequestId = config.itemRequestId
				return
			end
			report(string.format(
				"[NecroDancerTrainer] item request applied=%s entityType=%s familiarDeployed=true",
				tostring(config.itemRequest), entityType
			))
		else
			report(string.format(
				"[NecroDancerTrainer] item request applied=%s entityType=%s",
				tostring(config.itemRequest), entityType
			))
		end
		lastItemRequestId = config.itemRequestId
	else
		lastItemRequestId = config.itemRequestId
		report(string.format(
			"[NecroDancerTrainer] item request failed type=%s entityType=%s error=%s",
			tostring(config.itemRequest), entityType, tostring(result)
		))
	end
end

local function applyCharacter()
    local name = config.characterRequest
    if name == "" or config.characterRequestId == lastCharacterRequestId then return end
    if currentLevelValue("isLoading") then return end
    local perform = okCharacterSwitch and field(CharacterSwitch, "perform")
    for entity in players() do
        if component(entity, "controllable") then
            lastCharacterRequestId = config.characterRequestId
            local id = field(component(entity, "controllable"), "playerID")
            pendingHealth[id] = snapshotPlayerHealth(entity)
            pendingCharacter = nil
            local ok, result = pcall(perform, entity, name, {force = true, immediate = true})
            if ok and result ~= false then
                pendingCharacter = {target=name, id=id, deadline=tickCounter+180}
            end
            report("[NecroDancerTrainer] character request " .. (ok and result ~= false and "submitted=" or "failed=") .. name .. " result=" .. tostring(result))
            return
        end
    end
end

local function skinLogValue(value)
	local text = tostring(value or "")
	return text:gsub("[|\t\r\n\"]", " ")
end

local function skinSpriteLogFields(sprite)
	if type(sprite) ~= "table" then
		return {"", "0", "0", "24", "24", "0", "0"}
	end
	local image = sprite.image or sprite.rect or {}
	local imageX = type(image) == "table" and (image[1] or image.x) or 0
	local imageY = type(image) == "table" and (image[2] or image.y) or 0
	return {
		skinLogValue(sprite.texture or sprite.path),
		skinLogValue(imageX),
		skinLogValue(imageY),
		skinLogValue(sprite.width or 24),
		skinLogValue(sprite.height or 24),
		skinLogValue(sprite.offsetX or 0),
		skinLogValue(sprite.offsetY or 0),
	}
end

local function localPlayerID()
	for entity in players() do
		local controllable = component(entity, "controllable")
		local playerID = field(controllable, "playerID")
		if type(playerID) == "number" or type(playerID) == "string" then
			return playerID
		end
	end
	return 1
end

local function reportSkinCatalog()
	local requestID = config.characterSkinCatalogRequestId
	local character = config.characterSkinCatalogRequest
	if requestID == lastCharacterSkinCatalogRequestId or character == "" then
		return
	end
	lastCharacterSkinCatalogRequestId = requestID
	local skins = {}
	if okSkinTemplate and type(SkinTemplate.list) == "function" then
		local ok, result = pcall(SkinTemplate.list, character)
		if ok and type(result) == "table" then
			skins = result
		end
	end
	local playerID = localPlayerID()
	local selectedID = ""
	if okSkinStorage and type(SkinStorage.get) == "function" then
		local ok, selected = pcall(SkinStorage.get, playerID, character)
		if ok and type(selected) == "table" then
			selectedID = selected.id or ""
		elseif ok and type(selected) == "string" then
			selectedID = selected
		end
	end
	for _, skin in ipairs(skins) do
		if type(skin) == "table" then
			local fields = {
				tostring(requestID),
				skinLogValue(character),
				skinLogValue(skin.id),
				skinLogValue(skin.displayName or skin.friendlyName or skin.id),
				tostring(skin.default == character),
			}
			local sprites = skin.sprites or {}
			for _, part in ipairs({"body", "head"}) do
				local details = skinSpriteLogFields(sprites[part])
				for _, detail in ipairs(details) do
					table.insert(fields, detail)
				end
			end
			report("[NecroDancerTrainer] skinCatalogEntry=" .. table.concat(fields, "\t"))
		end
	end
	report(string.format(
		"[NecroDancerTrainer] skinCatalogDone=%s\t%s\t%d\t%s",
		tostring(requestID), skinLogValue(character), #skins, skinLogValue(selectedID)
	))
end

local function applyCharacterSkin()
	local requestID = config.characterSkinRequestId
	local character = config.characterSkinCharacter
	local skinID = config.characterSkinRequest
	if requestID == lastCharacterSkinRequestId or character == "" or skinID == "" then
		return
	end
	lastCharacterSkinRequestId = requestID
	if not okSkinTemplate or not okSkinStorage
		or type(SkinTemplate.list) ~= "function" or type(SkinStorage.set) ~= "function" then
		report("[NecroDancerTrainer] character skin API is unavailable")
		return
	end
	local listed, skins = pcall(SkinTemplate.list, character)
	if not listed or type(skins) ~= "table" then
		report("[NecroDancerTrainer] failed to list skins for " .. skinLogValue(character))
		return
	end
	local selected
	for _, skin in ipairs(skins) do
		if type(skin) == "table" and tostring(skin.id or "") == skinID then
			selected = skin
			break
		end
	end
	if not selected then
		report(string.format(
			"[NecroDancerTrainer] skin not found for %s: %s",
			skinLogValue(character), skinLogValue(skinID)
		))
		return
	end
	local playerID = localPlayerID()
	local value = selected.default == character and {} or selected
	local stored, result = pcall(SkinStorage.set, playerID, character, value)
	if not stored or result == false then
		report("[NecroDancerTrainer] failed to store skin " .. skinLogValue(skinID))
		return
	end
	local currentCharacter
	if okSkinNetworkSync and type(SkinNetworkSync.getEffectiveCharacter) == "function" then
		local ok, value = pcall(SkinNetworkSync.getEffectiveCharacter, playerID)
		if ok then currentCharacter = value end
	end
	if currentCharacter == character and okSkinNetworkSync
		and type(SkinNetworkSync.upload) == "function" then
		local active = true
		if type(SkinNetworkSync.isActive) == "function" then
			local ok, value = pcall(SkinNetworkSync.isActive)
			active = ok and value == true
		end
		if active then
			local uploaded, uploadResult = pcall(SkinNetworkSync.upload, playerID)
			if not uploaded or uploadResult == false then
				report("[NecroDancerTrainer] failed to upload selected character skin")
				return
			end
		end
	end
	report(string.format(
		"[NecroDancerTrainer] character skin applied=%s character=%s",
		skinLogValue(skinID), skinLogValue(character)
	))
end

local function applyRhythmOverride()
	if not okRhythm or type(Rhythm.getRhythmSettings) ~= "function" then
		return
	end
	for entity in players() do
		local controllable = component(entity, "controllable")
		local playerID = controllable and controllable.playerID
		if playerID ~= nil then
			local ok, settings = pcall(Rhythm.getRhythmSettings, entity)
			if ok and type(settings) == "table" then
				local shouldIgnoreRhythm = config.forceBeat or component(entity, "rhythmIgnored") == true
				local changed = settings.ignoreRhythm ~= shouldIgnoreRhythm
				if changed then
					settings.ignoreRhythm = shouldIgnoreRhythm
				end
				if changed or pendingRhythmUpdates[playerID] ~= nil then
					pendingRhythmUpdates[playerID] = config.forceBeat
					if type(Rhythm.update) ~= "function" then
						if not rhythmUpdateUnavailableReported then
							report("[NecroDancerTrainer] Rhythm.update is unavailable")
							rhythmUpdateUnavailableReported = true
						end
					else
						local updated, result = pcall(Rhythm.update, playerID)
						if updated and result ~= false then
							pendingRhythmUpdates[playerID] = nil
							if config.forceBeat and not rhythmReported then
								report("[NecroDancerTrainer] native rhythm-ignore override applied")
								rhythmReported = true
							end
						elseif not rhythmUpdateFailedReported then
							report("[NecroDancerTrainer] failed to update player rhythm settings")
							rhythmUpdateFailedReported = true
						end
					end
				end
			end
		end
	end
end

local function applyExitDirection(ev)
	if not config.indicateExit then
		return
	end
	if not okPerspective or not okMarker then
		return
	end
	local attribute = field(Perspective.Attribute, "TILE_TARGET_POINTER_GROUPS")
	local stairs = field(Marker.Type, "STAIRS")
	local perspective = field(ev, "perspective")
	if attribute == nil or stairs == nil or type(perspective) ~= "table" then
		if not exitDirectionApiReported then
			report("[NecroDancerTrainer] perspective target pointer API is unavailable")
			exitDirectionApiReported = true
		end
		return
	end
	local pointers = field(perspective, attribute)
	if type(pointers) ~= "table" then
		pointers = {}
		local assigned = pcall(function() perspective[attribute] = pointers end)
		if not assigned then
			if not exitDirectionApiReported then
				report("[NecroDancerTrainer] failed to create perspective target pointer groups")
				exitDirectionApiReported = true
			end
			return
		end
	end
	local applied = pcall(function()
		pointers[stairs] = true
	end)
	if applied and pointers[stairs] == true and not exitDirectionApiReported then
		report("[NecroDancerTrainer] native Compass stair pointer applied")
		exitDirectionApiReported = true
	end
end

addEvent("holderUpdatePerspective", "trainerExitDirection", {
	order = "targetPointer",
	sequence = 1000,
}, applyExitDirection)

local lastGlobalVision = false
addEvent("objectUpdatePerspective", "trainerGlobalVision", {
	order = "objectVision", sequence = 1000, filter = "playableCharacter",
}, function(ev)
	if not config.globalVision or not okPerspective then return end
	local attrs, p = Perspective.Attribute, ev.perspective
	p[attrs.TILE_REVEAL_ALL] = true
	p[attrs.TILE_VISION_RADIUS] = 100000
	p[attrs.OBJECT_VISION_RADIUS] = 100000
	local function include(key, group)
		if not key then return end
		p[key] = p[key] or {}
		p[key][group] = true
	end
	include(attrs.TILE_ILLUMINATED_GROUPS, "isFloor")
	include(attrs.TILE_ILLUMINATED_GROUPS, "isWall")
	include(attrs.OBJECT_VISIBILITY_GROUPS, "position")
	include(attrs.OBJECT_UNSILHOUETTE_GROUPS, "position")
end)

local function refreshPerspective()
	if not okPerspective or type(Perspective.update) ~= "function" then
		if not exitDirectionRefreshFailedReported then
			report("[NecroDancerTrainer] Perspective.update is unavailable")
			exitDirectionRefreshFailedReported = true
		end
		return
	end
	for entity in players() do
		local ok = pcall(Perspective.update, entity)
		if not ok and not exitDirectionRefreshFailedReported then
			report("[NecroDancerTrainer] failed to refresh player perspective")
			exitDirectionRefreshFailedReported = true
		end
	end
end

local function applyDigAll(ev)
	if not config.digAll then
		return
	end
	if okDig and Dig.Strength and type(Dig.Strength.UNBREAKABLE) == "number" then
		local applied = pcall(function()
			ev.strength = Dig.Strength.UNBREAKABLE
		end)
		if applied and not digReported then
			report(string.format(
				"[NecroDancerTrainer] dig strength override applied=%s",
				tostring(Dig.Strength.UNBREAKABLE)
			))
			digReported = true
		end
	end
end

local pendingStartFill = true
local function fillStartHealth()
	if not pendingStartFill or currentLevelValue("isLoading") then return end
	local number = currentLevelValue("getNumber")
	if not currentLevelValue("isLobby") and number ~= 1 and number ~= 0 then
		pendingStartFill = false
		return
	end
	for player in players() do
		local health = component(player, "health")
		local maximum = field(health, "maxHealth")
		if component(player, "controllable") and type(maximum) == "number"
			and not field(component(player, "killable"), "dead") then
			if setExisting(health, "health", maximum) then
				pendingStartFill = false
				report("[NecroDancerTrainer] start health filled units=" .. tostring(maximum + cursedHealthUnits(player)))
			end
		end
	end
end

event.frame.add("trainerConfig", "delayedCasts", function()
	tickCounter = tickCounter + 1
	if config.keepCoinsOnTransition then
		local snapshot = snapshotCoins()
		if snapshot then lastKnownCoinAmounts = snapshot end
	else
		lastKnownCoinAmounts = nil
	end
	if coinRestoreDelay > 0 then
		coinRestoreDelay = coinRestoreDelay - 1
		if coinRestoreDelay == 0 then
			restoreTransitionCoins()
		end
	end
	if tickCounter % 15 ~= 0 then
		applyMinimumHealth()
		if config.coinsMultiplier > 1 then applyCoinMultiplier() end
		applyRhythmOverride()
		return
	end
	readConfig()
	checkRequests()
	applyRhythmOverride()
	applyMaxHealth()
	fillStartHealth()
	applyCurrentHealth()
	applyMinimumHealth()
	if not config.globalVision then applyVisionRadius() end
	applyCoinMultiplier()
	if lastAppliedExitDirection ~= config.indicateExit or lastGlobalVision ~= config.globalVision then
		lastAppliedExitDirection = config.indicateExit
		lastGlobalVision = config.globalVision
		refreshPerspective()
	end
	applyCoinsValue()
	applyUnlockAll()
	applyLevel()
	applyItem()
	applyCharacter()
	supplyMissingBombs()
	applyWorldRequest()
	applyCharacterSkin()
	reportSkinCatalog()
end)
addEvent("levelComplete", "trainerCaptureTransitionCoins", {
	order = "collectItems",
	sequence = -1000,
}, captureTransitionCoins)
addEvent("gameStateLevel", "trainerRestoreTransitionCoins", {
	order = "levelTransition",
	sequence = 1000,
}, function()
	pendingStartFill = true
	if config.keepCoinsOnTransition and not pendingCoinRestore then
		pendingCoinRestore = lastKnownCoinAmounts
	end
	if config.keepCoinsOnTransition and pendingCoinRestore then
		coinRestoreDelay = 2
	end
end)
addEvent("objectTakeDamage", "trainerInvincible", {order = "health", sequence = -1000}, function(ev)
	local victim = ev.entity or ev.victim or ev.target
	if config.invincible and isPlayer(victim) then
		ev.damage = 0
		setExisting(ev, "remainingDamage", 0)
		setExisting(ev, "suppressed", true)
		setExisting(ev, "cancelled", true)
	end
end)

addEvent("objectDealDamage", "trainerDamage", {order = "baseIncrease", sequence = -1000}, function(ev)
	local attacker = ev.entity or ev.attacker or ev.caster
	local victim = ev.target or ev.victim
	if not isPlayer(attacker) or not isLivingEnemy(victim) then
		return
	end
	-- Refresh before a lethal hit even if the game reset the streak this frame.
	if config.coinsMultiplier > 1 then applyCoinMultiplier() end
	if config.oneHit then
		ev.damage = 999999
	elseif config.doubleDamage and ev.damage then
		ev.damage = ev.damage * 2
	end
end)

addEvent("objectUpdateRhythm", "trainerForceBeat", {
	order = "ignore",
	sequence = 1000,
}, function(ev)
	if config.forceBeat and ev and isPlayer(ev.entity) then
		ev.ignoreRhythm = true
	end
end)

addEvent("objectComputeDigStrength", "trainerDigAll", {
	order = "charge",
	sequence = 1000,
}, applyDigAll)

addEvent("priceTagCheck", "trainerFreeShop", {order = "currency", sequence = -1000}, function(ev)
	if not config.freeShop or not ev then
		return
	end
	setExisting(ev, "multiplier", 0)
end)
