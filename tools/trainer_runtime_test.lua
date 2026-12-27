local callbacks = {}
local validEvents = {
	frame = true,
	renderPlayerHUD = true,
	objectGetHealthBar = true,
	itemConsume = true,
	inventoryHUDRenderSlot = true,
	objectCurrency = true,
	holderCurrency = true,
	holderUpdatePerspective = true,
	objectUpdatePerspective = true,
	levelComplete = true,
	gameStateLevel = true,
	objectTakeDamage = true, objectEarthquake = true,
	objectHeal = true,
	objectSpawn = true,
	objectDealDamage = true,
	objectUpdateRhythm = true,
	objectComputeDigStrength = true,
	priceTagCheck = true,
}
local validOrders = {
	renderPlayerHUD = {healthBar = true},
	objectGetHealthBar = {stash = true},
	itemConsume = {stack = true},
	inventoryHUDRenderSlot = {stackQuantity = true},
	holderUpdatePerspective = {
		targetPointer = true,
	},
	holderCurrency = {
		multiplier = true,
	},
	objectEarthquake = {health = true},
	objectTakeDamage = {
		health = true,
	},
	objectHeal = {
		maxHealth = true,
		limit = true,
	},
	objectSpawn = {
		healthBonus = true,
	},
	objectDealDamage = {
		baseIncrease = true,
	},
	objectUpdatePerspective = {objectVision = true,
		targetPointer = true,
	},
	gameStateLevel = {
		levelTransition = true,
	},
	objectUpdateRhythm = {
		ignore = true,
	},
	levelComplete = {
		collectItems = true,
		dad = true,
		pendingDelays = true,
		speedrunTimer = true,
		unlocks = true,
		ensemble = true,
		multiChar = true,
		stats = true,
		deathless = true,
		resetPlayers = true,
		cutscene = true,
		winScreen = true,
		nextLevel = true,
		notifyHost = true,
	},
	objectComputeDigStrength = {
		charge = true,
		confusion = true,
		fear = true,
	},
	priceTagCheck = {
		currency = true,
	},
}
local registeredOptions = {}
local config = table.concat({
	"characterSkinRequestId=0",
	"characterSkinCatalogRequestId=0",
	"characterSkinRequest=",
	"characterSkinCharacter=",
	"characterSkinCatalogRequest=",
	"keepCoinsOnTransition=1",
	"indicateExit=1",
	"freeShop=1",
	"forceBeat=1",
	"invincible=1",
	"oneHit=1",
	"digAll=1",
	"coinsMultiplier=4",
	"coinsRequestId=2",
	"coinsValue=777",
	"maxHealthValue=9",
	"visionRadius=12",
	"levelRequestId=0",
	"itemRequestId=4",
	"characterRequestId=0",
	"itemRequest=weapon_obsidian_warhammer",
}, "\n")
local players = {}
local registrationOpen = true
local lateRegistrationAttempts = 0
local function register(eventName, id, options, callback)
	if not registrationOpen then
		lateRegistrationAttempts = lateRegistrationAttempts + 1
		error("game events must be registered during mod initialization")
	end
	assert(validEvents[eventName], "invalid game event registered: " .. eventName)
	local eventOrders = validOrders[eventName]
	if type(options.order) == "string" then
		assert(eventOrders and eventOrders[options.order],
			"invalid ordering key for " .. eventName .. ": " .. tostring(options.order))
	elseif eventOrders then
		assert(false, "missing ordering key for " .. eventName)
	end
	registeredOptions[eventName] = registeredOptions[eventName] or {}
	registeredOptions[eventName][id] = options
	callbacks[eventName] = callbacks[eventName] or {}
	callbacks[eventName][id] = callback
end
local event = setmetatable({}, {
	__index = function(_, eventName)
		return {add = function(...) register(eventName, ...) end}
	end,
})
package.preload["necro.event.Event"] = function() return event end
package.preload["system.game.FileIO"] = function()
	return {readFileToString = function() return config end}
end
package.preload["system.game.Entities"] = function()
	return {
		entitiesWithComponents = function()
			local i = 0
			return function()
				i = i + 1
				return players[i]
			end
		end,
	}
end
local goldWrites = 0
local Currency = {
	Type = {GOLD = "gold"},
	get = function(entity) return entity.gold end,
	set = function(entity, _, value)
		goldWrites = goldWrites + 1
		entity.gold = value
		return true
	end,
}
package.preload["necro.game.item.Currency"] = function() return Currency end
local increased = 0
local healthIncreaseCalls = 0
local hudText, hudSprite, mirrorX, failDrawing
package.preload["necro.render.hud.HUD"] = function()
	return {
		getActiveLayout = function()
			return {isSlotMirrored = function() return mirrorX or 0, 0 end}
		end,
		drawText = function(params)
			if failDrawing then error("renderer unavailable") end
			hudText = params
		end,
		drawSprite = function(params) hudSprite = params end,
	}
end
package.preload["necro.game.character.Health"] = function()
	return {
		getCurrentHealth = function(entity)
			return entity.health.health + (entity.cursedHealth and entity.cursedHealth.health or 0)
		end,
		getMaxHealth = function(entity)
			return entity.health.maxHealth + (entity.cursedHealth and entity.cursedHealth.health or 0)
		end,
		heal = function(parameters)
			local entity = parameters.entity
			entity.health.health = math.min(
				entity.health.maxHealth,
				entity.health.health + (parameters.health or 0)
			)
			entity.health.maxHealth = entity.health.maxHealth + (parameters.maxHealth or 0)
			return {entity = entity}
		end,
		increaseMaxHealth = function(entity, amount, healer)
			assert(type(amount) == "number" and healer == nil, "Health API argument order is wrong")
			increased = increased + amount
			healthIncreaseCalls = healthIncreaseCalls + 1
			entity.health.maxHealth = math.min(20, entity.health.maxHealth + amount)
		end,
	}
end
package.preload["necro.game.tile.Dig"] = function()
	return {Strength = {UNBREAKABLE = 99}}
end
local grantedItem = nil
local grantCalls = {}
local createdFollowers = {}
local consumedItems = {}
local followerCreateFailures = {}
local familiarFollowers = {
	FamiliarDove = "FollowerDove",
	FamiliarIceSpirit = "FollowerSnowbro",
	FamiliarShopkeeper = "FollowerShopkeeper",
	FamiliarShield = "FollowerShield",
	FamiliarRat = "FollowerRat",
}
package.preload["necro.game.item.Inventory"] = function()
	return {
		INFINITY = 9999999,
		formatQuantity = function(n) return n == 9999999 and "∞" or tostring(n) end,
		getItemInSlot = function(holder, slot, index)
			if slot == "bomb" and index == 1 then return holder.bombItem end
			assert(slot == "torch" and index == 1, "vision lookup used the wrong inventory slot")
			return holder.torchItem
		end,
		grant = function(itemType, holder)
			assert(type(itemType) == "string" and holder and holder.playableCharacter,
				"Inventory.grant argument order is wrong")
			table.insert(grantCalls, itemType)
			if itemType == "MissingItemType" then
				error("Invalid item type")
			end
			if itemType == "NonItemType" then
				return nil
			end
			local item = {
				name = itemType,
				itemSpawnFollower = familiarFollowers[itemType]
					and {type = familiarFollowers[itemType]} or nil,
			}
			if itemType == "Bomb" then
				item.itemSlot = {name = "bomb"}
				item.itemStack = {mergeKey = "bomb", quantity = 1}
				item.itemStackQuantityLabelHUD = {offsetY = -2}
				holder.bombItem = item
			end
			grantedItem = item
			return item
		end,
	}
end
package.preload["necro.game.system.Action"] = function()
	return {
		getMovementOffset = function(direction)
			assert(direction == 7, "facing direction was not passed to Action.getMovementOffset")
			return 0, 1
		end,
	}
end
package.preload["necro.game.character.Follower"] = function()
	return {
		create = function(holder, followerType, dx, dy)
			if followerCreateFailures[followerType] then
				followerCreateFailures[followerType] = nil
				error("temporary follower creation failure")
			end
			assert(holder and holder.playableCharacter, "Follower.create used the wrong holder")
			local known = false
			for _, expectedType in pairs(familiarFollowers) do
				if followerType == expectedType then known = true end
			end
			assert(known, "Follower.create used the wrong follower type")
			assert(dx == 0 and dy == 1, "Follower.create used the wrong deployment direction")
			local entity = {id = 900 + #createdFollowers + 1, followerType = followerType}
			table.insert(createdFollowers, entity)
			return entity
		end,
	}
end
package.preload["necro.game.item.Consumable"] = function()
	return {
		consume = function(item, amount, holder)
			assert(item and item.itemSpawnFollower, "Consumable.consume used the wrong item")
			assert(amount == 1 and holder and holder.playableCharacter,
				"Consumable.consume arguments are wrong")
			table.insert(consumedItems, item.name)
			return true
		end,
	}
end
local rhythmSettings = {}
local rhythmSettingEntities = {}
local rhythmUpdates = {}
local rhythmUpdateFailures = {}
local targetPointerGroups = {}
local currentPerspective = {}
local nativeCompassEquipped = false
local perspectiveRefreshes = 0
package.preload["necro.game.character.Rhythm"] = function()
	return {
		getRhythmSettings = function(entity)
			assert(type(entity) == "table" and entity.controllable
				and entity.controllable.playerID ~= nil,
				"Rhythm.getRhythmSettings expects a player entity")
			local playerID = entity.controllable.playerID
			rhythmSettingEntities[playerID] = entity
			rhythmSettings[playerID] = rhythmSettings[playerID] or {ignoreRhythm = false}
			return rhythmSettings[playerID]
		end,
		update = function(playerID)
			rhythmUpdates[playerID] = (rhythmUpdates[playerID] or 0) + 1
			if rhythmUpdateFailures[playerID] then
				rhythmUpdateFailures[playerID] = nil
				return false
			end
			local entity
			for _, player in ipairs(players) do
				if player.controllable.playerID == playerID then
					entity = player
					break
				end
			end
			assert(entity, "Rhythm.update received an unknown player ID")
			local updateEvent = {entity = entity, ignoreRhythm = entity.rhythmIgnored == true}
			for _, callback in pairs(callbacks.objectUpdateRhythm or {}) do
				callback(updateEvent)
			end
			rhythmSettings[playerID].ignoreRhythm = updateEvent.ignoreRhythm
		end,
	}
end
package.preload["necro.game.system.Perspective"] = function()
	return {
		Attribute = {
			TILE_TARGET_POINTER_GROUPS = 3, TILE_REVEAL_ALL=1, OBJECT_VISIBILITY_GROUPS=2,
			TILE_VISION_RADIUS = 4,
			OBJECT_VISION_RADIUS = 11,
		},
		getAttribute = function(attribute)
			local value = currentPerspective[attribute]
			if type(value) == "table" then
				local copy = {}
				for key, entry in pairs(value) do copy[key] = entry end
				return copy
			end
			return value
		end,
		update = function(entity)
			assert(entity and entity.playableCharacter,
				"Perspective.update expects a player entity")
			perspectiveRefreshes = perspectiveRefreshes + 1
			local perspective = {
				[3] = nativeCompassEquipped and {stairs = true} or {},
			}
			for _, callback in pairs(callbacks.holderUpdatePerspective or {}) do
				callback({entity = entity, perspective = perspective})
			end
			for _, callback in pairs(callbacks.objectUpdatePerspective or {}) do
				callback({entity = entity, perspective = perspective})
			end
			currentPerspective = perspective
			targetPointerGroups = perspective[3]
			return true
		end,
	}
end
package.preload["necro.game.tile.Marker"] = function()
	return {Type = {STAIRS = "stairs"}}
end
package.preload["necro.game.character.CharacterSwitch"] = function()
	return {
		perform = function(entity, characterType, opts)
            assert(opts.force and opts.immediate)
			assert(entity and entity.playableCharacter and type(characterType) == "string",
				"CharacterSwitch.perform argument order is wrong")
			entity.name = characterType
            entity.characterType = characterType
			return true
		end,
	}
end
local visionUpdates = 0
package.preload["necro.game.vision.Vision"] = function()
	return {queueFieldOfViewUpdate = function() visionUpdates = visionUpdates + 1 end}
end
local reports = {}
local storedSkins = {Cadence = {id = "cadence_alt"}}
local skinUploads = 0
package.preload["core.Logger"] = function()
	return {createLoggerForScript = function()
		return {info = function(message) table.insert(reports, message) end}
	end}
end
package.preload["CharacterSkins.SkinTemplate"] = function()
	return {list = function(character)
		assert(character == "Cadence", "skin catalog requested for the wrong character")
		return {
			{
				id = "cadence_default", default = "Cadence", displayName = "Cadence default",
				sprites = {
					body = {texture = "ext/entities/char1_armor_body.png", image = {0, 0}, width = 24, height = 24, offsetX = 0, offsetY = 3},
					head = {texture = "ext/entities/char1_heads.png", image = {0, 0}, width = 24, height = 24},
				},
			},
			{
				id = "cadence_alt", default = false, displayName = "Alternate",
				sprites = {
					body = {texture = "ext/entities/alt_body.png", image = {24, 0}, width = 24, height = 24},
					head = {texture = "ext/entities/alt_head.png", image = {24, 0}, width = 24, height = 24},
				},
			},
		}
	end}
end
package.preload["CharacterSkins.SkinStorage"] = function()
	return {
		get = function(playerID, character)
			assert(playerID == 1 and character == "Cadence", "SkinStorage.get arguments are wrong")
			return storedSkins[character]
		end,
		set = function(playerID, character, value)
			assert(playerID == 1 and character == "Cadence", "SkinStorage.set arguments are wrong")
			storedSkins[character] = value
			return true
		end,
	}
end
package.preload["CharacterSkins.SkinNetworkSync"] = function()
	return {
		getEffectiveCharacter = function(playerID)
			assert(playerID == 1, "skin sync used the wrong player")
			return "Cadence"
		end,
		isActive = function() return true end,
		upload = function(playerID)
			assert(playerID == 1, "skin upload used the wrong player")
			skinUploads = skinUploads + 1
			return true
		end,
	}
end
package.preload["necro.client.SinglePlayer"] = function()
	return {} -- This game API does not provide getLocalPlayerID
end
package.preload["necro.debug.DebugCommands"] = function() error("not installed") end
package.preload["necro.game.system.Progression"] = function() error("not installed") end
local floorNumber, loading, actualBoss = 1, false, 0
package.preload["necro.game.level.CurrentLevel"] = function()
    return {getBossType=function() return actualBoss end, getNumber=function() return floorNumber end, isLoading=function() return loading end}
end
local jumps = {}
package.preload["necro.client.GameSession"] = function() return {goToLevel=function(n) table.insert(jumps,n) return true end} end
local route={{},{boss=1},{},{},{boss=2,type="Boss"}}
package.preload["necro.game.data.level.BossLevel"]=function() return {GENERATOR_TYPE="Boss"} end
package.preload["necro.game.level.LevelSequence"] = function() return {getLength=function() return 5 end, get=function(i) return route[i] end} end
package.preload["necro.game.level.Boss"]=function() return {Type={DEATH_METAL=2,KING_CONGA=1,DEEP_BLUES=3,FRANKENSTEINWAY=10,GOLDEN_LUTE=8}} end
local spawned, wall, occupied
package.preload["necro.client.SinglePlayer"]=function() return {isActive=function() return true end} end
package.preload["necro.game.object.Object"]=function() return {spawn=function(n,x,y) spawned={n,x,y} return spawned end} end
package.preload["necro.game.object.Map"]=function() return {get=function(x,y) if occupied and x==2 and y==1 then return 42 end end} end
package.preload["necro.game.tile.Tile"]=function() return {
 isInBounds=function() return true end, exists=function() return true end, isSolid=function() return false end,
 getInfo=function(x,y)
  if wall and x==wall[2] and y==wall[3] then return {type="wall",name=wall[1],isWall=true} end
  return {type="floor",name="Floor",isFloor=true}
 end,
 setType=function(x,y,n) wall={n,x,y} end} end
require("system.game.Entities").isValidEntityType=function() return true end
dofile("mod/NecroDancerTrainer.lua")
registrationOpen = false

local exitOptions = registeredOptions.holderUpdatePerspective.trainerExitDirection
assert(exitOptions.order == "targetPointer",
	"exit direction event must share the game's native Compass ordering key")
assert(exitOptions.sequence == 1000,
	"exit direction must add its marker after native pointer providers")
assert(registeredOptions.holderCurrency == nil,
	"gold multiplier must not multiply pickup events")

local digOptions = registeredOptions.objectComputeDigStrength.trainerDigAll
assert(digOptions.order == "charge", "dig-all uses an invalid ordering key")
assert(digOptions.sequence == 1000, "dig-all must run after the base dig-strength handlers")
local transitionOptions = registeredOptions.levelComplete.trainerCaptureTransitionCoins
assert(transitionOptions.order == "collectItems", "coin snapshot must run before level-completion handlers")
assert(transitionOptions.sequence == -1000, "coin snapshot must precede the collectItems phase")
local beatOptions = registeredOptions.objectUpdateRhythm.trainerForceBeat
assert(beatOptions.order == "ignore", "force beat uses an invalid rhythm-update order")
assert(beatOptions.sequence == 1000, "force beat must run after native rhythm handlers")
local function tick(count)
	for _ = 1, count do callbacks.frame.trainerConfig() end
end
local function findReport(fragment)
	for _, message in ipairs(reports) do
		if string.find(message, fragment, 1, true) then return message end
	end
	return nil
end
local function grantCount(itemType)
	local count = 0
	for _, grantedType in ipairs(grantCalls) do
		if grantedType == itemType then count = count + 1 end
	end
	return count
end
local first = {
	id = 101, controllable = {playerID = 1}, playableCharacter = true, gold = 5,
	health = {health = 3, maxHealth = 5}, visionRadial = {radius = 4},
	coinMultiplier = {multiplier = 1}, facingDirection = {direction = 7},
}
local second = {
	id = 202, controllable = {playerID = 2}, playableCharacter = true, gold = 8,
	health = {health = 11, maxHealth = 12},
	visionRaycast = {active = true, radius = 3},
	torchItem = {
		id = 2202,
		visionRadial = {active = false, radius = 3},
		lightSourceRadial = {innerRadius = 320, outerRadius = 768},
	},
	coinMultiplier = {multiplier = 2},
}
local missingMaxHealth = {
	id = 303, controllable = {playerID = 3}, playableCharacter = true, gold = 2,
	rhythmIgnored = true,
	health = setmetatable({health = 2}, {
		__index = function(_, key)
			if key == "maxHealth" then error("missing ECS component") end
		end,
	}),
}
players = {first, second, missingMaxHealth}

-- A persisted request is not replayed merely by loading the mod.
tick(15)
assert(perspectiveRefreshes == 5,
	"initial vision and exit-direction settings did not refresh player perspectives")
assert(targetPointerGroups.stairs == true,
	"exit direction did not add the native stairs target marker")
assert(first.gold == 5 and second.gold == 8, "old coin request replayed")
assert(first.health.maxHealth == 18 and second.health.maxHealth == 18,
	"max hearts were not converted to native health units")
assert(increased == 19 and healthIncreaseCalls == 2,
	"native Health API did not add only the missing health")
assert(second.health.health == 18, "initial health was not filled after applying max health")
second.health.health = 11
tick(15)
assert(second.health.health == 11, "start fill repeated mid-level")
assert(first.coinMultiplier.multiplier == 4 and second.coinMultiplier.multiplier == 4,
	"trainer did not set the native kill-drop multiplier component")
assert(first.visionRadial.radius == 12, "vision radius was not applied")
assert(second.torchItem.visionRadial.radius == 12,
	"vision radius was not applied to the equipped torch vision component")
assert(second.torchItem.visionRadial.active,
	"native torch vision was not activated")
assert(second.visionRaycast.radius == 3, "vision override changed an unsupported raycast field")
assert(second.torchItem.lightSourceRadial.innerRadius == 320
	and second.torchItem.lightSourceRadial.outerRadius == 768,
	"vision radius changed torch illumination instead of torch vision")
assert(visionUpdates > 0, "vision update was not queued")
assert(not (callbacks.objectUpdatePerspective and callbacks.objectUpdatePerspective.trainerVisionRadius),
	"vision radius must not be written to the perspective limit event")
assert(rhythmSettings[1].ignoreRhythm and rhythmSettings[2].ignoreRhythm,
	"force beat did not enable ignoreRhythm for all players")
assert(rhythmSettingEntities[1] == first and rhythmSettingEntities[2] == second,
	"Rhythm.getRhythmSettings did not receive the player entities")
assert(rhythmUpdates[1] == 1 and rhythmUpdates[2] == 1 and rhythmUpdates[3] == 1,
	"force beat did not refresh native rhythm settings once per player")
assert(callbacks.objectCheckAbility == nil,
	"force beat must not mutate generic ability flags")
assert(callbacks.tileVisionRadius == nil,
	"an unsupported tile vision event must not be registered")
assert(grantCount("WeaponObsidianWarhammer") == 0,
	"persisted item request replayed")
assert(grantCount("Torch3") == 1,
	"empty torch slot did not request the native Torch3 entity type")
assert(callbacks.objectVisionRadius == nil, "unrelated object vision event must not be registered")
assert(lateRegistrationAttempts == 0, "event registration was retried after initialization")
first.coinMultiplier.multiplier = 1
tick(1)
assert(first.coinMultiplier.multiplier == 4)
tick(14)
config = config .. "\nlevelRequest=3\nlevelRequestId=1"
tick(30)
assert(#jumps == 1 and jumps[1] == 3)
assert(not findReport("level confirmed=3"))
floorNumber = 3
tick(15)
assert(findReport("level confirmed=3"))
config = config .. "\nlevelRequest=6\nlevelRequestId=2"
tick(15)
assert(#jumps == 1 and findReport("level request rejected"))
loading = true
config = config .. "\nlevelRequest=2\nlevelRequestId=3"
tick(15)
assert(#jumps == 1)
loading = false
tick(30)
assert(#jumps == 2 and jumps[2] == 2)
for i=1,30 do
    first.coinMultiplier.multiplier = 1
    tick(1)
    assert(first.coinMultiplier.multiplier == 4)
end
first.coinMultiplier.multiplier = 2
callbacks.objectDealDamage.trainerDamage({entity=first,target={health={health=1}},damage=1})
assert(first.coinMultiplier.multiplier == 4)
local healthWritesAfterInitialTarget = healthIncreaseCalls
tick(15)
assert(healthIncreaseCalls == healthWritesAfterInitialTarget,
	"native heart-container health increase repeated after reaching the target")

config = config .. "\nmaxHealthValue=20"
tick(15)
assert(first.health.maxHealth == 40 and second.health.maxHealth == 40,
	"max health change from 9 to 20 hearts was not applied")
assert(findReport("maximum hearts requested=20"), "updated effective max health was not logged")
assert(healthIncreaseCalls == 4, "updated heart target did not use the native Health API")
config = config .. "\nmaxHealthValue=9"
tick(15)
assert(first.health.maxHealth == 18 and second.health.maxHealth == 18
	and healthIncreaseCalls == 4,
	"lowering the maximum did not reduce containers")

-- Cursed hearts count toward the requested total instead of being duplicated.
second.health.maxHealth = 12
second.health.health = 2
second.cursedHealth = {health = 4}
config = config .. "\nmaxHealthValue=15"
tick(15)
assert(second.health.maxHealth == 26,
	"cursed hearts were included twice when applying maximum health")
assert(second.health.maxHealth + second.cursedHealth.health == 30,
	"normal and cursed maximum health did not add up to the requested total")

local healEvent = {entity = second}
callbacks.objectHeal.trainerHealthLimitOverride(healEvent)
assert(healEvent.limitOverride == 30,
	"native healing was not given the configured maximum health override")
second.health.maxHealth = 20
callbacks.objectHeal.trainerHealthAfterLimit({entity = second})
assert(second.health.maxHealth == 26,
	"native heal limit reduced the configured custom maximum health")

local spawnedPlayer = {
	playableCharacter = true,
	health = {health = 6, maxHealth = 12},
}
callbacks.objectSpawn.trainerHealthOnSpawn({entity = spawnedPlayer})
assert(spawnedPlayer.health.maxHealth == 30,
	"player spawn did not immediately restore the configured maximum health")

config = config .. "\ncurrentHealthValue=10\nhealthRequestId=1"
tick(15)
assert(second.health.health == 16 and second.cursedHealth.health == 4,
	"current health request did not preserve cursed hearts in the total")
assert(second.health.health + second.cursedHealth.health == 20,
	"current health request produced the wrong total heart value")
second.cursedHealth = nil

config = config .. "\ncoinsMultiplier=1.5"
tick(15)
local changedConfigReported = false
for _, message in ipairs(reports) do
	if string.find(message, "coinsMultiplier=1.5", 1, true) then
		changedConfigReported = true
	end
end
assert(changedConfigReported, "hot-reloaded config was not reported with its effective multiplier")
assert(first.coinMultiplier.multiplier == 1.5 and second.coinMultiplier.multiplier == 1.5,
	"hot-reloaded kill multiplier was not applied to the native component")
config = config .. "\ncoinsMultiplier=1"
tick(15)
assert(first.coinMultiplier.multiplier == 1 and second.coinMultiplier.multiplier == 2,
	"setting the trainer multiplier to 1 did not restore native values")
config = config .. "\ncoinsMultiplier=3"
tick(15)
assert(first.coinMultiplier.multiplier == 3 and second.coinMultiplier.multiplier == 3,
	"re-enabled kill multiplier did not override native values")

local purchase = {multiplier = 1, effectiveCost = 25}
callbacks.priceTagCheck.trainerFreeShop(purchase)
assert(purchase.multiplier == 0, "shop price multiplier was not zeroed")

local incoming = {entity = first, damage = 2}
callbacks.objectTakeDamage.trainerInvincible(incoming)
assert(incoming.damage == 0, "invincibility did not cancel incoming damage")

local outgoing = {entity = first, target = {health = {health = 3}}, damage = 1}
callbacks.objectDealDamage.trainerDamage(outgoing)
assert(outgoing.damage == 999999, "one-hit damage was not applied")

rhythmUpdateFailures[2] = true
config = config .. "\nforceBeat=0"
tick(15)
assert(not rhythmSettings[1].ignoreRhythm and not rhythmSettings[2].ignoreRhythm,
	"disabling force beat did not restore regular rhythm")
assert(rhythmSettings[3].ignoreRhythm,
	"disabling force beat overrode the native Bard rhythm trait")
assert(rhythmUpdates[1] == 2 and rhythmUpdates[2] == 2 and rhythmUpdates[3] == 1,
	"disabling force beat did not refresh native rhythm settings")
tick(1)
assert(rhythmUpdates[1] == 2 and rhythmUpdates[2] == 3 and rhythmUpdates[3] == 1,
	"failed rhythm refresh was not retried")
config = config .. "\nforceBeat=1"
tick(15)
assert(rhythmUpdates[1] == 3 and rhythmUpdates[2] == 4 and rhythmUpdates[3] == 1,
	"re-enabling force beat did not refresh native rhythm settings")

nativeCompassEquipped = true
config = config .. "\nindicateExit=0"
tick(15)
assert(perspectiveRefreshes == 8, "disabling exit direction did not refresh player perspectives")
assert(targetPointerGroups.stairs == true,
	"disabling exit direction removed a native Compass marker")
nativeCompassEquipped = false
config = config .. "\nindicateExit=1"
tick(15)
assert(perspectiveRefreshes == 11, "enabling exit direction did not refresh player perspectives")
assert(targetPointerGroups.stairs == true,
	"enabling exit direction did not restore the native stairs target marker")
config = config .. "\nindicateExit=0"
tick(15)
assert(perspectiveRefreshes == 14, "disabling exit direction did not refresh player perspectives")
assert(targetPointerGroups.stairs == nil,
	"disabling exit direction left the trainer stairs marker active without a Compass")
config = config .. "\nindicateExit=1"
tick(15)
assert(perspectiveRefreshes == 17, "re-enabling exit direction did not refresh player perspectives")
assert(targetPointerGroups.stairs == true,
	"re-enabling exit direction did not restore the native stairs target marker")

local dig = {strength = 1}
callbacks.objectComputeDigStrength.trainerDigAll(dig)
assert(dig.strength == 99, "unbreakable dig strength was not applied")

-- A new UI request applies once and does not replay on subsequent frames.
config = config .. "\ncoinsRequestId=3"
tick(15)
assert(first.gold == 777 and second.gold == 777, "new coin request was not applied")
local writesAfterRequest = goldWrites
tick(15)
assert(goldWrites == writesAfterRequest, "coin request repeated")

config = config .. "\nitemRequestId=5"
tick(15)
assert(grantedItem and grantedItem.name == "WeaponObsidianWarhammer",
	"item request was not applied")

local failedItemReports = 0
for _, message in ipairs(reports) do
	if string.find(message, "item request failed type=missing_item_type entityType=MissingItemType", 1, true) then
		failedItemReports = failedItemReports + 1
	end
end
config = config .. "\nitemRequest=missing_item_type\nitemRequestId=6"
tick(15)
tick(30)
for _, message in ipairs(reports) do
	if string.find(message, "item request failed type=missing_item_type entityType=MissingItemType", 1, true) then
		failedItemReports = failedItemReports + 1
	end
end
assert(failedItemReports == 1, "a failed item request was retried instead of logged once")

config = config .. "\nitemRequest=non_item_type\nitemRequestId=8"
tick(15)
assert(findReport("item request failed type=non_item_type entityType=NonItemType"),
	"an inventory grant that returned nil was reported as success")

config = config .. "\ncharacterRequest=Cadence\ncharacterRequestId=1"
tick(15)
assert(first.characterType == "Cadence", "character request was not applied")

config = config .. "\ncharacterSkinCatalogRequest=Cadence\ncharacterSkinCatalogRequestId=1"
tick(15)
assert(findReport("character confirmed=Cadence"))
local catalogEntry = findReport("skinCatalogEntry=1\tCadence\tcadence_default\tCadence default\ttrue")
assert(catalogEntry, "native skin catalog entry was not reported")
assert(findReport("skinCatalogDone=1\tCadence\t2\tcadence_alt"),
	"skin catalog completion did not include the selected skin")
assert(string.find(catalogEntry, "ext/entities/char1_armor_body.png\t0\t0\t24\t24\t0\t3", 1, true),
	"skin catalog body sprite metadata was not preserved")

config = config .. "\ncharacterSkinCharacter=Cadence\ncharacterSkinRequest=cadence_alt\ncharacterSkinRequestId=1"
tick(15)
assert(storedSkins.Cadence.id == "cadence_alt", "character skin selection was not stored")
assert(skinUploads == 1, "active character skin was not synchronized")

first.gold, second.gold = 12, 34
players = {first, second}
callbacks.levelComplete.trainerCaptureTransitionCoins()
first.gold, second.gold = 0, 0
players = {second, first}
callbacks.gameStateLevel.trainerRestoreTransitionCoins()
tick(2)
assert(first.gold == 12 and second.gold == 34, "coins restored to the wrong player")

local originalTorch = second.torchItem
local replacementTorch = {
	id = 3303,
	visionRadial = {active = true, radius = 8},
	lightSourceRadial = {innerRadius = 480, outerRadius = 960},
}
second.torchItem = replacementTorch
tick(15)
assert(originalTorch.visionRadial.radius == 3 and not originalTorch.visionRadial.active,
	"replacing the torch did not restore the previous torch vision")
assert(replacementTorch.visionRadial.radius == 12,
	"replacing the torch did not apply the configured vision radius")
second.torchItem = originalTorch
tick(15)
assert(originalTorch.visionRadial.radius == 12 and originalTorch.visionRadial.active,
	"re-equipping the previous torch did not reapply the configured vision radius")
assert(replacementTorch.visionRadial.radius == 8 and replacementTorch.visionRadial.active,
	"replacing the torch again did not restore its original vision")

config = config .. "\nvisionRadius=0"
tick(15)
assert(first.visionRadial.radius == 4, "disabling vision did not restore radial vision")
assert(second.torchItem.visionRadial.radius == 3,
	"disabling vision did not restore the torch's native vision radius")
assert(not second.torchItem.visionRadial.active,
	"disabling vision did not restore the torch's original vision state")
assert(second.visionRaycast.radius == 3, "disabling vision did not restore raycast radius")
assert(second.torchItem.lightSourceRadial.innerRadius == 320
	and second.torchItem.lightSourceRadial.outerRadius == 768,
	"disabling vision did not restore the torch light")
config = config .. "\nvisionRadius=7"
tick(15)
assert(first.visionRadial.radius == 7 and second.torchItem.visionRadial.radius == 7,
	"re-enabling vision did not update the native vision components")
assert(second.visionRaycast.radius == 3, "re-enabling vision changed an unsupported raycast field")
assert(second.torchItem.lightSourceRadial.innerRadius == 320
	and second.torchItem.lightSourceRadial.outerRadius == 768,
	"re-enabling vision changed the torch illumination")
config = config .. "\nvisionRadius=21"
tick(15)
assert(first.visionRadial.radius == 20 and second.torchItem.visionRadial.radius == 20,
	"vision radius above the safe maximum was not clamped")
assert(second.torchItem.lightSourceRadial.innerRadius == 320
	and second.torchItem.lightSourceRadial.outerRadius == 768,
	"maximum vision radius changed torch illumination")

-- Item requests wait for a playable entity, then deploy every familiar once.
local familiarCases = {
	{"familiar_dove", "FamiliarDove", "FollowerDove"},
	{"familiar_ice_spirit", "FamiliarIceSpirit", "FollowerSnowbro"},
	{"familiar_shopkeeper", "FamiliarShopkeeper", "FollowerShopkeeper"},
	{"familiar_shield", "FamiliarShield", "FollowerShield"},
	{"familiar_rat", "FamiliarRat", "FollowerRat"},
}
players = {}
config = config .. "\nitemRequest=familiar_dove\nitemRequestId=20"
tick(15)
assert(grantCount("FamiliarDove") == 0,
	"summon item was consumed while no player entity existed")
players = {first, second, missingMaxHealth}
for index, familiarCase in ipairs(familiarCases) do
	local requestId, entityType, followerType = familiarCase[1], familiarCase[2], familiarCase[3]
	config = config .. string.format("\nitemRequest=%s\nitemRequestId=%d", requestId, 19 + index)
	tick(15)
	assert(grantedItem.name == entityType and grantCount(entityType) == 1,
		"familiar item was not granted exactly once: " .. requestId)
	assert(createdFollowers[index] and createdFollowers[index].followerType == followerType,
		"familiar item was granted but not deployed: " .. requestId)
	assert(consumedItems[index] == entityType,
		"deployed familiar token was not consumed: " .. requestId)
	tick(15)
	assert(grantCount(entityType) == 1 and #createdFollowers == index,
		"familiar deployment repeated: " .. requestId)
end

-- Failed familiar deployment is cleaned up, reported, and not replayed.
followerCreateFailures.FollowerDove = true
config = config .. "\nitemRequest=familiar_dove\nitemRequestId=30"
local doveGrantsBeforeFailure = grantCount("FamiliarDove")
local followersBeforeFailure = #createdFollowers
local consumedBeforeFailure = #consumedItems
tick(15)
assert(grantCount("FamiliarDove") == doveGrantsBeforeFailure + 1
	and #createdFollowers == followersBeforeFailure,
	"failed familiar deployment did not grant exactly one token")
assert(#consumedItems == consumedBeforeFailure + 1,
	"failed familiar deployment did not clean up its token")
assert(findReport("familiar deployment failed request=30"),
	"failed familiar deployment was not clearly reported")
tick(15)
assert(grantCount("FamiliarDove") == doveGrantsBeforeFailure + 1
	and #createdFollowers == followersBeforeFailure,
	"failed familiar grant repeated automatically")



-- Reproduce the renderPlayerHUD -> Health.getHearts -> objectGetHealthBar path.
do
	local original = {1, 2, 3}
	local hero = {id = 91, playableCharacter = true, health = {health = 12, maxHealth = 30}}
	local function draw(player)
		hudText, hudSprite = nil, nil
		local bar = {entity = player, hearts = original}
		callbacks.renderPlayerHUD.trainerBeginHealthHUD(player)
		callbacks.objectGetHealthBar.trainerCompactHealthHUD(bar)
		callbacks.renderPlayerHUD.trainerEndHealthHUD(player)
		return bar.hearts
	end
	assert(registeredOptions.renderPlayerHUD.trainerBeginHealthHUD.sequence < 0)
	assert(registeredOptions.renderPlayerHUD.trainerEndHealthHUD.sequence > 0)
	assert(#draw(hero) == 0 and hudText.text == "6 / 15" and hudText.slot[1] == 2)
	assert(hudSprite.element == "health" and hudSprite.slot[1] == 1)
	assert(hero.health.health == 12 and hero.health.maxHealth == 30)
	hero.health.maxHealth = 20
	assert(draw(hero) == original and not hudText and not hudSprite)
	hero.health.maxHealth = 18
	assert(draw(hero) == original and not hudText)
	hero.health.maxHealth = 20
	hero.cursedHealth = {health = 1}
	mirrorX = 1
	assert(#draw(hero) == 0 and hudText.text == "6.5 / 10.5" and hudText.slot[1] == 5)
	hero.cursedHealth = nil
	hero.health = {health = 1997, maxHealth = 1998}
	assert(#draw(hero) == 0 and hudText.text == "998.5 / 999")
	hero.killable = {dead = true}
	assert(#draw(hero) == 0 and hudText.text == "0 / 999")
	local world = {entity = hero, hearts = original}
	callbacks.objectGetHealthBar.trainerCompactHealthHUD(world)
	assert(world.hearts == original, "HUD change leaked to the world health bar")
	callbacks.renderPlayerHUD.trainerBeginHealthHUD(first)
	callbacks.objectGetHealthBar.trainerCompactHealthHUD(world)
	callbacks.renderPlayerHUD.trainerEndHealthHUD(first)
	assert(world.hearts == original, "HUD change leaked to another player")
	failDrawing = true
	assert(draw(hero) == original, "failed draw must leave the original bar visible")
	failDrawing = false
end

do
	assert(registeredOptions.itemConsume.trainerInfiniteConsumables.sequence < 0)
	assert(registeredOptions.inventoryHUDRenderSlot.trainerInfiniteConsumableLabel.sequence < 0)
	local function consume(item, holder)
		local ev = {item = item, holder = holder, amount = 1, last = true}
		callbacks.itemConsume.trainerInfiniteConsumables(ev)
		return ev
	end
	local function labels(item, holder)
		local ev = {item = item, holder = holder, labels = {}}
		callbacks.inventoryHUDRenderSlot.trainerInfiniteConsumableLabel(ev)
		return ev
	end
	first.inventory, second.inventory = {}, {}
	second.bombItem = {
		itemSlot = {name = "bomb"}, itemStack = {mergeKey = "BombInfinity", quantity = 9999999},
	}
	players = {first, second}
	tick(15)
	assert(not first.bombItem, "default must not supply bombs")
	assert(second.bombItem.itemStack.quantity == 1, "off must clear leftover infinite bombs")
	config = config .. "\ninfiniteBombs=1"
	loading = true
	tick(15)
	assert(not first.bombItem, "must not grant during loading")
	loading = false
	tick(30)
	local bomb = first.bombItem
	assert(bomb and grantCount("Bomb") == 1, "expected a single bomb for the empty slot")
	local used = consume(bomb, first)
	assert(used.amount == 0 and not used.last, "last bomb must be preserved")
	bomb.itemStack.quantity = 8
	assert(consume(bomb, first).amount == 0 and bomb.itemStack.quantity == 8)
	local hud = labels(bomb, first)
	assert(hud.showQuantity == false and #hud.labels == 1 and hud.labels[1].text == "∞")
	assert(consume(bomb, {}).amount == 1, "must not override enemies")
	local grenade = {itemSlot = {name = "action"}, itemStack = {mergeKey = "BombGrenade"}}
	assert(consume(grenade, first).amount == 0)
	local reusable = {itemSlot = {name = "action"}, itemStack = {quantity = 3}, itemStackQuantityLabelHUD = {}}
	assert(#labels(reusable, first).labels == 0, "action slot alone does not imply infinite uses")
	local food = {activeItemConsumable = {}, itemStack = {quantity = 2}, itemStackQuantityLabelHUD = {}}
	local scroll = {activeItemConsumable = {}}
	assert(consume(food, first).amount == 0 and labels(food, first).labels[1].text == "∞")
	assert(not consume(scroll, first).last and labels(scroll, first).labels[1].text == "∞")
	assert(#labels(scroll, {}).labels == 0)
	assert(consume({itemConsumeOnPickup = {}, activeItemConsumable = {}}, first).last)
	assert(consume(food, {}).last)
	assert(consume(second.bombItem, second).amount == 0, "toggle must cover native bombs too")
	second.bombItem.itemStack.quantity = 9999999
	config = config .. "\ninfiniteBombs=0"
	tick(15)
	assert(consume(food, first).amount == 1 and consume(scroll, first).last and #labels(scroll, first).labels == 0)
	assert(consume(bomb, first).amount == 1 and #labels(bomb, first).labels == 0)
	assert(bomb.itemStack.quantity == 8 and second.bombItem.itemStack.quantity == 1)
	first.bombItem = nil
	tick(15)
	assert(grantCount("Bomb") == 1, "switch off must not refill")
end

first.position={x=2,y=3}
players={first}
first.health={health=1,maxHealth=6}
config=config.."\nminHealthValue=1\nmaxHealthValue=15\nglobalVision=1\nworldRequest=boss:Deathmetal:1:0:3\nworldRequestId=15"
tick(15)
assert(first.health.health==2 and first.health.maxHealth==30)
assert(currentPerspective[1] and currentPerspective[2].position)
assert(not spawned and jumps[#jumps]==5 and findReport("worldResult=15:travel:5:2"))
floorNumber,actualBoss=5,2
tick(15)
assert(findReport("worldResult=15:arrived:5:2"))
floorNumber,actualBoss=3,0
config=config.."\nworldRequest=boss:King:0:0:1\nworldRequestId=150"
tick(15)
assert(findReport("worldResult=150:travel:5:3") and not spawned and route[5].boss==3)
floorNumber,actualBoss=5,3
tick(15)
assert(findReport("worldResult=150:arrived:5:3") and route[5].boss==2)
floorNumber,actualBoss=3,0
config=config.."\nworldRequest=boss:NextBoss:0:0:1\nworldRequestId=151"
tick(15)
assert(findReport("worldResult=151:travel:5:2") and not spawned)
floorNumber,actualBoss=5,2
tick(15)
floorNumber,actualBoss=3,0
local hit={entity=first,damage=50}
callbacks.objectTakeDamage.trainerMinimumLife(hit)
assert(hit.damage==0)
config=config.."\nworldRequest=wall:StoneWall:0:-1:1\nworldRequestId=16\nglobalVision=0"
tick(15)
assert(wall and wall[1]=="StoneWall" and wall[3]==2)
assert(not currentPerspective[1])
occupied = true
spawned = nil
config=config.."\nworldRequest=enemy:Bat:0:-1:2\nworldRequestId=17"
tick(15)
assert(not spawned, "occupied target must not be overwritten")
config=config.."\nworldRequest=enemy:Bat:0:0:2\nworldRequestId=18"
tick(15)
assert(spawned and spawned[1]=="Bat" and spawned[2]==4 and spawned[3]==3)
occupied = false
config=config.."\nworldRequest=wall:CatacombWall:0:0:2\nworldRequestId=1797585100849674600"
tick(15)
assert(wall[1]=="CatacombWall" and wall[2]==2 and wall[3]==1)
floorNumber = 1
callbacks.gameStateLevel.trainerRestoreTransitionCoins()
tick(15)
assert(first.health.health == 30)
first.health.health = 17
tick(15)
assert(first.health.health == 17)
floorNumber = 2
callbacks.gameStateLevel.trainerRestoreTransitionCoins()
tick(15)
assert(first.health.health == 17)
local session=require("necro.client.GameSession")
local jump=session.goToLevel
session.goToLevel=function() return false end
config=config.."\nworldRequest=boss:GoldenLute:0:0:1\nworldRequestId=200"
tick(15)
assert(findReport("worldResult=200:failed") and route[5].boss==2)
session.goToLevel=jump
config=config.."\nworldRequest=boss:Frankensteinway:0:0:1\nworldRequestId=201"
tick(15)
assert(route[5].boss==10 and findReport("worldResult=201:travel:5:10"))
floorNumber,actualBoss=5,10
tick(15)
assert(route[5].boss==2 and findReport("worldResult=201:arrived:5:10"))
print("trainer runtime tests passed")
