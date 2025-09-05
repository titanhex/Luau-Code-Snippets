--!strict

--[[
	A Weapon Controller should be comprised of a few things:
	
	When a Weapon is being Fired
	When a Weapon stops being Fired
	
	Loading and Unloading the Weapon Data

	A Weapon should be comprised of a few things:
	
	Stats
	Trigger Type
	Shoot Function
	Stop Shoot Function
	
	The Weapon Controller uses Weapon structs to determine how the weapon controller should behave.
]]

--// SERVICES
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

--// FOLDERS
local Utility = ReplicatedStorage.Utility

--// MODULES

--local shoot = require(script.Shoot)
local ByteNet = require(ReplicatedStorage.Managers.ByteNet)
local Signal = require(ReplicatedStorage.Utility.Signal)
local WeaponLoader = require(script.WeaponLoaderClient)
local SkinLoader = require(ReplicatedStorage.SkinLoader)
local WeaponBytenet = require(ReplicatedStorage.Packets.Weapon)
local Constants = require(ReplicatedStorage.CharacterSystem.WeaponSystem.Constants)

--// FUNCTION MODULES
local laserBeamEffect= require(Utility.laserBeamEffect)
local disconnectAndClear = require(Utility.disconnectAndClear)
local simpleParticleBurst = require(Utility.simpleParticleBurst)
local simpleParticleTimed = require(Utility.simpleParticleTimed)
local playSoundFromSource = require(Utility.playSoundFromSource)
local canFireWeapon = require(Utility.canFireWeapon)

--// TABLES
local Weapons = {}

--// MISC
local Player = game.Players.LocalPlayer
local Cam = workspace.CurrentCamera

local Mouse = game.Players.LocalPlayer:GetMouse()

--// DATA STRUCT
local WeaponController: Constants.WeaponController = {
	--// OWNER PROPERTIES
	Owner = game.Players.LocalPlayer,
	Character = game.Players.LocalPlayer.Character,

	--// EVENT BUS SIGNALS
	Fired = Signal.new(),
	FireEnded = Signal.new(),
	WeaponEquipped = Signal.new(),
	WeaponUnequipped = Signal.new(),

	--// WEAPON TABLE
	Weapon = nil,
}

--TODO: Make Weapon Controller properly detect when a wepaon is equipped to the Weapon Controller.

--// MAID FUNCTION
local function CleanUpWeapon(weapon: Constants.Weapon)
	disconnectAndClear(weapon.Connections)
	Weapons[weapon.Tool] = nil
end

local function GetOwnerOfTool(tool: Instance): Player | nil
	local toolModel = tool:FindFirstAncestorOfClass("Model")
	if toolModel then
		return game.Players:GetPlayerFromCharacter(toolModel)
	end
	return tool:FindFirstAncestorWhichIsA("Player")
end

--// TAG RECOGNITION
CollectionService:GetInstanceAddedSignal("Weapon"):Connect(function(object: Instance)
	local weaponType = object:GetAttribute("WeaponType")
	local handle = object:FindFirstChild("Handle")
	local toolOwner = GetOwnerOfTool(object)

	if object:IsA("Tool") and weaponType and WeaponLoader[weaponType] and handle then
		--Register the object as a Weapon
		local weapon: Constants.Weapon

		weapon = {
			Owner = toolOwner,
			Tool = object,

			Muzzle = handle:FindFirstChild("Muzzle") :: Attachment,

			Stats = table.clone(WeaponLoader[weaponType].Stats) :: WeaponLoader.WeaponStats,
			ViewModel = WeaponLoader[weaponType].ViewModel,
			WeaponType = weaponType,
			Cooldown = 0,

			Connections = {
				object.Equipped:Connect(function(mouse: Mouse) 
					WeaponController.WeaponEquipped:Fire(weapon)
				end),
				object.Unequipped:Connect(function()
					WeaponController.Weapon = nil
					WeaponController.WeaponUnequipped:Fire(WeaponController)
				end),
				object.Activated:Connect(function() 
					WeaponLoader[weaponType].Shoot(WeaponController)
				end),
				object.Deactivated:Connect(function()
					WeaponLoader[weaponType].ShootEnd(WeaponController)
				end),
				object.AncestryChanged:Connect(function(child: Instance, parent: Instance) 
					local player = game.Players:GetPlayerFromCharacter(object.Parent)
					--Resets the Weapon in the Weapon Controller
					--Sets the Player found to the weapon owner
					if player ~= weapon.Owner then
						weapon.Owner = player
						if player then
							SkinLoader:LoadSkin(weapon, player)
						end
					end
					if WeaponController.Owner == player then
						WeaponController.Weapon = weapon
					elseif WeaponController.Weapon == weapon and player == nil then
						WeaponController.Weapon = nil
					end
				end)
			},

			FlashParticles = WeaponLoader[weaponType].FlashParticles,
			HitParticles = WeaponLoader[weaponType].HitParticles,
			Beam = WeaponLoader[weaponType].Beam,

			HitSounds = WeaponLoader[weaponType].HitSounds,
			FireSound = WeaponLoader[weaponType].FireSound,
		}

		Weapons[object] = weapon

		if weapon.Owner then
			SkinLoader:LoadSkin(weapon, weapon.Owner)
		end
	end
end)

CollectionService:GetInstanceRemovedSignal("Weapon"):Connect(function(object: Instance)
	if object:IsA("Tool") then
		local weapon: Constants.Weapon = Weapons[object]
		if weapon then
			CleanUpWeapon(weapon)
		end
	end
end)

function MakeMuzzleFlash(weapon: Constants.Weapon)
	if weapon then
		for _, particleTemplate in weapon.FlashParticles do
			playSoundFromSource(weapon.FireSound, weapon.Muzzle)
			simpleParticleBurst(particleTemplate, weapon.Muzzle.CFrame, weapon.Muzzle)
		end
	end
end

WeaponController.Fired:Connect(function(weaponController: Constants.WeaponController) 
	MakeMuzzleFlash(weaponController.Weapon :: Constants.Weapon)
end)

--// BYTENET REMOTES
WeaponBytenet.hit.listen(function(data: { hitFrame: CFrame, tool: Tool, playType: string, targetType: string }, player: Player?) 
	local weapon: Constants.Weapon = Weapons[data.tool]
	local hitParticles: {BasePart} = weapon.HitParticles[data.targetType] or weapon.HitParticles["Default"]
	local hitSounds = weapon.HitSounds[data.targetType]

	if data.playType == "Burst" then
		for _, particleTemplate in hitParticles do
			simpleParticleBurst(particleTemplate, CFrame.lookAlong(data.hitFrame.Position, data.hitFrame.LookVector))
		end
	elseif data.playType == "Timed" then
		--TODO: Make a string parse that takes a number from the Timed string and reads it.
		for _, particleTemplate in hitParticles do
			simpleParticleTimed(particleTemplate, CFrame.lookAlong(data.hitFrame.Position, data.hitFrame.LookVector), 1, nil)
		end
	end

	if weapon.HitSounds then
		local hitAttachment = Instance.new("Attachment")
		-- TODO: Detect Material hit
		local hitSound = hitSounds or weapon.HitSounds["Default"]
		hitAttachment.Parent = workspace.Terrain
		hitAttachment.WorldCFrame = data.hitFrame
		playSoundFromSource(hitSound, hitAttachment)
		Debris:AddItem(hitAttachment, hitSound.TimeLength)
	end

	if weapon.Beam then
		laserBeamEffect(weapon.Beam, weapon.Muzzle.WorldPosition, data.hitFrame.Position)
	end
end)

WeaponBytenet.shoot.listen(function(data: { hitFrame: CFrame, tool: Tool, targetType: string }, player: Player?)
	local weaponData: Constants.Weapon = Weapons[data.tool]
	-- TODO: If this comes from the player, make sure it uses the viewmodel of the shooting player.
	-- Make it into a function that will play for the player, then send a signal and send to all who are not the player on their clients.
	MakeMuzzleFlash(weaponData)
end)

WeaponBytenet.shootEmpty.listen(function(data: {tool: Tool}, player: Player?)
	local weaponData: Constants.Weapon = table.clone(Weapons[data.tool]) :: Constants.Weapon
	
	weaponData.Muzzle = WeaponController.Weapon.ViewModel:FindFirstChildWhichIsA("Model").PrimaryPart.Muzzle
	
	MakeMuzzleFlash(weaponData)
end)

return WeaponController
