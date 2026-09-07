--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")
local Shared = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RuneCascade")
local Board = require(Shared.Board)
local Types = require(Shared.Types)
local UI = require(script.Parent.RuneCascadeUI)
local Audio = require(script.Parent.RuneCascadeAudio)
local audio = Audio.new()
local player = Players.LocalPlayer
local cameraConnection: RBXScriptConnection? = nil
local function lockCamera()
	if cameraConnection then
		cameraConnection:Disconnect()
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 30, 30), Vector3.zero)
	camera.Focus = CFrame.new(Vector3.zero)
	cameraConnection = camera:GetPropertyChangedSignal("CameraType"):Connect(function()
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end
	end)
end
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(lockCamera)
lockCamera()
GuiService.TouchControlsEnabled = false
ContextActionService:BindActionAtPriority(
	"RuneCascadeMovement",
	function()
		return Enum.ContextActionResult.Sink
	end,
	false,
	3000,
	Enum.KeyCode.W,
	Enum.KeyCode.A,
	Enum.KeyCode.S,
	Enum.KeyCode.D,
	Enum.KeyCode.Up,
	Enum.KeyCode.Down,
	Enum.KeyCode.Left,
	Enum.KeyCode.Right,
	Enum.KeyCode.Space,
	Enum.KeyCode.Thumbstick1,
	Enum.KeyCode.ButtonA
)
local view = UI.new(player:WaitForChild("PlayerGui") :: PlayerGui)
local request = ReplicatedStorage:WaitForChild("RuneCascade"):WaitForChild("Request") :: RemoteFunction

local state: Types.State = "Idle"
local snapshot: Types.Snapshot? = nil
local selected: number? = nil
local generation = 0
local swapRequests = 0
local states: { string } = {}

local function setState(nextState: Types.State)
	state = nextState
	if #states >= 64 then
		table.remove(states, 1)
	end
	table.insert(states, nextState)
	view:setState(state)
	view.gui:SetAttribute("LastStates", table.concat(states, ","))
end

local function idle(): boolean
	return state == "Idle" or state == "Selected"
end

local function invoke(action: string, a: number?, b: number?): Types.Response?
	local current = snapshot
	local success, result = pcall(function()
		return request:InvokeServer(
			action,
			if current then current.roundId else 0,
			if current then current.version else 0,
			a,
			b
		)
	end)
	if success then
		return result :: Types.Response
	end
	view.status.Text = "Не удалось связаться с игрой. Начни новый раунд."
	return nil
end

local function unlock(response: Types.Response)
	local remaining = response.unlockAt - Workspace:GetServerTimeNow()
	if remaining > 0 then
		task.wait(remaining)
	end
end

local function applySnapshot(current: Types.Snapshot)
	snapshot = current
	view.gui:SetAttribute("RoundId", current.roundId)
	view.gui:SetAttribute("Version", current.version)
	view:statsUpdate(current.score, current.moves, 1)
	if current.outcome ~= "" then
		setState("GameOver")
		audio:play(if current.outcome == "Won" then "Win" else "Lose")
		view:finish(current)
	else
		setState("Idle")
	end
end

local function startRound()
	if not idle() and state ~= "GameOver" then
		return
	end
	generation += 1
	local token = generation
	states = {}
	selected = nil
	view:cancel()
	audio:stopAll()
	audio:play("Button")
	setState("Refilling")
	local response = invoke("Start")
	if generation ~= token then
		return
	end
	if not response or not response.ok or not response.snapshot then
		setState(if snapshot and snapshot.outcome ~= "" then "GameOver" else "Idle")
		return
	end
	view:render(response.snapshot.board)
	view:showGame()
	view.status.Text = "Смахни руну или выбери её соседа"
	unlock(response)
	if token ~= generation then
		return
	end
	applySnapshot(response.snapshot)
end

local function attemptSwap(a: number, b: number)
	if not idle() or not snapshot or not Board.adjacent(a, b) then
		view:restorePreview(true)
		return
	end
	local token = generation
	swapRequests += 1
	view.gui:SetAttribute("SwapRequests", swapRequests)
	selected = nil
	view:select(nil)
	states = {}
	setState("Swapping")
	audio:play("Swap")
	local response = invoke("Swap", a, b)
	if token ~= generation then
		return
	end
	if not response then
		view:restorePreview(true)
		setState("Idle")
		return
	end
	if not response.ok then
		view:restorePreview(true)
		unlock(response)
		if token ~= generation then
			return
		end
		if response.snapshot then
			view:render(response.snapshot.board)
			applySnapshot(response.snapshot)
		else
			setState("Idle")
		end
		return
	end
	if not view:swap(a, b) then
		return
	end
	if token ~= generation then
		return
	end
	if not response.valid then
		audio:play("Invalid")
		view.status.Text = "Нужна линия из трёх. Ход сохранён."
		if not view:shake(a, b) then
			return
		end
		if token ~= generation then
			return
		end
		if not view:swap(a, b) then
			return
		end
		if token ~= generation then
			return
		end
	else
		local runningScore = snapshot.score
		local moves = snapshot.moves - 1
		view:statsUpdate(runningScore, moves, 1)
		for _, wave in response.waves do
			setState("Resolving")
			runningScore += wave.points
			view:statsUpdate(runningScore, moves, wave.multiplier)
			view.status.Text = if wave.multiplier == 1
				then "Руны пробуждаются"
				else "Цепная реакция · ×" .. wave.multiplier
			if not view:clear(wave) then
				return
			end
			if token ~= generation then
				return
			end
			setState("Falling")
			if not view:fall(wave.movements) then
				return
			end
			if token ~= generation then
				return
			end
			setState("Refilling")
			if not view:refill(wave.spawns) then
				return
			end
			if token ~= generation then
				return
			end
		end
		if response.shuffled and response.snapshot then
			setState("Refilling")
			if not view:shuffle(response.snapshot.board) then
				return
			end
			if token ~= generation then
				return
			end
		end
		view.status.Text = if response.guarded
			then "Магия обновила поле. Продолжай!"
			else "Смахни руну или выбери её соседа"
	end
	unlock(response)
	if token ~= generation then
		return
	end
	if response.snapshot then
		applySnapshot(response.snapshot)
	else
		setState("Idle")
	end
end

local function selectCell(cell: number)
	if not idle() or not snapshot then
		return
	end
	if selected == cell then
		selected = nil
		view:select(nil)
		setState("Idle")
		return
	end
	if not selected or not Board.adjacent(selected, cell) then
		selected = cell
		view:select(cell)
		setState("Selected")
		return
	end
	attemptSwap(selected, cell)
end

view.onStart = startRound
view.onCell = selectCell
view.onSwipe = attemptSwap
view.onFeedback = function(event: string, multiplier: number?)
	audio:play(event, multiplier)
end
view.onToggleSound = function(): boolean
	audio:setEnabled(not audio.enabled)
	if audio.enabled then
		audio:play("Button")
	end
	return audio.enabled
end
view.gui.Destroying:Connect(function()
	audio:destroy()
end)
view.gui:SetAttribute("Screen", "Start")
setState("Idle")

task.spawn(function()
	for _ = 1, 10 do
		local ok = pcall(function()
			for _, core in
				{
					Enum.CoreGuiType.Backpack,
					Enum.CoreGuiType.PlayerList,
					Enum.CoreGuiType.Health,
					Enum.CoreGuiType.Chat,
				}
			do
				StarterGui:SetCoreGuiEnabled(core, false)
			end
		end)
		if ok then
			break
		end
		task.wait(0.2)
	end
end)

print("[RuneCascade][Client] Ready")
