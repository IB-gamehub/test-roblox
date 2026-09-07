--!strict

local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")

type Cue = { id: string, volume: number, speed: number, jitter: boolean? }
type Voice = { sound: Sound, started: number }
local Cues: { [string]: Cue } = {
	Button = { id = "16480568148", volume = 0.34, speed = 1.1 },
	Swap = { id = "9120709477", volume = 0.18, speed = 1.15, jitter = true },
	Invalid = { id = "87519554692663", volume = 0.22, speed = 1 },
	Match3 = { id = "9116394545", volume = 0.38, speed = 1 },
	MatchLong = { id = "9116394545", volume = 0.48, speed = 1.12 },
	Cascade = { id = "9116394545", volume = 0.45, speed = 1 },
	-- Disabled until a suitable landing sound is supplied; empty IDs allocate no voices.
	Landing = { id = "", volume = 0.15, speed = 0.85, jitter = true },
	Shuffle = { id = "9120709477", volume = 0.22, speed = 0.85 },
	Win = { id = "9116394545", volume = 0.6, speed = 1.18 },
	Lose = { id = "87519554692663", volume = 0.2, speed = 0.8 },
}

local Audio = {}
Audio.__index = Audio
type Fields = {
	group: SoundGroup,
	voices: { [string]: { Voice } },
	ready: { [string]: boolean },
	enabled: boolean,
	destroyed: boolean,
	rng: Random,
	serial: number,
}
export type Controller = typeof(setmetatable({} :: Fields, Audio))

function Audio.cascadeSpeed(multiplier: number): number
	return 1 + 0.08 * math.clamp(math.floor(multiplier) - 1, 0, 4)
end

function Audio.new(): Controller
	local group = Instance.new("SoundGroup")
	group.Name = "RuneCascadeAudio"
	group.Volume = 0.35
	group.Parent = SoundService
	local self = setmetatable(
		{
			group = group,
			voices = {},
			ready = {},
			enabled = true,
			destroyed = false,
			rng = Random.new(),
			serial = 0,
		} :: Fields,
		Audio
	)
	local preload: { Instance } = {}
	for _, cue in Cues do
		if cue.id == "" or self.voices[cue.id] then
			continue
		end
		local voices: { Voice } = {}
		self.voices[cue.id] = voices
		for index = 1, 2 do
			local sound = Instance.new("Sound")
			sound.Name = "Cue_" .. cue.id .. "_" .. index
			sound.SoundId = "rbxassetid://" .. cue.id
			sound.SoundGroup = group
			sound.Parent = group
			table.insert(voices, { sound = sound, started = 0 })
			if index == 1 then
				table.insert(preload, sound)
			end
		end
	end
	-- Loading failure leaves that resource silent and never blocks a game phase.
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(preload)
		end)
		if self.destroyed then
			return
		end
		for id, voices in self.voices do
			self.ready[id] = voices[1].sound.IsLoaded
		end
	end)
	return self
end

function Audio.play(self: Controller, event: string, multiplier: number?): boolean
	local cue = Cues[event]
	if self.destroyed or not self.enabled or not cue or cue.id == "" or not self.ready[cue.id] then
		return false
	end
	local voices = self.voices[cue.id]
	local chosen = voices[1]
	for _, voice in voices do
		if not voice.sound.IsPlaying then
			chosen = voice
			break
		end
		if voice.started < chosen.started then
			chosen = voice
		end
	end
	local active, oldest = 0, chosen
	for _, pool in self.voices do
		for _, voice in pool do
			if voice.sound.IsPlaying then
				active += 1
				if voice.started < oldest.started then
					oldest = voice
				end
			end
		end
	end
	if active >= 8 and not chosen.sound.IsPlaying then
		oldest.sound:Stop()
	end
	local sound = chosen.sound
	sound:Stop()
	sound.TimePosition = 0
	sound.Volume = cue.volume
	sound.PlaybackSpeed = if event == "Cascade" then Audio.cascadeSpeed(multiplier or 1) else cue.speed
	if cue.jitter then
		sound.PlaybackSpeed += self.rng:NextNumber(-0.02, 0.02)
	end
	self.serial += 1
	chosen.started = self.serial
	sound:Play()
	return true
end

function Audio.stopAll(self: Controller)
	for _, voices in self.voices do
		for _, voice in voices do
			voice.sound:Stop()
			voice.sound.TimePosition = 0
			voice.sound.PlaybackSpeed = 1
		end
	end
end

function Audio.setEnabled(self: Controller, enabled: boolean)
	self.enabled = enabled
	if not enabled then
		self:stopAll()
	end
end

function Audio.destroy(self: Controller)
	if self.destroyed then
		return
	end
	self.destroyed = true
	self:stopAll()
	self.group:Destroy()
end

return Audio
