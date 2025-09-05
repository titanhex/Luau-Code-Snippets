--[[
    This Manager exists to handle simple currency alterations. Things like
    preventing negative currency, editing the player's datastore to update the
    currency, and reading currency and determining information about it.
    This includes Enums to handle Currencies by name.

    API:
        ** The API handles getting a currency type, returning a quantity of a
        currency type, and exchanging or altering a currency type.

        --TODO: EXPAND THE MERCHANT SHOP SLOTS
]]

--// SERVICES
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

--// MODULES
local DataManager = require(ServerScriptService.Server.Common.Controllers.DataManager)

--// CACHE
local ManagerCache: { [Player]: CurrencyManager } = {}

-- Represents a currency proxy object (e.g., CurrencyManager.Gold)
export type CurrencyAmount = {
	Name: string, -- Internal field to store the currency name
	Amount: number, -- The actual numerical value of the currency
	-- Other properties can be added here if the proxy table holds more data
} & CurrencyMetatable -- Inherits the metamethod types

-- Defines the shape of the metatable applied to each CurrencyAmount proxy
type CurrencyMetatable = {
	__add: (self: CurrencyAmount, other: number | CurrencyAmount) -> CurrencyAmount,
	__sub: (self: CurrencyAmount, other: number | CurrencyAmount) -> CurrencyAmount,
	__mul: (self: CurrencyAmount, other: number | CurrencyAmount) -> CurrencyAmount,
	__div: (self: CurrencyAmount, other: number | CurrencyAmount) -> CurrencyAmount,
	__idiv: (self: CurrencyAmount, other: number | CurrencyAmount) -> CurrencyAmount,
	__mod: (self: CurrencyAmount, other: number | CurrencyAmount) -> CurrencyAmount,
	__pow: (self: CurrencyAmount, other: number | CurrencyAmount) -> CurrencyAmount,
	__unm: (self: CurrencyAmount) -> number, -- Unary minus now returns a number

	__eq: (self: CurrencyAmount, other: number | CurrencyAmount) -> boolean,
	__lt: (self: CurrencyAmount, other: number | CurrencyAmount) -> boolean,
	__le: (self: CurrencyAmount, other: number | CurrencyAmount) -> boolean,

	__len: (self: CurrencyAmount) -> number, -- Length operator (#)
	__tostring: (self: CurrencyAmount) -> string, -- tostring() conversion
	__type: string, -- Custom type string for typeof()
}

-- Represents the main CurrencyManager table
export type CurrencyManager = typeof(setmetatable(
	{} :: {
		Player: Player,
		_playerData: { [string]: any }, -- Internal reference to the player's full data table
	},
	{} :: {
		__index: (self: CurrencyManager, key: string) -> CurrencyAmount | any, -- For `CurrencyManager.Gold`
		__newindex: (self: CurrencyManager, key: string, value: number | CurrencyAmount | any) -> nil, -- For `CurrencyManager.Gold = 10`
	}
))

local CurrencyService = {
	Type = {
		Gold = {
			Name = "Gold",
		},
		Tokens = {
			Name = "Tokens",
		},
		Credits = {
			Name = "Credits",
		},
		FateDice = {
			Name = "Fate Dice",
		},
		TraitCrystals = {
			Name = "Trait Crystals",
		},
	},
}

--// CURRENCY SERVICE
function CurrencyService.GetManagerFromPlayer(player: Player): CurrencyManager
	return ManagerCache[player]
end

function CacheNewCurrencyManager(player: Player): CurrencyManager
	-- Load player data using DataManager.GetData.
	-- Assuming DataManager.GetData returns the full player data table (e.g., {Gold = 5, Inventory = {}, Quests = {}})
	-- If no data exists, initialize with an empty table.
	local playerData = DataManager.GetData(player) or {}

	-- Player-specific currency proxies. These proxies will directly interact with the 'playerData' table.
	local _playerCurrencyProxies = {}

	-- Define the single metatable for this player's CurrencyAmount objects.
	-- This metatable closes over 'playerData' and 'player' to enable data persistence.
	local _playerCurrencyProxyMeta: CurrencyMetatable = nil

	_playerCurrencyProxies = {

		__index = function(self, key)
			-- 'self' here refers to the specific proxy table (e.g., _playerCurrencyProxies.Gold)
			local currencyName = self.Name

			if key == "Amount" then
				-- Return the actual amount from the player's data table.
				-- Initialize to 0 if the currency doesn't exist in playerData yet.
				return playerData[currencyName] or 0
			else
				-- For other keys, return raw value from the proxy table itself.
				return rawget(self, key)
			end
		end,

		__newindex = function(self, key, value)
			local currencyName = self.Name

			if key == "Amount" and typeof(value) == "number" then
				-- Update the amount directly in the player's data table.
				playerData[currencyName] = value
				-- Add warning if the new amount is negative
				if playerData[currencyName] < 0 then
					warn(debug.traceback(self.Name .. " was set to a negative value: " .. playerData[currencyName], 2))
				end
				-- Save the entire playerData table back to the DataManager after modification.
				-- Assuming DataManager.Write takes the player object and the data table.
				DataManager.Write(player, playerData)
			else
				-- For other keys, allow normal rawset on the proxy table.
				rawset(self, key, value)
			end
		end,

		-- --- Arithmetic Metamethods for the Proxy ---
		-- These now operate on the currency's Amount directly within 'playerData' and trigger a save.
		__add = function(self, other)
			local currencyName = self.Name
			local valueToAdd = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			local currentAmount = playerData[currencyName] or 0
			local newAmount = currentAmount + valueToAdd
			if newAmount < 0 then
				warn(debug.traceback(self.Name .. " changed to a negative value!", 2))
			end
			playerData[currencyName] = math.max(0, newAmount)
			DataManager.Write(player, playerData) -- Save after modification
			return self -- Return the proxy itself for chaining
		end,

		__sub = function(self, other)
			local currencyName = self.Name
			local valueToSubtract = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			local currentAmount = playerData[currencyName] or 0
			local newAmount = currentAmount - valueToSubtract
			if newAmount < 0 then
				warn(debug.traceback(self.Name .. " changed to a negative value!", 2))
			end
			playerData[currencyName] = math.max(0, newAmount)
			DataManager.Write(player, playerData) -- Save after modification
			return self
		end,

		__mul = function(self, other)
			local currencyName = self.Name
			local valueToMultiply = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			local currentAmount = playerData[currencyName] or 0
			local newAmount = currentAmount * valueToMultiply
			if newAmount < 0 then
				warn(debug.traceback(self.Name .. " changed to a negative value!", 2))
			end
			playerData[currencyName] = math.max(0, newAmount)
			DataManager.Write(player, playerData) -- Save after modification
			return self
		end,

		__div = function(self, other)
			local currencyName = self.Name
			local valueToDivide = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			if valueToDivide == 0 then
				warn("Attempted to divide Currency '" .. currencyName .. "' by 0. Amount unchanged.")
				return self
			end
			local currentAmount = playerData[currencyName] or 0
			local newAmount = currentAmount / valueToDivide
			if newAmount < 0 then
				warn(debug.traceback(self.Name .. " changed to a negative value!", 2))
			end
			playerData[currencyName] = math.max(0, newAmount)
			DataManager.Write(player, playerData) -- Save after modification
			return self
		end,

		__idiv = function(self, other)
			local currencyName = self.Name
			local valueToIntegerDivide = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			if valueToIntegerDivide == 0 then
				warn("Attempted to integer divide Currency '" .. currencyName .. "' by 0. Amount unchanged.")
				return self
			end
			local currentAmount = playerData[currencyName] or 0
			local newAmount = currentAmount // valueToIntegerDivide
			if newAmount < 0 then
				warn(debug.traceback(self.Name .. " changed to a negative value!", 2))
			end
			playerData[currencyName] = math.max(0, newAmount)
			DataManager.Write(player, playerData) -- Save after modification
			return self
		end,

		__mod = function(self, other)
			local currencyName = self.Name
			local valueToModulo = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			if valueToModulo == 0 then
				warn("Attempted to modulo Currency '" .. currencyName .. "' by 0. Amount unchanged.")
				return self
			end
			local currentAmount = playerData[currencyName] or 0
			local newAmount = currentAmount % valueToModulo
			if newAmount < 0 then
				warn(debug.traceback(self.Name .. " changed to a negative value!", 2))
			end
			playerData[currencyName] = math.max(0, newAmount)
			DataManager.Write(player, playerData) -- Save after modification
			return self
		end,

		__pow = function(self, other)
			local currencyName = self.Name
			local exponent = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			local currentAmount = playerData[currencyName] or 0
			local newAmount = currentAmount ^ exponent
			if newAmount < 0 then
				warn(debug.traceback(self.Name .. " changed to a negative value!", 2))
			end
			playerData[currencyName] = math.max(0, newAmount)
			DataManager.Write(player, playerData) -- Save after modification
			return self
		end,

		__unm = function(self) -- Unary minus (e.g., -myCurrency)
			local currencyName = self.Name
			-- Return the negative numerical value directly.
			return -(playerData[currencyName] or 0)
		end,

		-- --- Comparison Metamethods for the Proxy ---
		__eq = function(self, other): boolean
			local currencyName = self.Name
			local valueToCompare = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			return (playerData[currencyName] or 0) == valueToCompare
		end,

		__lt = function(self, other): boolean
			local currencyName = self.Name
			local valueToCompare = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			return (playerData[currencyName] or 0) < valueToCompare
		end,

		__le = function(self, other): boolean
			local currencyName = self.Name
			local valueToCompare = (typeof(other) == "table" and getmetatable(other) == _playerCurrencyProxyMeta)
					and other.Amount
				or other
			return (playerData[currencyName] or 0) <= valueToCompare
		end,

		-- --- Other Metamethods for the Proxy ---
		__len = function(self): number
			local currencyName = self.Name
			return playerData[currencyName] or 0
		end,

		__tostring = function(self): string
			local currencyName = self.Name
			return tostring(playerData[currencyName] or 0)
		end,

		__type = "Currency", -- Type string for typeof()
	}

	-- Create and set metatables for each individual player-specific currency proxy
	for _, currencyType in CurrencyService.Type do
		_playerCurrencyProxies[currencyType.Name] = { Name = currencyType.Name } -- Store the name in the proxy
		setmetatable(_playerCurrencyProxies[currencyType.Name], _playerCurrencyProxyMeta)
	end

	local self = {
		Player = player,
		_playerData = playerData, -- Store a reference to the player's full data table within the manager
	}

	-- Apply a metatable to the CurrencyManager itself
	-- This allows __index and __newindex to intercept access to CurrencyManager.Gold
	local currencyManagerMeta = {

		-- What happens when a key is *read* from CurrencyManager (e.g., CurrencyManager.Gold)
		-- selene: allow(shadowing)
		__index = function(self, key)
			-- Check if the key is one of our managed currencies
			local currencyType = CurrencyService.Type[key]
			if currencyType then
				return _playerCurrencyProxies[currencyType.Name] -- Return the correct player-specific proxy for that currency
			end
			-- If not a managed currency, try to return a raw value from CurrencyManager
			return rawget(self, key)
		end,

		-- What happens when a key is *written* to CurrencyManager (e.g., CurrencyManager.Gold = 15)
		-- selene: allow(shadowing)
		__newindex = function(self, key, value)
			-- Check if the key is one of our managed currencies
			for _, currencyType in CurrencyService.Type do
				if key == currencyType.Name then
					local actualValue = value
					-- If the value being assigned is another currency proxy, use its Amount
					if typeof(value) == "table" and getmetatable(value) == _playerCurrencyProxyMeta then
						actualValue = value.Amount
					end

					-- This is a top-level assignment to a currency (e.g., CurrencyManager.Gold = 15 or CurrencyManager.Gold = CurrencyManager.Gold + 5)
					if typeof(actualValue) == "number" then
						-- Route assignment to the proxy's Amount property.
						-- This will trigger the proxy's __newindex, which then handles updating 'playerData' and saving.
						_playerCurrencyProxies[currencyType.Name].Amount = actualValue
					else
						-- If attempting to assign a non-number (or non-proxy) to a currency's top-level key
						error(
							"Attempt to overwrite CurrencyManager."
								.. currencyType.Name
								.. " with a non-number or non-currency type. Use CurrencyManager."
								.. currencyType.Name
								.. ".Amount = X instead."
						)
					end
					return -- Handled the assignment, exit
				end
			end

			-- If it's not a managed currency, allow normal rawset on the CurrencyManager instance itself
			rawset(self, key, value)
		end,
	}

	setmetatable(self, currencyManagerMeta)

	ManagerCache[player] = self

	print("MANAGED CACHE:", player, ManagerCache)

	return self :: CurrencyManager
end

-- Hook into player removal to clean up cache
Players.PlayerRemoving:Connect(function(player)
	-- It's good practice to save data one last time when a player leaves,
	-- though DataManager should handle this on its own as well.
	-- If there are pending writes, this ensures they are processed.
	local manager = ManagerCache[player]
	if manager and manager._playerData then
		DataManager.Write(player, manager._playerData)
	end
	ManagerCache[player] = nil
end)

-- Hook into player removal to clean up cache
Players.PlayerAdded:Connect(function(player)
	-- It's good practice to save data one last time when a player leaves,
	-- though DataManager should handle this on its own as well.
	-- If there are pending writes, this ensures they are processed.
	CacheNewCurrencyManager(player)
end)

return CurrencyService --:: CurrencyService
