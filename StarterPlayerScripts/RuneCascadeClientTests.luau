--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = require(script.Parent.RuneCascadeUI)
local Audio = require(script.Parent.RuneCascadeAudio)
local Config = require(ReplicatedStorage.Shared.RuneCascade.Config)
local Board = require(ReplicatedStorage.Shared.RuneCascade.Board)
local Tests = {}

function Tests.run()
	assert(RunService:IsStudio(), "Client tests are available only in Studio")
	local passed: { string } = {}
	for _, fixture in { { 10, -20, 0, 9 }, { 10, 20, 0, 11 }, { 10, 0, -20, 2 }, { 10, 0, 20, 18 } } do
		assert(
			UI.direction(fixture[1], Vector2.new(fixture[2], fixture[3])) == fixture[4],
			"Client view invariant at check 15"
		)
	end
	assert(UI.direction(1, Vector2.new(-20, 0)) == nil, "Client view invariant at check 17")
	assert(UI.direction(8, Vector2.new(20, 0)) == nil, "Client view invariant at check 18")
	assert(UI.direction(1, Vector2.new(0, -20)) == nil, "Client view invariant at check 19")
	assert(UI.direction(64, Vector2.new(0, 20)) == nil, "Client view invariant at check 20")
	assert(UI.direction(10, Vector2.new(20, 20), "Y") == 18, "Client view invariant at check 21")
	assert(UI.direction(10, Vector2.new(20, 20)) == 11, "Client view invariant at check 22")
	table.insert(passed, "four directions, diagonal ties and board boundaries")
	for _, budget in { Config.FallTime, Config.RefillTime } do
		for cell = 1, 64 do
			for distance = 1, 9 do
				local duration, delayTime = UI.dropTiming(cell - distance * 8, cell, budget)
				assert(
					duration > 0 and delayTime >= 0 and duration + delayTime <= budget + 1e-6,
					"Client view invariant at check 28"
				)
			end
		end
	end
	assert(Config.ClearTime > Config.AnticipationTime + Config.GrowTime, "Client view invariant at check 32")
	table.insert(passed, "every drop including stagger fits its shared phase budget")

	-- Disabled test screens exercise cleanup without intercepting the running game.
	local view = UI.new(Players.LocalPlayer.PlayerGui)
	view.gui.Enabled = false
	view.backgroundGui.Enabled = false
	local ok, failure = pcall(function()
		view:render(Board.fallback(Random.new(1)))
		view:showGame()
		view:setState("Idle")
		local taps, swaps = 0, 0
		view.onCell = function()
			taps += 1
		end
		view.onSwipe = function(a: number, b: number)
			assert(a == 10 and b == 11, "Client view invariant at check 48")
			swaps += 1
			view:restorePreview(false)
		end
		local function release(delta: number, crossed: boolean, cancel: boolean?)
			view.gesture = {
				input = nil :: any,
				cell = 10,
				origin = Vector2.zero,
				axis = "X",
				crossed = crossed,
				threshold = 12,
				delta = Vector2.new(delta, 0),
				connections = {},
			}
			view:endGesture(cancel == true)
		end
		release(12, true)
		assert(swaps == 1 and taps == 0, "Client view invariant at check 66")
		release(4, true)
		task.wait(0.18)
		assert(swaps == 1 and taps == 0, "Client view invariant at check 69")
		release(4, false)
		task.wait(0.18)
		assert(taps == 1, "Client view invariant at check 72")
		release(4, false)
		view:cancelGesture()
		task.wait(0.18)
		assert(taps == 1 and not view.settling, "Client view invariant at check 76")
		release(20, true, true)
		task.wait(0.18)
		assert(swaps == 1 and taps == 1 and view.gesture == nil, "Client view invariant at check 79")
		table.insert(
			passed,
			"release threshold, crossed-then-returned cancellation, tap and stale callback cancellation"
		)

		for cell = 1, 64 do
			view:scatter(cell, Config.Colors[1])
		end
		assert(view.particles == Config.ParticleLimit, "Client view invariant at check 88")
		view.chips[1].Rotation = 20
		view.chips[1].ZIndex = 20
		view.boardScale.Scale = 1.025
		view:cancel()
		assert(
			view.particles == 0 and #view.fx:GetChildren() == 0 and view.boardScale.Scale == 1,
			"Client view invariant at check 93"
		)
		assert(view.chips[1].Rotation == 0 and view.chips[1].ZIndex == 10, "Client view invariant at check 94")
		assert((view.chips[1]:FindFirstChild("Pulse") :: UIScale).Scale == 1, "Client view invariant at check 95")
		task.wait(0.45)
		assert(view.particles == 0 and next(view.tweens) == nil, "Client view invariant at check 97")
		table.insert(passed, "bounded particles, exact visual reset and no surviving cancelled effects")
		task.delay(0.02, function()
			view:cancel()
		end)
		assert(not view:fall({ { from = 1, to = 9, kind = 1 } }), "Client view invariant at check 102")
		table.insert(passed, "cancellation safely interrupts a blocking phase")
	end)
	view.gui:Destroy()
	view.backgroundGui:Destroy()
	assert(ok, tostring(failure))
	print("[RuneCascade][ClientTests] " .. #passed .. " groups passed")
	return { groups = #passed, passed = passed }
end

function Tests.audio()
	assert(RunService:IsStudio(), "Audio tests are available only in Studio")
	local audio = Audio.new()
	local ok, failure = pcall(function()
		local deadline = os.clock() + 10
		repeat
			task.wait(0.1)
		until next(audio.ready) ~= nil or os.clock() >= deadline
		for id in audio.voices do
			assert(audio.ready[id], "Audio preload failed: " .. id)
		end
		for multiplier = 1, 9 do
			assert(
				math.abs(Audio.cascadeSpeed(multiplier) - (1 + 0.08 * math.min(multiplier - 1, 4))) < 1e-6,
				"Incorrect cascade pitch"
			)
		end
		for _ = 1, 20 do
			for _, cue in
				{
					"Press",
					"Swap",
					"Invalid",
					"Match3",
					"MatchLong",
					"Cascade",
					"Landing",
					"Shuffle",
					"Button",
					"Win",
					"Lose",
				}
			do
				assert(audio:play(cue, 3), "Loaded cue did not play: " .. cue)
			end
		end
		local total = 0
		for _, voices in audio.voices do
			local active = 0
			for _, voice in voices do
				if voice.sound.IsPlaying then
					active += 1
				end
			end
			assert(active <= 2, "Same resource exceeded two voices")
			total += active
		end
		assert(total <= 8, "Global sound limit exceeded")
		audio:setEnabled(false)
		assert(not audio:play("Press"), "Muted audio must not play")
		for _, voices in audio.voices do
			for _, voice in voices do
				assert(not voice.sound.IsPlaying, "Mute did not stop an active voice")
			end
		end
		audio:stopAll()
		assert(not audio.enabled, "Stopping a round must preserve mute")
		audio:setEnabled(true)
		audio.ready["16480568148"] = false
		assert(not audio:play("Press"), "Unavailable asset must fail silently")
		assert(not audio:play("Unknown"), "Unknown event must fail silently")
	end)
	audio:destroy()
	assert(ok, tostring(failure))
	print("[RuneCascade][AudioTests] preload, events, pitch, voice limits, mute and failure handling passed")
	return true
end

return Tests
