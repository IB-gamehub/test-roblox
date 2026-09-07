--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = require(script.Parent.RuneCascadeUI)
local Audio = require(script.Parent.RuneCascadeAudio)
local Runes = require(script.Parent.RuneCascadeRunes)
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
				dragging = crossed,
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
		assert(taps == 1, "A tap must reach onCell before endGesture returns")
		release(4, false)
		assert(taps == 2, "A second tap must not wait for cosmetic restoration")
		view:cancelGesture()
		task.wait(0.18)
		assert(taps == 2 and next(view.restoring) == nil, "Cancellation must not repeat an already delivered tap")
		release(20, true, true)
		task.wait(0.18)
		assert(swaps == 1 and taps == 2 and view.gesture == nil, "Client view invariant at check 79")
		table.insert(passed, "release threshold, crossed-then-returned cancellation and immediate consecutive taps")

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
	Tests.gestures()
	table.insert(passed, "press, preview, interruption and rapid input with real GUI tweens")
	Tests.atlas()
	table.insert(passed, "six atlas rects, shared loading, fallback, fading and renderer cleanup")
	print("[RuneCascade][ClientTests] " .. #passed .. " groups passed")
	return { groups = #passed, passed = passed }
end

function Tests.gestures()
	assert(RunService:IsStudio(), "Gesture tests are available only in Studio")
	local view = UI.new(Players.LocalPlayer.PlayerGui)
	view.gui.Enabled, view.backgroundGui.Enabled = false, false
	local inputSignal = Instance.new("BindableEvent")
	local ok, failure = pcall(function()
		view:render(Board.fallback(Random.new(1)))
		view:showGame()
		view:setState("Idle")
		RunService.Heartbeat:Wait()
		local taps, swaps, sounds = 0, 0, 0
		view.onCell = function(cell)
			taps += 1
			view:select(if view.selected == cell then nil else cell)
		end
		view.onSwipe = function()
			swaps += 1
			view:restorePreview(false)
		end
		view.onFeedback = function()
			sounds += 1
		end
		local function begin(cell: number, kind: Enum.UserInputType?)
			local chip = view.chips[cell]
			local point = chip.AbsolutePosition + chip.AbsoluteSize / 2
			local input = {
				UserInputType = kind or Enum.UserInputType.MouseButton1,
				UserInputState = Enum.UserInputState.Begin,
				Position = Vector3.new(point.X, point.Y, 0),
				GetPropertyChangedSignal = function()
					return inputSignal.Event
				end,
			}
			view:beginGesture(cell, input :: any)
			return point
		end
		local function finishTweens()
			for tween in table.clone(view.tweens) do
				if tween.PlaybackState == Enum.PlaybackState.Playing then
					tween.Completed:Wait()
				end
			end
		end
		local point = begin(10)
		finishTweens()
		assert(
			math.abs((view.chips[10]:FindFirstChild("Pulse") :: UIScale).Scale - 0.985) < 1e-5,
			"Hold must stay subtly compressed"
		)
		assert(not view.dragShadow.Visible and sounds == 0, "A stationary hold must have no drag shadow or sound")
		local gesture = view.gesture
		assert(gesture, "Eligible input must begin a gesture")
		view:updateGesture(point + Vector2.new(2, 0))
		assert(not gesture.dragging and view.chips[10].ZIndex == 10, "Tiny motion must not start preview")
		local previewDistance = math.max(6, gesture.threshold * 0.5)
		view:updateGesture(point + Vector2.new(previewDistance, 0))
		assert(
			gesture.dragging and view.dragShadow.Visible and not gesture.crossed,
			"Preview must precede the swipe threshold"
		)
		finishTweens()
		assert(
			math.abs((view.chips[10]:FindFirstChild("Pulse") :: UIScale).Scale - 1.055) < 1e-5,
			"Drag lift must stop at 1.055"
		)
		view:updateGesture(point + Vector2.new(previewDistance + 0.5, 0))
		for tween, target in view.tweens do
			assert(
				target ~= view.chips[10]:FindFirstChild("Pulse") or tween.PlaybackState ~= Enum.PlaybackState.Playing,
				"InputChanged must not restart the drag scale tween"
			)
		end
		view:endGesture(false)
		assert(taps == 1 and view.selected == 10, "Sub-threshold preview must immediately select on release")
		view:endGesture(false)
		assert(taps == 1, "A repeated release must not deliver a second action")
		begin(12, Enum.UserInputType.Touch)
		assert(view.gesture and view.gesture.cell == 12, "A new touch must interrupt cosmetic restoration immediately")
		view:endGesture(false)
		assert(taps == 2 and view.selected == 12, "The next tap must transfer selection immediately")
		finishTweens()
		assert(
			math.abs((view.chips[12]:FindFirstChild("Pulse") :: UIScale).Scale - 1.03) < 1e-5,
			"Selected scale must settle at 1.03"
		)
		assert(
			(view.chips[10]:FindFirstChild("Pulse") :: UIScale).Scale == 1,
			"Old restoration must not overwrite a new selection"
		)
		begin(12)
		view:endGesture(false)
		assert(taps == 3 and view.selected == nil and sounds == 0, "Deselecting must also be immediate and silent")

		point = begin(10)
		gesture = view.gesture
		assert(gesture, "Threshold scenario must begin a gesture")
		view:updateGesture(point + Vector2.new(gesture.threshold, 0))
		assert(swaps == 0, "Crossing a threshold must not submit before release")
		view:updateGesture(point)
		view:endGesture(false)
		assert(swaps == 0 and taps == 3, "Crossed then returned must cancel")
		begin(10)
		view:updateGesture(view.well.AbsolutePosition - Vector2.new(1, 1))
		view:endGesture(false)
		assert(view.gesture == nil and swaps == 0 and taps == 3, "Leaving the board must cancel permanently")
		begin(10)
		view:setState("Swapping")
		begin(12)
		assert(view.gesture == nil and not view.dragShadow.Visible, "A game phase must cancel and block gestures")
		view:setState("Idle")
		point = begin(10)
		gesture = view.gesture
		assert(gesture, "Swipe scenario must begin a gesture")
		view:updateGesture(point + Vector2.new(gesture.threshold, 0))
		view:endGesture(false)
		view:endGesture(false)
		assert(swaps == 1, "A completed swipe must submit exactly once")

		begin(10)
		view:cancelGesture()
		assert(
			view.gui:GetAttribute("GestureConnections") == 0 and next(view.restoring) == nil,
			"Structural cancellation must disconnect and reset"
		)
		begin(10)
		local originalPosition = view.chips[11].Position
		view.onCell = function()
			view:setState("Swapping")
			assert(view:swap(10, 11), "A rapid tap swap must finish")
		end
		view:endGesture(false)
		assert(view.chips[11].Position == originalPosition, "Cosmetic restoration must not pull back a completed swap")
	end)
	view.gui:Destroy()
	view.backgroundGui:Destroy()
	inputSignal:Destroy()
	assert(ok, tostring(failure))
end

function Tests.atlas()
	assert(RunService:IsStudio(), "Atlas tests are available only in Studio")
	local screen = Instance.new("ScreenGui")
	screen.Enabled = false
	screen.Parent = Players.LocalPlayer.PlayerGui
	local renderers: { Runes.Controller } = {}
	local ok, failure = pcall(function()
		local calls = 0
		local complete: (boolean) -> () = function(_: boolean) end
		local function loader(probe: ImageLabel, _: string, done: (boolean) -> ())
			assert(probe.Image == "", "The stub must never request an image")
			calls += 1
			complete = done
		end
		local empty = Runes.new("", loader)
		table.insert(renderers, empty)
		local host = Instance.new("TextButton")
		host.Parent = screen
		local fallback = empty:attach(host, 1)
		assert(
			calls == 0 and host.Text == Config.Symbols[1] and not fallback.Visible,
			"Empty ID must retain symbols without loading"
		)
		local renderer = Runes.new("atlas-test", loader)
		table.insert(renderers, renderer)
		local hosts: { TextLabel } = {}
		local offsets = {
			Vector2.new(0, 0),
			Vector2.new(256, 0),
			Vector2.new(512, 0),
			Vector2.new(0, 256),
			Vector2.new(256, 256),
			Vector2.new(512, 256),
		}
		for kind = 1, 6 do
			local rune = Instance.new("TextLabel")
			rune.Parent = screen
			table.insert(hosts, rune)
			local image = renderer:attach(rune, kind)
			assert(
				image.ImageRectOffset == offsets[kind] and image.ImageRectSize == Vector2.new(256, 256),
				"Incorrect atlas rectangle"
			)
			assert(rune.Text == Config.Symbols[kind] and not image.Visible, "Loading must keep each fallback symbol")
		end
		assert(calls == 1, "All six kinds must share one preload")
		hosts[1].TextTransparency = 1
		hosts[2]:Destroy()
		complete(true)
		local image = hosts[1]:FindFirstChild("RuneImage") :: ImageLabel
		assert(
			image.Visible and image.ImageTransparency == 1 and hosts[1].Text == "",
			"Late loading must preserve an in-progress fade"
		)
		assert(renderer.bindings[hosts[2]] == nil, "Destroyed runes must detach before load completion")
		hosts[1].TextTransparency = 0.35
		hosts[1].ZIndex = 20
		RunService.Heartbeat:Wait()
		assert(
			math.abs(image.ImageTransparency - 0.35) < 1e-5 and image.ZIndex == 21,
			"Image must follow fading and drag order"
		)
		local spawn = Instance.new("TextLabel")
		spawn.Parent = screen
		local spawnImage = renderer:attach(spawn, 6)
		assert(calls == 1 and spawnImage.Visible and spawn.Text == "", "Refilled runes must reuse the loaded atlas")

		local unavailable = Runes.new("atlas-test", loader)
		table.insert(renderers, unavailable)
		local failed = Instance.new("TextLabel")
		failed.Parent = screen
		local failedImage = unavailable:attach(failed, 3)
		complete(false)
		assert(
			failed.Text == Config.Symbols[3] and not failedImage.Visible,
			"Failed loading must preserve the correct symbol"
		)
		unavailable:destroy()
		complete(true)
		assert(
			next(unavailable.bindings) == nil and not unavailable.ready,
			"Late completion after destruction must be ignored"
		)
		local throwing = Runes.new("atlas-test", function()
			error("simulated loader failure")
		end)
		table.insert(renderers, throwing)
		assert(not throwing.ready, "A loader exception must remain a nonblocking fallback")
	end)
	for _, renderer in renderers do
		renderer:destroy()
	end
	screen:Destroy()
	assert(ok, tostring(failure))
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
					"Swap",
					"Invalid",
					"Match3",
					"MatchLong",
					"Cascade",
					"Shuffle",
					"Button",
					"Win",
					"Lose",
				}
			do
				assert(audio:play(cue, 3), "Loaded cue did not play: " .. cue)
			end
		end
		local serial = audio.serial
		assert(not audio:play("Press") and not audio:play("Landing"), "Tile press and landing must be silent")
		assert(audio.serial == serial and audio.voices[""] == nil, "Disabled cues must not allocate or start voices")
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
		assert(not audio:play("Button"), "Muted audio must not play")
		for _, voices in audio.voices do
			for _, voice in voices do
				assert(not voice.sound.IsPlaying, "Mute did not stop an active voice")
			end
		end
		audio:stopAll()
		assert(not audio.enabled, "Stopping a round must preserve mute")
		audio:setEnabled(true)
		audio.ready["16480568148"] = false
		assert(not audio:play("Button"), "Unavailable asset must fail silently")
		assert(not audio:play("Unknown"), "Unknown event must fail silently")
	end)
	audio:destroy()
	assert(ok, tostring(failure))
	print("[RuneCascade][AudioTests] preload, events, pitch, voice limits, mute and failure handling passed")
	return true
end

return Tests
