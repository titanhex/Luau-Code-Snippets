--!strict

--** TODO: Use bindSoundToAnimationEvent in the track composition.

--// SERVICES
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--// MODULES
local Signal = require(ReplicatedStorage.Utility.Signal)

--// FUNCTION MODULES
local disconnectAndClear = require(game.ReplicatedStorage.Utility.disconnectAndClear)

--// EXPORT TYPE
export type AnimationManager = {
	Animator: Animator,
	Model: Model?,

	LoadedTracks: {[string]: AnimationTrack},
	TrackChannel: {[string]: AnimationTrack | {AnimationTrack}},

	StopAllTracks: (AnimationManager) -> (),
	AddTrack: (AnimationManager, track: Animation, trackName: string?) -> (AnimationTrack),
	PlayTrack: (AnimationManager, track: string | {string}, interupt: boolean?) -> (AnimationTrack?),
	StopTrack: (AnimationManager, track: string | {string}, blendTime: number?) -> (),
	IsPlaying: (AnimationManager, track: string | {string}) -> (boolean),
	AdjustTrackSpeed: (AnimationManager, track: string | {string}, newSpeed: number) -> (),
	AdjustTrackWeight: (AnimationManager, track: string | {string}, newWeight: number | {number}, fadeTime: number?) -> (),

	SetChannel: (AnimationManager, channelName: string, track: string | {string}, blendTime: number?) -> (),
	StopChannel: (AnimationManager, channelName: string, blendTime: number?) -> (),
	PlayChannel: (AnimationManager, channelName: string, blendTime: number?, weight: number?, speed: number?) -> (),
	GetTrackInChannel: (AnimationManager, channelName: string) -> (AnimationTrack?),
	GetTrack: (AnimationManager, track: string) -> AnimationTrack?,

	ReleaseAnimationManager: (AnimationManager) -> (),
}

--// LOCAL FUNCTIONS
local function GetTrackByName(animationManager: AnimationManager, trackName: string) : AnimationTrack?
	for name: string, track: AnimationTrack in animationManager.LoadedTracks do
		if name == trackName then
			return track
		end
	end
	return nil
end

local managers = {}

--// MODULE TABLE
local Manager = {

}

--// ANIMATION MANAGER SIGNALS
Manager.TrackPlayed = Signal.new()
Manager.TrackStopped = Signal.new()

Manager.OnReload = Signal.new()

local TrackSignals = {
	["OnReload"] = Manager.OnReload
}


--// ANIMATION MANAGER FUNCTIONS

--//	CHANNEL FUNCTIONS

--Play the Animation of a channel that's been set.
local function PlayChannel(animationManager: AnimationManager, channelName: string, blendTime: number?, weight: number?, speed: number?)
	if not animationManager.TrackChannel[channelName] then warn(`{script.Name}: No track loaded for channel {channelName}. {debug.traceback()}`) return end
	if type(animationManager.TrackChannel[channelName]) == "table" then
		for _, Track in animationManager.TrackChannel[channelName] :: {AnimationTrack} do
			--if Track.IsPlaying then continue end
			Track:Play(blendTime, weight, speed)
			Manager.TrackPlayed:Fire(animationManager, Track)
		end
	else
		local TrackToPlay = animationManager.TrackChannel[channelName] :: AnimationTrack
		TrackToPlay:Play(blendTime, weight, speed)
		Manager.TrackPlayed:Fire(animationManager, TrackToPlay)
	end
	
end

--Stop the Animation of a channel. This function yields if a blendtime is set.
local function StopChannel(animationManager: AnimationManager, channelName: string, blendTime: number?)
	assert(typeof(channelName) == "string", "Passed channel name "..tostring(channelName).." was not a string!")
	assert(animationManager.TrackChannel[channelName], "No track loaded into "..channelName)

	if type(animationManager.TrackChannel[channelName]) == "table" then
		for _, Track in animationManager.TrackChannel[channelName]  :: {AnimationTrack} do
			if not Track.IsPlaying then continue end
			Track:Stop(blendTime or 0)
			Manager.TrackStopped:Fire(animationManager, Track)
		end
	else
		local TrackToStop = animationManager.TrackChannel[channelName] :: AnimationTrack
		TrackToStop:Stop(blendTime or 0)
		Manager.TrackStopped:Fire(animationManager, TrackToStop)
	end
	
end

--Change the animation id of a channel in the Animate script of an AnimationManager. A blendtime of 0 will play the channel animation after loading.
local function SetChannel(animationManager: AnimationManager, channelName: string, trackName: string | {string}, blendTime: number?)
	assert(typeof(trackName) == "string" or typeof(trackName) == "table", "The sent value was not a string or table. ToString Value:"..tostring(trackName))
	--If there's a blend time, tween the animation out and then stop the track and restore its blend weight.
	if animationManager.TrackChannel[channelName] then
		StopChannel(animationManager, channelName, blendTime)
	end
	
	if type(trackName) == "table" then
		animationManager.TrackChannel[channelName] = {}
		
		for _, Track in trackName do
			local FoundTrack = GetTrackByName(animationManager, Track)
			if not FoundTrack then continue end
			table.insert(animationManager.TrackChannel[channelName] :: {AnimationTrack}, FoundTrack)
			if blendTime then
				animationManager:PlayChannel(channelName, blendTime)
			end
		end
	else
		local Track = GetTrackByName(animationManager, trackName)
		if Track then
			animationManager.TrackChannel[channelName] = Track
			if blendTime then
				animationManager:PlayChannel(channelName, blendTime)
			end
		end
	end
end

--//	TRACK FUNCTIONS

--Add a track to the Animation Manager.
local function AddTrack(animationManager: AnimationManager, animation: Animation, trackName: string?) : AnimationTrack
	local trackName = trackName or animation.Name
	local existingTrack = animationManager.LoadedTracks[trackName]

	if existingTrack then
		existingTrack:Stop()
		existingTrack:Destroy()
		Manager.TrackStopped:Fire(animationManager)
	end

	local success, message = pcall(function()
		animationManager.LoadedTracks[trackName] = animationManager.Animator:LoadAnimation(animation)
	end)

	if not success then
		if message == "Cannot load the AnimationClipProvider Service." then
			warn("Could not load the clips for "..animation.Name..". Did you forget to parent the Model to the workspace?")
		end
	end

	return animationManager.LoadedTracks[trackName]
end

--Stops all tracks from playing on a given AnimationManager.
local function StopAllTracks(animationManager: AnimationManager)
	for _, track in animationManager.Animator:GetPlayingAnimationTracks() do
		animationManager:StopTrack(track)
	end
end

--Plays a track on an animation manager. Option to interupt the channel its played on, before playing.
local function PlayTrack(animationManager: AnimationManager, track: {string} | string | Animation, willInterupt: boolean?, willRepeat: boolean?): AnimationTrack?
	if willInterupt then
		animationManager:StopAllTracks()
	end
	if type(track) == "table" then
		local trackList = track
		local randCount = math.random(1, #trackList)
		local randTrack = animationManager.LoadedTracks[trackList[randCount]]
		if randTrack then
			randTrack.Looped = willRepeat or randTrack.Looped
			randTrack:Play()
			Manager.TrackPlayed:Fire(animationManager, randTrack)
			return randTrack
		elseif RunService:IsStudio() and animationManager.Model then
			warn("No track found named", track," for", animationManager.Model.Name)
		end
	elseif type(track) == "string" then
		local foundTrack = GetTrackByName(animationManager, track)
		if foundTrack ~= nil then
			local trackSignal: typeof(Signal.new()) = TrackSignals["On"..foundTrack.Animation.Name]
			foundTrack.Looped = willRepeat or foundTrack.Looped
			foundTrack:Play()
			Manager.TrackPlayed:Fire(animationManager, foundTrack)
			if trackSignal then
				--Play the track signal if its found
				trackSignal:Fire(animationManager, foundTrack)
			end
			return foundTrack
		elseif RunService:IsStudio() and animationManager.Model then
			warn("No track found named", track," for", animationManager.Model.Name, debug.traceback())
		end
	end
	return nil
end

--Stops a track on an animation manager. Takes a string or table of tracks.
local function StopTrack(animationManager: AnimationManager, track: string | {string}, blendTime: number?)
	if type(track) == "table" then
		local trackList = track
		for _, trackName in trackList do
			for nameOfPlayingTrack, playingTrack in animationManager.LoadedTracks do
				if trackName == nameOfPlayingTrack then
					playingTrack:Stop(blendTime)
					Manager.TrackStopped:Fire(animationManager, playingTrack)
				end
			end
		end
	elseif type(track) == "string" then
		local foundTrack = GetTrackByName(animationManager, track)
		if foundTrack then
			foundTrack:Stop(blendTime)
			Manager.TrackStopped:Fire(animationManager, foundTrack)
		elseif RunService:IsStudio() and animationManager.Model then
			warn("No track found named", track," for", animationManager.Model.Name)
		end
	end
end

--//	UTILITY

--Checks if a particular Track is playing.
local function IsPlaying(animationManager: AnimationManager, track: {string} | string): boolean
	assert(typeof(track) == "string", tostring(track).." is not a track!")
	if type(track) == "table" then
		local trackList = track
		for _, track in trackList do
			for _, playingTrack in animationManager.Animator:GetPlayingAnimationTracks() do
				if track == playingTrack then
					return true
				end
			end
		end
		return false
	elseif type(track) == "string" and animationManager.LoadedTracks[track] then
		return animationManager.LoadedTracks[track].IsPlaying
	end
	return false
end

local function AdjustTrackSpeed(animationManager: AnimationManager, track: string | {string}, newSpeed: number)
	assert(typeof(track) == "string", tostring(track).." is not a track!")
	if type(track) == "table" then
		for TrackName, Track in animationManager.LoadedTracks do
			if not table.find(track, TrackName) then continue end
			Track:AdjustSpeed(newSpeed)
		end
	elseif type(track) == "string" and animationManager.LoadedTracks[track] then
		animationManager.LoadedTracks[track]:AdjustSpeed(newSpeed)
	end
end

local function AdjustTrackWeight(animationManager: AnimationManager, track: string | {string}, newWeight: number | {number}, fadeTime: number?)	
	assert(typeof(track) == "string" or typeof(track) == "table", tostring(track).." is not a track or table!")
	
	if not fadeTime then fadeTime = 0.1 end
	
	if type(track) == "table" then
		if type(newWeight) == "table" then
			if #newWeight ~= #track then
				warn(`{script.Name}: New weight table needs the same number of values as the track table. Skipping.`)
				return
			end
			for TrackName, Track in animationManager.LoadedTracks do
				local index = table.find(track, TrackName)
				if not index then continue end
				Track:AdjustWeight(newWeight[index], fadeTime)
			end
		else	
			for TrackName, Track in animationManager.LoadedTracks do
				local index = table.find(track, TrackName)
				if not index then continue end
				Track:AdjustWeight(newWeight, fadeTime)
			end
		end
	else
		if type(newWeight) == "table" then
			warn(`{script.Name}: Weight table passed into adjust weight with single target track. Skipping.`)
			return
		end
		if animationManager.LoadedTracks[track] then
			animationManager.LoadedTracks[track]:AdjustWeight(newWeight, fadeTime)
		end
	end
end

local function GetTrackInChannel(animationManager: AnimationManager, channelName: string): AnimationTrack
	return animationManager.TrackChannel[channelName]
end

local function GetTrack(animationManager: AnimationManager, trackName: string): AnimationTrack?
	return animationManager.LoadedTracks[trackName]
end

--// MANAGER FUNCTIONS

--Returns an animation manager associated with a model.
function Manager.GetAnimationManager(model: Model): AnimationManager
	return managers[model]
end

--Releases the stored animations and animator from the module table.
function Manager.ReleaseAnimationManager(model: Model)
	local manager: AnimationManager = managers[model]
	assert(managers[model], "No Animation Manager was found for:", model.Name)

	managers[manager.Model] = nil
	manager:StopAllTracks()
	for _, track in manager.LoadedTracks do
		track:Destroy()
	end
	disconnectAndClear(manager)
end

--Creates and returns a new Animation Manager for a given Animator. The model the Animator is in is bound to the AnimationManager.
function Manager.new(animator: Animator) : AnimationManager
	local model: Model = animator:FindFirstAncestorOfClass("Model") :: Model

	local self: AnimationManager = {
		Animator = animator,
		Model = model,

		LoadedTracks = {},
		TrackChannel = {},

		StopAllTracks = StopAllTracks,
		AddTrack = AddTrack,
		PlayTrack = PlayTrack,
		StopTrack = StopTrack,
		IsPlaying = IsPlaying,
		AdjustTrackSpeed = AdjustTrackSpeed,
		AdjustTrackWeight = AdjustTrackWeight,
		SetChannel = SetChannel,
		StopChannel = StopChannel,
		PlayChannel = PlayChannel,
		GetTrackInChannel = GetTrackInChannel,
		GetTrack = GetTrack,
		
		--Releases the stored animations and animator from the module table.
		ReleaseAnimationManager = function(self: AnimationManager)
			managers[self.Model] = nil
			self:StopAllTracks()
			for _, track in self.LoadedTracks do
				track:Destroy()
			end
			disconnectAndClear(self)
			setmetatable(self, nil)
		end,
	}

	--if model and model:FindFirstChild("Animate") then
	--	for _, child in model.Animate:GetChildren() do
	--		if child:IsA("StringValue") and #child:GetChildren() > 0 then
	--			self.TrackChannel[child.Name] = child:FindFirstChildWhichIsA("Animation")
	--		end
	--	end
	--else
	if model then
		Instance.new("Folder", model).Name = "Animate"
	else
		error("No model found for the Animator!")
	end

	managers[model] = self

	-- Technically this signal should be destroyed with the model.
	--[[animator.AncestryChanged:Connect(function(child: Instance, parent: Instance) 
		if parent == nil then
			self:ReleaseAnimationManager()
		end
	end)]]

	return self
end

export type Manager = typeof(Manager)

return Manager
