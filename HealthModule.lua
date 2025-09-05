--!strict
--// Type Declarations
export type HealthData = {
	Model: Model,
	Humanoid: Humanoid,
	
	Defense: number,
	DefenseType: string,
	HealthStatus: string,
	RegenerationFactor: number,
	
	Connections: {RBXScriptConnection},
	
	Damage: {
		Amount: number,
		Type: string,
		Info: {} | nil,
	},
	Heal: {
		Amount: number,
		Info: {},
		Factor: number
	},
	SetHealAmount: (amount: number) -> (),
	GetHealAmount: () -> (number),
	SetHealInfo: (info: {}) -> (),
	GetHealInfo: () -> ({}),
	SetHealFactorAmount: (factor: number) -> (),
	GetHealFactorAmount: () -> (number),
	SetDamageAmount: (amount: number) -> (),
	GetDamageAmount: () -> (number),
	SetDamageInfo: (info: {any} | nil) -> (),
	GetDamageInfo: () -> ({any} | nil),
	SetDamageType: (damageType: string) -> (),
	GetDamageType: () -> (string),
	TakeDamage: (damageAmount: number, damageType: string, info: {} | nil) -> (),
	HealDamage: (healAmount: number, info: {any}) -> (),
	EvaluateHealth: (amount: number) -> (),
	CheckForDeath: () -> (boolean)
}

--// Constants
local ARMOR_FACTOR = 0.06

--// Services
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

--// Modules
local Constants = require(ReplicatedStorage.Gameplay.Constants)
local Signal = require(ReplicatedStorage.Utility.Signal)

local disconnectAndClear = require(ReplicatedStorage.Utility.disconnectAndClear)

--// Misc
local Data = {}

--// Main Module
local HealthModule = {
	Events = {
		Death = Signal.new(),
		Hit = Signal.new()
	},
	DamageEvents = {
		Before = Signal.new(),
		Calculate = Signal.new(),
		After = Signal.new()
	},
	HealEvents = {
		Before = Signal.new(),
		Calculate = Signal.new(),
		After = Signal.new()
	},
	HealthStates = {
		Undamaged = "Undamaged",
		Healthy = "Healthy",
		Hurt = "Hurt",
		Dying = "Dying"
	}
}

--// Local Functions
local function CleanUp(healthData: HealthData)
	Data[healthData.Model] = nil
	disconnectAndClear(healthData.Connections)
end

--// ** Events
local function OnDeath(healthData: HealthData)
	CleanUp(healthData)
end

--// ** Heal Events
local function BeforeHeal(healthData: HealthData)
	healthData.SetHealAmount(healthData.Heal.Amount * healthData.Heal.Factor)
end
local function HealDamage(healthData: HealthData)
	healthData.Humanoid.Health += healthData.Heal.Amount
end
local function AfterHeal(healthData: HealthData)

end

--// ** Damage Events
local function BeforeDamage(healthData: HealthData)
	local armorRating = 0
	if healthData.Defense >= 0 then
		armorRating = ((healthData.Defense)*ARMOR_FACTOR)/(1+ARMOR_FACTOR*(healthData.Defense))
	else
		armorRating = 2-(1-ARMOR_FACTOR)^(-healthData.Defense)
	end
	
	armorRating *= Constants.TypeAffinity[healthData.Damage.Type][healthData.DefenseType]
	healthData.SetDamageAmount(healthData.Damage.Amount - healthData.Damage.Amount*armorRating)
end
local function DealDamage(defenderData: HealthData)
	defenderData.Humanoid:TakeDamage(defenderData.Damage.Amount)
	HealthModule.Events.Hit:Fire(defenderData)
	--HealDamage(defenderData)
end
local function AfterDamage(healthData: HealthData)
	
end

--// Misc
local Arenas = CollectionService:GetTagged("Arena")

--// Signal Connections
HealthModule.Events.Death:Connect(OnDeath)

HealthModule.DamageEvents.Before:Connect(BeforeDamage)
HealthModule.DamageEvents.Calculate:Connect(DealDamage)
HealthModule.DamageEvents.After:Connect(AfterDamage)

HealthModule.HealEvents.Before:Connect(BeforeHeal)
HealthModule.HealEvents.Calculate:Connect(HealDamage)
HealthModule.HealEvents.After:Connect(AfterHeal)

--// Main Module Methods
function HealthModule.GetData(model: Model): HealthData
	return Data[model]
end

function HealthModule.new(model: Model)
	local self: HealthData = {
		Model = model,
		Humanoid = model:WaitForChild("Humanoid") :: Humanoid
	} :: HealthData
	
	--** Applies Champion to Champion Models
	if game.Players:GetPlayerFromCharacter(model) then
		model:SetAttribute("DefenseType", "Champion")
	end
	model:SetAttribute("HealthStatus", "Undamaged")
	
	--// Parameters from Attributes
	self.RegenerationFactor = model:GetAttribute("RegenerationFactor") or 1
	self.Defense = model:GetAttribute("Defense") or 0
	self.HealthStatus = "Undamaged"
	self.DefenseType = model:GetAttribute("DefenseType") or "Unarmored"
	
	--// Parameter updates on Attribute updates
	self.Connections = {
		model:GetAttributeChangedSignal("RegenerationFactor"):Connect(function(...: any) 
			self.RegenerationFactor = model:GetAttribute("RegenerationFactor") or 1
		end),
		model:GetAttributeChangedSignal("Defense"):Connect(function(...: any) 
			self.RegenerationFactor = model:GetAttribute("Defense") or 1
		end),
		model:GetAttributeChangedSignal("HealthStatus"):Connect(function(...: any) 
			self.RegenerationFactor = model:GetAttribute("HealthStatus") or "Unknown"
		end),
		model:GetAttributeChangedSignal("DefenseType"):Connect(function(...: any) 
			self.RegenerationFactor = model:GetAttribute("DefenseType") or "Unarmored"
		end)
	}

	Data[model] = self

	--// Data Collections
	self.Damage = {Amount = 0, Type = "", Info = {}}
	self.Heal = {Amount = 0, Info = {}, Factor = 1}

	--// Functions
	function self.SetHealAmount(amount: number)
		self.Heal.Amount = amount
	end
	function self.GetHealAmount(): number
		return self.Heal.Amount * self.GetHealFactorAmount()
	end
	----
	function self.SetHealInfo(info: {})
		self.Heal.Info = info
	end
	function self.GetHealInfo(): {}
		return self.Heal.Info
	end
	----
	function self.SetHealFactorAmount(amount: number)
		self.Heal.Factor = amount
	end
	function self.GetHealFactorAmount(): number
		return self.Heal.Factor
	end
	----
	function self.SetDamageAmount(amount: number)
		self.Damage.Amount = amount
	end
	function self.GetDamageAmount(): number
		return self.Damage.Amount
	end
	---
	function self.GetDamageInfo(): {} | nil
		return self.Damage.Info
	end
	function self.SetDamageInfo(info: {} | nil)
		self.Damage.Info = info
	end
	---
	function self.SetDamageType(damageType: string)
		self.Damage.Type = damageType
	end
	function self.GetDamageType(): string
		return self.Damage.Type
	end

	--These functions serve to alter the HP of the target.
	function self.TakeDamage(damageAmount: number, damageType: string, info: {} | nil)
		assert(Constants.TypeAffinity[damageType], "Not a valid damage type: "..tostring(damageType))
		self.SetDamageAmount(damageAmount)
		self.SetDamageType(damageType)
		self.SetDamageInfo(info)

		HealthModule.DamageEvents.Before:Fire(self)
		HealthModule.DamageEvents.Calculate:Fire(self)
		HealthModule.DamageEvents.After:Fire(self)
	end

	function self.HealDamage(healAmount: number, info: {})
		self.SetHealAmount(healAmount)
		self.SetHealInfo(info)

		HealthModule.HealEvents.Before:Fire(self)
		HealthModule.HealEvents.Calculate:Fire(self)
		HealthModule.HealEvents.After:Fire(self)
	end

	function self.EvaluateHealth(amount: number)
		local percent = amount/self.Humanoid.MaxHealth
		local status = "Healthy" -- Default
		if amount <= 0 then
			status = "Dead"
			if self.HealthStatus ~= status then -- Only set if changed
				model:SetAttribute("HealthStatus", status)
				HealthModule.Events.Death:Fire(self)
				return
			end
		elseif percent < 0.33 then
			status = "Critical"
		elseif percent < 0.66 then
			status = "Wounded"
		elseif percent < 1 then
			status = "Healthy"
		elseif percent == 1 then
			status = "Undamaged"
		end

		if self.HealthStatus ~= status then
			model:SetAttribute("HealthStatus", status)
		end
	end

	table.insert(self.Connections, self.Humanoid.HealthChanged:Connect(self.EvaluateHealth))
	table.insert(self.Connections, self.Model.AncestryChanged:Connect(function(child: Instance, parent: Instance) 
		if parent == nil and (next(self) ~= nil) then
			CleanUp(self)
		end
	end))
	
	return self
end

local HealthRegenerationConnection = RunService.Stepped:Connect(function(timeOf, deltaTime)
	for _, arena in Arenas do
		local Duration = arena.Data.RoundDuration.Value
		for _, character in arena.Characters:GetChildren() do
			if character:IsA("Model") then
				local healthData: HealthData = HealthModule.GetData(character)
				local humanoid = character.Humanoid
				if healthData then
					if humanoid.Health < humanoid.MaxHealth and humanoid.Health > 0 then
						local healAmount = humanoid.MaxHealth * healthData.RegenerationFactor * deltaTime / Duration
						humanoid.Health += healAmount--*deltaTime*60
					end
				else
					--NO DATA
				end
			end
		end
	end
end)

--This connection must be able to be re-established if need be. Ensure it is with a simplistic setup like this.

return HealthModule
