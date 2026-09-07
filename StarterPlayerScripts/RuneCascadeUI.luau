--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Config = require(ReplicatedStorage.Shared.RuneCascade.Config)
local Types = require(ReplicatedStorage.Shared.RuneCascade.Types)
local Runes = require(script.Parent.RuneCascadeRunes)

local INK = Color3.fromRGB(10, 15, 29)
local PANEL = Color3.fromRGB(20, 29, 49)
local WHITE = Color3.fromRGB(236, 241, 255)
local MUTED = Color3.fromRGB(142, 159, 187)
local ACCENT = Color3.fromRGB(103, 232, 210)
local UI = {}
UI.__index = UI

local function node(className: string, name: string, parent: Instance, props: { [string]: any }?): any
	local object: any = Instance.new(className)
	object.Name = name
	if object:IsA("GuiObject") then
		object.BorderSizePixel = 0
		object.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 1
	end
	if props then
		for key, value in props do
			object[key] = value
		end
	end
	object.Parent = parent
	return object
end

local function corner(parent: Instance, radius: number)
	node("UICorner", "Corner", parent, { CornerRadius = UDim.new(0, radius) })
end

local function stroke(parent: Instance, color: Color3, thickness: number, transparency: number): UIStroke
	return node("UIStroke", "Outline", parent, {
		Color = color,
		Thickness = thickness,
		Transparency = transparency,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function label(parent: Instance, name: string, text: string, size: number, props: { [string]: any }?): TextLabel
	local values: { [string]: any } = {
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = WHITE,
		TextSize = size,
		Font = Enum.Font.GothamMedium,
		TextWrapped = true,
	}
	if props then
		for key, value in props do
			values[key] = value
		end
	end
	local object: TextLabel = node("TextLabel", name, parent, values)
	node("UITextSizeConstraint", "TextLimit", object, { MinTextSize = 10, MaxTextSize = size })
	return object
end

local function button(parent: Instance, name: string, text: string): TextButton
	local object: TextButton = node("TextButton", name, parent, {
		BackgroundColor3 = ACCENT,
		Text = text,
		TextSize = 17,
		Font = Enum.Font.GothamBold,
		TextColor3 = INK,
		AutoButtonColor = false,
	})
	corner(object, 12)
	stroke(object, WHITE, 1, 0.7)
	return object
end

local function position(cell: number): UDim2
	return UDim2.fromScale(((cell - 1) % 8 + 0.5) / 8, (math.floor((cell - 1) / 8) + 0.5) / 8)
end

type Fields = {
	gui: ScreenGui,
	backgroundGui: ScreenGui,
	root: Frame,
	game: Frame,
	header: Frame,
	boardPanel: Frame,
	well: Frame,
	fx: Frame,
	footer: Frame,
	status: TextLabel,
	combo: TextLabel,
	flash: Frame,
	blocker: Frame,
	title: TextLabel,
	subtitle: TextLabel,
	stats: Frame,
	values: { TextLabel },
	progress: Frame,
	restart: TextButton,
	chips: { [number]: TextButton },
	tweens: { [Tween]: Instance },
	startScreen: Frame,
	victoryScreen: Frame,
	defeatScreen: Frame,
	modalCards: { Frame },
	dragShadow: Frame,
	boardScale: UIScale,
	displayedScore: NumberValue,
	particles: number,
	runes: Runes.Controller,
	startButton: TextButton,
	victoryButton: TextButton,
	defeatButton: TextButton,
	resultScores: { TextLabel },
	resultNotes: { TextLabel },
	onCell: ((number) -> ())?,
	onSwipe: ((number, number) -> ())?,
	onStart: (() -> ())?,
	onFeedback: ((string, number?) -> ())?,
	onToggleSound: (() -> boolean)?,
	soundButton: TextButton,
	gesture: {
		input: InputObject,
		cell: number,
		origin: Vector2,
		axis: string?,
		crossed: boolean,
		dragging: boolean,
		threshold: number,
		delta: Vector2,
		connections: { RBXScriptConnection },
	}?,
	preview: { [number]: boolean },
	restoring: { [number]: Tween },
	selected: number?,
	generation: number,
}
export type View = typeof(setmetatable({} :: Fields, UI))

function UI.tween(
	self: View,
	object: Instance,
	duration: number,
	goals: { [string]: any },
	style: Enum.EasingStyle?,
	delayTime: number?
): Tween
	local tween = TweenService:Create(
		object,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delayTime or 0),
		goals
	)
	self.tweens[tween] = object
	tween.Completed:Once(function()
		self.tweens[tween] = nil
	end)
	tween:Play()
	return tween
end

function UI.stopTweens(self: View, object: Instance)
	for tween, target in table.clone(self.tweens) do
		if target == object then
			tween:Cancel()
		end
	end
end

function UI.await(self: View, batch: { Tween }, token: number, started: number, budget: number): boolean
	for _, tween in batch do
		if self.generation ~= token then
			return false
		end
		if tween.PlaybackState == Enum.PlaybackState.Playing or tween.PlaybackState == Enum.PlaybackState.Delayed then
			tween.Completed:Wait()
		end
	end
	local remaining = budget - (os.clock() - started)
	if remaining > 0 and self.generation == token then
		task.wait(remaining)
	end
	return self.generation == token
end

function UI.cancel(self: View)
	self.generation += 1
	self:cancelGesture()
	for tween in table.clone(self.tweens) do
		tween:Cancel()
	end
	table.clear(self.tweens)
	for _, child in self.fx:GetChildren() do
		child:Destroy()
	end
	self.particles = 0
	self.combo.TextTransparency = 1
	self.flash.BackgroundTransparency = 1
	self.boardScale.Scale = 1
	self.selected = nil
	for cell in self.chips do
		self:restoreChip(cell, false)
	end
	for _, buttonObject in { self.restart, self.startButton, self.victoryButton, self.defeatButton, self.soundButton } do
		local pressScale = buttonObject:FindFirstChild("PressScale") :: UIScale?
		if pressScale then
			pressScale.Scale = 1
		end
	end
	for _, card in self.modalCards do
		local entrance = card:FindFirstChild("Entrance") :: CanvasGroup?
		if entrance then
			entrance.GroupTransparency = 0
			local entranceScale = entrance:FindFirstChild("EntranceScale") :: UIScale?
			if entranceScale then
				entranceScale.Scale = 1
			end
		end
	end
end

function UI.buttonFeedback(self: View, target: TextButton)
	local scale: UIScale = node("UIScale", "PressScale", target, { Scale = 1 })
	target.InputBegan:Connect(function(input: InputObject)
		if
			target.Interactable
			and (
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			)
		then
			self:tween(scale, 0.06, { Scale = 0.96 })
		end
	end)
	target.InputEnded:Connect(function()
		self:tween(scale, 0.12, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	target.MouseLeave:Connect(function()
		self:tween(scale, 0.12, { Scale = 1 })
	end)
end

function UI.feedback(self: View, event: string, multiplier: number?)
	if self.onFeedback then
		self.onFeedback(event, multiplier)
	end
end

function UI.setSoundEnabled(self: View, enabled: boolean)
	self.soundButton.Text = if enabled then "ЗВУК: ВКЛ" else "ЗВУК: ВЫКЛ"
	self.soundButton.TextColor3 = if enabled then ACCENT else MUTED
	self.gui:SetAttribute("SoundEnabled", enabled)
end

function UI.reveal(self: View, screen: Frame)
	local card = screen:FindFirstChild("Card") :: Frame
	local entrance = card:FindFirstChild("Entrance") :: CanvasGroup
	local scale = entrance:FindFirstChild("EntranceScale") :: UIScale
	entrance.GroupTransparency, scale.Scale = 1, 0.94
	self:tween(entrance, 0.18, { GroupTransparency = 0 })
	self:tween(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
end

local function modal(self: View, name: string, mode: string): (Frame, TextButton)
	local screen: Frame = node("Frame", name, self.root, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.12,
		ZIndex = 100,
		Visible = mode == "Start",
	})
	local card: Frame = node("Frame", "Card", screen, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(500, 520),
		BackgroundColor3 = PANEL,
	})
	local content: CanvasGroup = node("CanvasGroup", "Entrance", card, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = PANEL,
	})
	card.BackgroundTransparency = 1
	node("UIScale", "EntranceScale", content, { Scale = 1 })
	corner(content, 24)
	stroke(content, Color3.fromRGB(95, 126, 170), 1, 0.55)
	node(
		"UIGradient",
		"Gradient",
		content,
		{ Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(155, 176, 210)), Rotation = 75 }
	)
	node("UIScale", "ResponsiveScale", card, { Scale = 1 })
	table.insert(self.modalCards, card)
	for i = 1, 6 do
		local rune = label(content, "Rune" .. i, Config.Symbols[i], 22, {
			Position = UDim2.fromOffset(123 + (i - 1) * 44, 26),
			Size = UDim2.fromOffset(34, 34),
			BackgroundTransparency = 0,
			BackgroundColor3 = Config.Colors[i],
			TextColor3 = INK,
		})
		corner(rune, 9)
		self.runes:attach(rune, i)
	end
	label(
		content,
		"Eyebrow",
		if mode == "Start" then "АРКАННАЯ ГОЛОВОЛОМКА" else "RUNE CASCADE",
		12,
		{ Position = UDim2.fromOffset(20, 83), Size = UDim2.fromOffset(460, 20), TextColor3 = ACCENT }
	)
	label(
		content,
		"Title",
		if mode == "Start" then "RUNE" elseif mode == "Won" then "ПОБЕДА" else "ЕЩЁ ОДИН",
		50,
		{ Position = UDim2.fromOffset(20, 110), Size = UDim2.fromOffset(460, 62), Font = Enum.Font.GothamBlack }
	)
	label(
		content,
		"TitleSecond",
		if mode == "Start"
			then "CASCADE"
			elseif mode == "Won" then "МАГИЯ В ТВОИХ РУКАХ"
			else "КАСКАД?",
		if mode == "Won" then 16 else 48,
		{
			Position = UDim2.fromOffset(20, 168),
			Size = UDim2.fromOffset(460, 56),
			Font = Enum.Font.GothamBlack,
			TextColor3 = if mode == "Lost" then Config.Colors[2] else ACCENT,
		}
	)
	if mode == "Start" then
		label(
			content,
			"Description",
			"Соединяй руны. Запускай цепную реакцию.",
			15,
			{ Position = UDim2.fromOffset(28, 233), Size = UDim2.fromOffset(444, 28), TextColor3 = MUTED }
		)
		local rules = {
			"Смахни руну или выбери две рядом",
			"Собирай линии из 3 и больше",
			"Набери 1000 очков за 20 ходов",
		}
		for i, text in rules do
			label(content, "Step" .. i, "0" .. i, 12, {
				Position = UDim2.fromOffset(53, 277 + (i - 1) * 35),
				Size = UDim2.fromOffset(29, 26),
				TextColor3 = ACCENT,
			})
			label(content, "Rule" .. i, text, 15, {
				Position = UDim2.fromOffset(94, 277 + (i - 1) * 35),
				Size = UDim2.fromOffset(365, 26),
				TextXAlignment = Enum.TextXAlignment.Left,
			})
		end
	else
		local score = label(
			content,
			"FinalScore",
			"0",
			52,
			{ Position = UDim2.fromOffset(30, 252), Size = UDim2.fromOffset(440, 62), Font = Enum.Font.GothamBold }
		)
		local note = label(
			content,
			"FinalNote",
			"",
			15,
			{ Position = UDim2.fromOffset(35, 325), Size = UDim2.fromOffset(430, 44), TextColor3 = MUTED }
		)
		table.insert(self.resultScores, score)
		table.insert(self.resultNotes, note)
	end
	local action =
		button(content, "PlayButton", if mode == "Start" then "ИГРАТЬ   →" else "ИГРАТЬ СНОВА   →")
	action.Position = UDim2.fromOffset(42, 408)
	action.Size = UDim2.fromOffset(416, 54)
	action.Activated:Connect(function()
		if self.onStart then
			self.onStart()
		end
	end)
	label(
		content,
		"Footnote",
		if mode == "Start"
			then "8 × 8    /    6 РУН    /    БЕСКОНЕЧНЫЕ ВОЗМОЖНОСТИ"
			else "Каждый раунд — новая комбинация",
		10,
		{ Position = UDim2.fromOffset(20, 480), Size = UDim2.fromOffset(460, 20), TextColor3 = MUTED }
	)
	self:buttonFeedback(action)
	return screen, action
end

function UI.new(parent: PlayerGui): View
	local self = setmetatable(
		{
			chips = {},
			tweens = {},
			preview = {},
			restoring = {},
			runes = Runes.new(Config.AtlasImageId),
			values = {},
			modalCards = {},
			resultScores = {},
			resultNotes = {},
			generation = 0,
			particles = 0,
		} :: any,
		UI
	) :: View
	self.gui = node("ScreenGui", "RuneCascadeGui", parent, {
		ResetOnSpawn = false,
		DisplayOrder = 10,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
	})
	local backgroundGui = node("ScreenGui", "RuneCascadeBackground", parent, {
		ResetOnSpawn = false,
		DisplayOrder = 9,
		ScreenInsets = Enum.ScreenInsets.None,
	})
	self.backgroundGui = backgroundGui
	local backdrop = node("Frame", "Backdrop", backgroundGui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK })
	node(
		"UIGradient",
		"Atmosphere",
		backdrop,
		{ Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(106, 129, 176)), Rotation = 35 }
	)
	for _, side in { -1, 1 } do
		local ornament = node("Frame", "Orbit", backdrop, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(if side == -1 then 0 else 1, 0.5),
			Size = UDim2.fromOffset(500, 500),
			Rotation = 45,
			BackgroundTransparency = 1,
		})
		stroke(ornament, Color3.fromRGB(74, 108, 146), 1, 0.87)
		corner(ornament, 100)
	end
	self.root = node("Frame", "SafeRoot", self.gui, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	self.soundButton = button(self.root, "SoundButton", "ЗВУК: ВКЛ")
	self.soundButton.Position = UDim2.new(1, -112, 0, 12)
	self.soundButton.Size = UDim2.fromOffset(100, 32)
	self.soundButton.ZIndex = 150
	self.soundButton.BackgroundColor3 = PANEL
	self.soundButton.TextSize = 10
	self:buttonFeedback(self.soundButton)
	self:setSoundEnabled(true)
	self.soundButton.Activated:Connect(function()
		if self.onToggleSound then
			self:setSoundEnabled(self.onToggleSound())
		end
	end)
	self.game = node(
		"Frame",
		"GameScreen",
		self.root,
		{ Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }
	)
	self.header = node("Frame", "Header", self.game, { BackgroundTransparency = 1 })
	self.title = label(self.header, "Title", "RUNE CASCADE", 27, { Font = Enum.Font.GothamBlack, TextColor3 = WHITE })
	self.subtitle = label(
		self.header,
		"Subtitle",
		"СОБИРАЙ РУНЫ · УМНОЖАЙ МАГИЮ",
		10,
		{ TextColor3 = MUTED }
	)
	self.stats = node("Frame", "Stats", self.header, { BackgroundTransparency = 1 })
	for i, text in { "СЧЁТ", "ЦЕЛЬ", "ХОДЫ", "КАСКАД" } do
		local card = node("Frame", "Stat" .. i, self.stats, { BackgroundColor3 = PANEL })
		corner(card, 10)
		stroke(card, Color3.fromRGB(78, 105, 145), 1, 0.7)
		label(
			card,
			"Caption",
			text,
			9,
			{ Position = UDim2.fromScale(0, 0.12), Size = UDim2.fromScale(1, 0.25), TextColor3 = MUTED }
		)
		self.values[i] = label(card, "Value", ({ "0", "1000", "20", "×1" })[i], 22, {
			Position = UDim2.fromScale(0, 0.39),
			Size = UDim2.fromScale(1, 0.48),
			Font = Enum.Font.GothamBold,
			TextColor3 = if i == 3 then Config.Colors[4] else WHITE,
			TextScaled = true,
		})
	end
	self.displayedScore = node("NumberValue", "DisplayedScore", self.gui, { Value = 0 })
	self.displayedScore.Changed:Connect(function(value: number)
		self.values[1].Text = tostring(math.round(value))
	end)
	self.boardPanel = node("Frame", "Board", self.game, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(17, 25, 44),
	})
	self.boardScale = node("UIScale", "CascadeScale", self.boardPanel, { Scale = 1 })
	corner(self.boardPanel, 18)
	stroke(self.boardPanel, Color3.fromRGB(80, 116, 155), 1.5, 0.4)
	node("UIAspectRatioConstraint", "Square", self.boardPanel, { AspectRatio = 1 })
	node("UISizeConstraint", "BoardLimit", self.boardPanel, { MaxSize = Vector2.new(560, 560) })
	self.well = node("Frame", "Well", self.boardPanel, {
		Position = UDim2.fromOffset(9, 9),
		Size = UDim2.new(1, -18, 1, -18),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	})
	self.dragShadow = node("Frame", "DragShadow", self.well, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.12, 0.12),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55,
		Visible = false,
		ZIndex = 19,
	})
	corner(self.dragShadow, 10)
	for cell = 1, 64 do
		local slot = node("Frame", "Slot" .. cell, self.well, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position(cell),
			Size = UDim2.fromScale(0.114, 0.114),
			BackgroundColor3 = Color3.fromRGB(9, 16, 31),
		})
		corner(slot, 9)
	end
	self.fx = node(
		"Frame",
		"Effects",
		self.boardPanel,
		{ Position = self.well.Position, Size = self.well.Size, BackgroundTransparency = 1, ZIndex = 30 }
	)
	self.blocker = node(
		"Frame",
		"InputBlocker",
		self.boardPanel,
		{ Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = true, Visible = false, ZIndex = 40 }
	)
	self.footer = node("Frame", "Footer", self.game, { BackgroundTransparency = 1 })
	local track =
		node("Frame", "ProgressTrack", self.footer, { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = PANEL })
	corner(track, 3)
	self.progress = node("Frame", "Fill", track, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = ACCENT })
	corner(self.progress, 3)
	self.status = label(
		self.footer,
		"Status",
		"Смахни руну или выбери её соседа",
		12,
		{ Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, 32), TextColor3 = MUTED }
	)
	self.restart = button(self.footer, "RestartButton", "НОВЫЙ РАУНД")
	self:buttonFeedback(self.restart)
	self.restart.BackgroundColor3 = PANEL
	self.restart.TextColor3 = MUTED
	self.restart.TextSize = 11
	self.restart.Activated:Connect(function()
		if self.onStart then
			self.onStart()
		end
	end)
	self.combo = label(self.game, "Combo", "", 25, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		TextColor3 = Config.Colors[4],
		Font = Enum.Font.GothamBlack,
		TextTransparency = 1,
		ZIndex = 55,
	})
	self.flash = node(
		"Frame",
		"Flash",
		self.root,
		{ Size = UDim2.fromScale(1, 1), BackgroundColor3 = ACCENT, BackgroundTransparency = 1, ZIndex = 60 }
	)
	self.startScreen, self.startButton = modal(self, "StartScreen", "Start")
	self.victoryScreen, self.victoryButton = modal(self, "VictoryScreen", "Won")
	self.defeatScreen, self.defeatButton = modal(self, "DefeatScreen", "Lost")
	self.root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:cancelGesture()
		self:layout()
	end)
	local focusConnection = UserInputService.WindowFocusReleased:Connect(function()
		self:cancelGesture()
	end)
	self.gui.Destroying:Connect(function()
		self:cancel()
		self.runes:destroy()
		focusConnection:Disconnect()
	end)
	self:layout()
	self:reveal(self.startScreen)
	return self
end

function UI.layout(self: View)
	local width, height = self.root.AbsoluteSize.X, self.root.AbsoluteSize.Y
	if width <= 0 or height <= 0 then
		return
	end
	local landscape = width / height >= 1.6 and height < 600
	local side = math.max(
		120,
		math.min(560, if landscape then math.min(height - 28, width - 340) else math.min(width - 28, height - 234))
	)
	self.boardPanel.Size = UDim2.fromOffset(side, side)
	local left, top = (width - side) / 2, (height - side) / 2
	if landscape then
		local gutter = math.max(130, left - 28)
		self.header.Position = UDim2.fromOffset(12, height / 2 - 127)
		self.header.Size = UDim2.fromOffset(gutter, 254)
		self.title.Size = UDim2.new(1, 0, 0, 52)
		self.title.TextSize = 20
		self.subtitle.Visible = false
		self.stats.Position = UDim2.fromOffset(0, 65)
		self.stats.Size = UDim2.new(1, 0, 0, 180)
		for i = 1, 4 do
			local card = self.values[i].Parent :: Frame
			card.Position = UDim2.new(((i - 1) % 2) * 0.5, 2, math.floor((i - 1) / 2) * 0.5, 2)
			card.Size = UDim2.new(0.5, -4, 0.5, -4)
		end
		self.footer.Position = UDim2.fromOffset(left + side + 16, height / 2 - 68)
		self.footer.Size = UDim2.fromOffset(gutter, 136)
		self.status.Size = UDim2.new(1, 0, 0, 70)
		self.restart.Position = UDim2.fromOffset(0, 94)
		self.restart.Size = UDim2.new(1, 0, 0, 38)
	else
		self.header.Position = UDim2.fromOffset(left, top - 111)
		self.header.Size = UDim2.fromOffset(side, 103)
		self.title.Size = UDim2.new(1, 0, 0, 34)
		self.title.TextSize = if width < 450 then 24 else 27
		self.subtitle.Visible = true
		self.subtitle.Position = UDim2.fromOffset(0, 33)
		self.subtitle.Size = UDim2.new(1, 0, 0, 18)
		self.stats.Position = UDim2.fromOffset(0, 57)
		self.stats.Size = UDim2.new(1, 0, 0, 46)
		for i = 1, 4 do
			local card = self.values[i].Parent :: Frame
			card.Position = UDim2.new((i - 1) / 4, 3, 0, 0)
			card.Size = UDim2.new(0.25, -6, 1, 0)
		end
		self.footer.Position = UDim2.fromOffset(left, top + side + 14)
		self.footer.Size = UDim2.fromOffset(side, 99)
		self.status.Size = UDim2.new(1, 0, 0, 32)
		self.restart.Position = UDim2.new(0.5, -85, 0, 55)
		self.restart.Size = UDim2.fromOffset(170, 34)
	end
	self.combo.Position = UDim2.fromOffset(width / 2, top + 25)
	self.combo.Size = UDim2.fromOffset(side, 42)
	for _, card in self.modalCards do
		local responsiveScale = card:FindFirstChild("ResponsiveScale") :: UIScale
		responsiveScale.Scale = math.min(1, (width - 28) / 500, (height - 20) / 520)
	end
	self.gui:SetAttribute("Layout", if landscape then "Landscape" else "Portrait")
end

function UI.makeChip(self: View, cell: number, kind: number): TextButton
	local chip: TextButton = node("TextButton", "Chip" .. cell, self.well, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position(cell),
		Size = UDim2.fromScale(0.111, 0.111),
		BackgroundColor3 = Config.Colors[kind],
		Text = Config.Symbols[kind],
		TextColor3 = Color3.fromRGB(17, 30, 48),
		TextScaled = true,
		Font = Enum.Font.GothamBold,
		AutoButtonColor = false,
		ZIndex = 10,
	})
	chip:SetAttribute("Cell", cell)
	chip:SetAttribute("Kind", kind)
	corner(chip, 9)
	stroke(chip, WHITE, 1, 0.72)
	node("UIPadding", "SymbolPadding", chip, {
		PaddingTop = UDim.new(0.12, 0),
		PaddingBottom = UDim.new(0.12, 0),
		PaddingLeft = UDim.new(0.12, 0),
		PaddingRight = UDim.new(0.12, 0),
	})
	node(
		"UIGradient",
		"Enamel",
		chip,
		{ Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(180, 202, 225)) }
	)
	node("UIScale", "Pulse", chip, { Scale = 1 })
	self.runes:attach(chip, kind)
	chip.InputBegan:Connect(function(input: InputObject)
		self:beginGesture(chip:GetAttribute("Cell") :: number, input)
	end)
	chip.Activated:Connect(function(input: InputObject)
		-- Mouse/touch completion is owned by the gesture, regardless of event ordering.
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
			and self.onCell
		then
			self.onCell(chip:GetAttribute("Cell") :: number)
		end
	end)
	return chip
end

function UI.direction(cell: number, delta: Vector2, previousAxis: string?): (number?, string, number)
	local axis = if math.abs(delta.X) == math.abs(delta.Y)
		then previousAxis or "X"
		elseif math.abs(delta.X) > math.abs(delta.Y) then "X"
		else "Y"
	local amount = if axis == "X" then delta.X else delta.Y
	local step = if amount >= 0 then 1 else -1
	local row, column = math.floor((cell - 1) / 8), (cell - 1) % 8
	local nextRow = row + (if axis == "Y" then step else 0)
	local nextColumn = column + (if axis == "X" then step else 0)
	local neighbor = if nextRow >= 0
			and nextRow < 8
			and nextColumn >= 0
			and nextColumn < 8
		then nextRow * 8 + nextColumn + 1
		else nil
	return neighbor, axis, amount
end

function UI.restoreChip(self: View, cell: number, animated: boolean)
	local chip = self.chips[cell]
	if not chip or not chip.Parent then
		return
	end
	local chosen = self.selected == cell
	self:stopTweens(chip)
	self:stopTweens(chip:FindFirstChild("Pulse") :: UIScale)
	self:stopTweens(chip:FindFirstChild("Outline") :: UIStroke)
	chip.ZIndex, chip.Rotation = 10, 0
	chip.BackgroundTransparency, chip.TextTransparency = 0, 0
	local outline = chip:FindFirstChild("Outline") :: UIStroke
	outline.Color, outline.Thickness, outline.Transparency = WHITE, if chosen then 3 else 1, if chosen then 0 else 0.72
	local scale = chip:FindFirstChild("Pulse") :: UIScale
	if animated then
		local movement = self:tween(chip, 0.09, { Position = position(cell) })
		self.restoring[cell] = movement
		movement.Completed:Once(function()
			if self.restoring[cell] == movement then
				self.restoring[cell] = nil
			end
		end)
		self:tween(scale, 0.09, { Scale = if chosen then 1.03 else 1 })
	else
		self.restoring[cell] = nil
		chip.Position = position(cell)
		scale.Scale = if chosen then 1.03 else 1
	end
end

function UI.restorePreview(self: View, animated: boolean)
	self.dragShadow.Visible = false
	local preview = self.preview
	self.preview = {}
	for cell in preview do
		self:restoreChip(cell, animated)
	end
end

function UI.disconnectGesture(self: View)
	local gesture = self.gesture
	self.gesture = nil
	if gesture then
		for _, connection in gesture.connections do
			connection:Disconnect()
		end
	end
	self.gui:SetAttribute("GestureConnections", 0)
end

function UI.cancelGesture(self: View)
	self:disconnectGesture()
	self:restorePreview(false)
	for cell in table.clone(self.restoring) do
		self:restoreChip(cell, false)
	end
end

function UI.updateGesture(self: View, point: Vector2)
	local gesture = self.gesture
	if not gesture then
		return
	end
	local origin, size = self.well.AbsolutePosition, self.well.AbsoluteSize
	if point.X < origin.X or point.Y < origin.Y or point.X >= origin.X + size.X or point.Y >= origin.Y + size.Y then
		self:endGesture(true)
		return
	end
	gesture.delta = point - gesture.origin
	local neighbor, axis, amount = UI.direction(gesture.cell, gesture.delta, gesture.axis)
	gesture.axis = axis
	gesture.crossed = gesture.crossed or math.abs(amount) >= gesture.threshold
	if not gesture.dragging then
		if math.abs(amount) < math.max(6, gesture.threshold * 0.5) then
			return
		end
		gesture.dragging = true
		local chip = self.chips[gesture.cell]
		chip.ZIndex = 20
		local outline = chip:FindFirstChild("Outline") :: UIStroke
		outline.Thickness, outline.Transparency = 3, 0
		local scale = chip:FindFirstChild("Pulse") :: UIScale
		self:stopTweens(scale)
		self:tween(scale, 0.08, { Scale = 1.055 })
		self.dragShadow.Visible = true
	end
	for cell in self.preview do
		if cell ~= gesture.cell and cell ~= neighbor then
			self:restoreChip(cell, false)
			self.preview[cell] = nil
		end
	end
	local distance = math.clamp(amount / math.max(1, self.well.AbsoluteSize.X), -1 / 8, 1 / 8)
	if not neighbor then
		distance *= 0.22
	end
	local offset = if axis == "X" then UDim2.fromScale(distance, 0) else UDim2.fromScale(0, distance)
	local chip = self.chips[gesture.cell]
	chip.Position = position(gesture.cell) + offset
	self.dragShadow.Position = chip.Position + UDim2.fromOffset(0, 4)
	if neighbor then
		if not self.preview[neighbor] then
			self:restoreChip(neighbor, false)
		end
		self.preview[neighbor] = true
		self.chips[neighbor].Position = position(neighbor)
			- (if axis == "X" then UDim2.fromScale(distance * 0.2, 0) else UDim2.fromScale(0, distance * 0.2))
	end
end

function UI.endGesture(self: View, cancelled: boolean)
	local gesture = self.gesture
	if not gesture then
		return
	end
	local neighbor, _, amount = UI.direction(gesture.cell, gesture.delta, gesture.axis)
	self:disconnectGesture()
	if not cancelled and neighbor and math.abs(amount) >= gesture.threshold and self.onSwipe then
		self.gui:SetAttribute("LastGesture", "Swipe")
		self.onSwipe(gesture.cell, neighbor)
		return
	end
	local tap = not cancelled and not gesture.crossed
	self.gui:SetAttribute("LastGesture", if tap then "Tap" else "Cancelled")
	self:restorePreview(true)
	if tap and self.onCell then
		self.onCell(gesture.cell)
	end
end

function UI.beginGesture(self: View, cell: number, input: InputObject)
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
		return
	end
	local state = self.gui:GetAttribute("State")
	if self.gesture or not self.game.Visible or (state ~= "Idle" and state ~= "Selected") then
		return
	end
	local chip = self.chips[cell]
	if not chip then
		return
	end
	self:cancelGesture()
	local gesture = {
		input = input,
		cell = cell,
		origin = Vector2.new(input.Position.X, input.Position.Y),
		axis = nil :: string?,
		crossed = false,
		dragging = false,
		delta = Vector2.zero,
		threshold = math.max(12, self.well.AbsoluteSize.X * 0.111 * 0.24),
		connections = {} :: { RBXScriptConnection },
	}
	self.gesture = gesture
	self.preview[cell] = true
	self.gui:SetAttribute("LastInputType", kind.Name)
	self.gui:SetAttribute("GestureCell", cell)
	local scale = chip:FindFirstChild("Pulse") :: UIScale
	self:stopTweens(scale)
	self:tween(scale, 0.035, { Scale = 0.985 })
	table.insert(
		gesture.connections,
		UserInputService.InputChanged:Connect(function(changed: InputObject)
			if
				changed == input
				or (
					kind == Enum.UserInputType.MouseButton1
					and changed.UserInputType == Enum.UserInputType.MouseMovement
				)
			then
				self:updateGesture(Vector2.new(changed.Position.X, changed.Position.Y))
			end
		end)
	)
	table.insert(
		gesture.connections,
		UserInputService.InputEnded:Connect(function(ended: InputObject)
			if ended == input or (kind == Enum.UserInputType.MouseButton1 and ended.UserInputType == kind) then
				self:updateGesture(Vector2.new(ended.Position.X, ended.Position.Y))
				self:endGesture(ended.UserInputState == Enum.UserInputState.Cancel)
			end
		end)
	)
	table.insert(
		gesture.connections,
		input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			if input.UserInputState == Enum.UserInputState.Cancel then
				self:endGesture(true)
			end
		end)
	)
	table.insert(
		gesture.connections,
		chip.Destroying:Connect(function()
			self:cancelGesture()
		end)
	)
	self.gui:SetAttribute("GestureConnections", #gesture.connections)
end

function UI.render(self: View, board: Types.Board)
	self:cancelGesture()
	for _, chip in self.chips do
		chip:Destroy()
	end
	table.clear(self.chips)
	for cell, kind in board do
		self.chips[cell] = self:makeChip(cell, kind)
	end
end

function UI.setState(self: View, state: Types.State)
	if state ~= "Idle" and state ~= "Selected" and self.gesture then
		self:cancelGesture()
	end
	self.gui:SetAttribute("State", state)
	local enabled = state == "Idle" or state == "Selected" or state == "GameOver"
	self.blocker.Visible = not enabled or state == "GameOver"
	self.restart.Interactable = enabled
	self.restart.TextTransparency = if enabled then 0 else 0.6
	self.startButton.Interactable = enabled
	self.victoryButton.Interactable = enabled
	self.defeatButton.Interactable = enabled
end

function UI.select(self: View, cell: number?)
	local previous = if self.selected then self.chips[self.selected] else nil
	if previous then
		local outline = previous:FindFirstChild("Outline") :: UIStroke
		outline.Transparency = 0.72
		outline.Thickness = 1
		self:stopTweens(previous:FindFirstChild("Pulse") :: UIScale)
		self:tween(previous:FindFirstChild("Pulse") :: UIScale, 0.1, { Scale = 1 })
	end
	self.selected = cell
	self.gui:SetAttribute("SelectedCell", cell or 0)
	if cell then
		local chip = self.chips[cell]
		local outline = chip:FindFirstChild("Outline") :: UIStroke
		outline.Transparency = 0
		outline.Thickness = 3
		local scale = chip:FindFirstChild("Pulse") :: UIScale
		self:stopTweens(scale)
		self:tween(scale, 0.1, { Scale = 1.03 })
	end
end

function UI.statsUpdate(self: View, score: number, moves: number, multiplier: number)
	self:stopTweens(self.displayedScore)
	if score == 0 then
		self.displayedScore.Value = 0
	else
		self:tween(self.displayedScore, 0.18, { Value = score })
	end
	self.values[3].Text = tostring(moves)
	self.values[4].Text = "×" .. multiplier
	self.gui:SetAttribute("Score", score)
	self.gui:SetAttribute("Moves", moves)
	self.gui:SetAttribute("Multiplier", multiplier)
	self:tween(self.progress, 0.2, { Size = UDim2.fromScale(math.clamp(score / Config.Goal, 0, 1), 1) })
end

function UI.rename(self: View)
	for cell, chip in self.chips do
		chip.Name = "Chip" .. cell
		chip:SetAttribute("Cell", cell)
	end
end

function UI.swap(self: View, a: number, b: number): boolean
	local token, started = self.generation, os.clock()
	local first, second = self.chips[a], self.chips[b]
	-- A rapid second tap may start a swap while its cosmetic return is still playing.
	self:stopTweens(first)
	self:stopTweens(second)
	self:stopTweens(first:FindFirstChild("Pulse") :: UIScale)
	self:stopTweens(second:FindFirstChild("Pulse") :: UIScale)
	local batch = {
		self:tween(first, Config.SwapTime, { Position = position(b) }, Enum.EasingStyle.Quint),
		self:tween(second, Config.SwapTime, { Position = position(a) }, Enum.EasingStyle.Quint),
	}
	self.dragShadow.Visible = false
	if not self:await(batch, token, started, Config.SwapTime) then
		return false
	end
	self.chips[a], self.chips[b] = second, first
	self:rename()
	self:restorePreview(false)
	self:restoreChip(a, false)
	self:restoreChip(b, false)
	return true
end

function UI.shake(self: View, a: number, b: number): boolean
	local token = self.generation
	for _, cell in { a, b } do
		local outline = self.chips[cell]:FindFirstChild("Outline") :: UIStroke
		outline.Color, outline.Transparency, outline.Thickness = Color3.fromRGB(218, 104, 124), 0.15, 3
	end
	for _, angle in { -6, 5, 0 } do
		local started = os.clock()
		local batch = {
			self:tween(self.chips[a], Config.ShakeTime / 3, { Rotation = angle }),
			self:tween(self.chips[b], Config.ShakeTime / 3, { Rotation = angle }),
		}
		if not self:await(batch, token, started, Config.ShakeTime / 3) then
			return false
		end
	end
	return true
end

function UI.scatter(self: View, cell: number, color: Color3)
	local token = self.generation
	for side = -1, 1, 2 do
		if self.particles >= Config.ParticleLimit then
			break
		end
		self.particles += 1
		local particle = node("Frame", "Spark", self.fx, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position(cell),
			Size = UDim2.fromOffset(5, 5),
			Rotation = 45,
			BackgroundColor3 = color,
		})
		self:tween(particle, 0.4, {
			Position = particle.Position + UDim2.fromOffset(side * (12 + cell % 17), -14 - cell % 21),
			Rotation = 135,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(1, 1),
		}).Completed
			:Once(function()
				particle:Destroy()
				if token == self.generation then
					self.particles -= 1
				end
			end)
	end
end

function UI.clear(self: View, wave: Types.Wave)
	local long = false
	for _, line in wave.lines do
		local first, last = position(line.cells[1]), position(line.cells[#line.cells])
		local popup = label(self.fx, "Points", "+" .. (line.points * wave.multiplier), 25, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale((first.X.Scale + last.X.Scale) / 2, (first.Y.Scale + last.Y.Scale) / 2),
			Size = UDim2.fromOffset(120, 44),
			Font = Enum.Font.GothamBlack,
			TextStrokeTransparency = 0.35,
			TextStrokeColor3 = INK,
		})
		local tween = self:tween(
			popup,
			0.85,
			{ Position = popup.Position - UDim2.fromOffset(0, 38), TextTransparency = 1, TextStrokeTransparency = 1 }
		)
		tween.Completed:Once(function()
			popup:Destroy()
		end)
		if #line.cells >= 4 then
			long = true
		end
	end
	if wave.multiplier >= 2 then
		self:feedback("Cascade", wave.multiplier)
		local token = self.generation
		self:stopTweens(self.boardScale)
		self.boardScale.Scale = 1
		self:tween(self.boardScale, 0.07, { Scale = 1 + math.min(0.025, (wave.multiplier - 1) * 0.008) }).Completed
			:Once(function(playback: Enum.PlaybackState)
				if playback == Enum.PlaybackState.Completed and self.generation == token then
					self:tween(self.boardScale, 0.13, { Scale = 1 })
				end
			end)
		self.combo.Text = "КОМБО ×" .. wave.multiplier
		self.combo.TextTransparency = 0
		self:tween(self.combo, 0.8, { TextTransparency = 1 })
	else
		self:feedback(if long then "MatchLong" else "Match3")
	end
	if long then
		self.flash.BackgroundTransparency = 0.92
		self:tween(self.flash, 0.25, { BackgroundTransparency = 1 })
	end
	local token = self.generation
	for _, phase in
		{
			{ time = Config.AnticipationTime, scale = 1.04, fade = false },
			{ time = Config.GrowTime, scale = 1.18, fade = false },
			{ time = Config.ClearTime - Config.AnticipationTime - Config.GrowTime, scale = 0.12, fade = true },
		}
	do
		local started = os.clock()
		local batch: { Tween } = {}
		for _, cell in wave.cells do
			local chip = self.chips[cell]
			table.insert(
				batch,
				self:tween(chip:FindFirstChild("Pulse") :: UIScale, phase.time, { Scale = phase.scale })
			)
			if phase.fade then
				self:scatter(cell, chip.BackgroundColor3)
				table.insert(
					batch,
					self:tween(chip:FindFirstChild("Outline") :: UIStroke, phase.time, { Transparency = 1 })
				)
				table.insert(batch, self:tween(chip, phase.time, { BackgroundTransparency = 1, TextTransparency = 1 }))
			end
		end
		if not self:await(batch, token, started, phase.time) then
			return false
		end
	end
	for _, cell in wave.cells do
		self.chips[cell]:Destroy()
		self.chips[cell] = nil
	end
	return true
end

function UI.dropTiming(from: number, to: number, budget: number): (number, number)
	local distance = math.clamp(math.abs(to - from) / 8, 1, 9)
	local delayTime = ((to - 1) % 8) / 7 * Config.StaggerTime
	return (budget - Config.StaggerTime) * (0.55 + 0.45 * math.sqrt(distance / 9)), delayTime
end

function UI.fall(self: View, movements: { Types.Movement }): boolean
	local token, started = self.generation, os.clock()
	local old = table.clone(self.chips)
	for _, movement in movements do
		self.chips[movement.from] = nil
	end
	local batch: { Tween } = {}
	for _, movement in movements do
		local chip = old[movement.from]
		self.chips[movement.to] = chip
		local duration, delayTime = UI.dropTiming(movement.from, movement.to, Config.FallTime)
		table.insert(
			batch,
			self:tween(chip, duration, { Position = position(movement.to) }, Enum.EasingStyle.Back, delayTime)
		)
	end
	if not self:await(batch, token, started, Config.FallTime) then
		return false
	end
	self:rename()
	return true
end

function UI.refill(self: View, spawns: { Types.Movement }): boolean
	local token, started = self.generation, os.clock()
	local batch: { Tween } = {}
	for _, spawn in spawns do
		local chip = self:makeChip(spawn.to, spawn.kind)
		chip.Position = position(spawn.from)
		self.chips[spawn.to] = chip
		local duration, delayTime = UI.dropTiming(spawn.from, spawn.to, Config.RefillTime)
		table.insert(
			batch,
			self:tween(chip, duration, { Position = position(spawn.to) }, Enum.EasingStyle.Back, delayTime)
		)
	end
	return self:await(batch, token, started, Config.RefillTime)
end

function UI.shuffle(self: View, board: Types.Board): boolean
	self:feedback("Shuffle")
	self.status.Text = "Новых ходов нет — перемешиваем руны"
	local token = self.generation
	for _, transparency in { 1, 0 } do
		local started = os.clock()
		local batch: { Tween } = {}
		if transparency == 0 then
			self:render(board)
			for _, chip in self.chips do
				chip.BackgroundTransparency, chip.TextTransparency = 1, 1
			end
		end
		for _, chip in self.chips do
			table.insert(
				batch,
				self:tween(
					chip,
					Config.ShuffleTime / 2,
					{ BackgroundTransparency = transparency, TextTransparency = transparency }
				)
			)
		end
		if not self:await(batch, token, started, Config.ShuffleTime / 2) then
			return false
		end
	end
	return true
end

function UI.showGame(self: View)
	self.startScreen.Visible, self.victoryScreen.Visible, self.defeatScreen.Visible = false, false, false
	self.game.Visible = true
	self.gui:SetAttribute("Screen", "Game")
end

function UI.finish(self: View, snapshot: Types.Snapshot)
	local won = snapshot.outcome == "Won"
	self.victoryScreen.Visible = won
	self.defeatScreen.Visible = not won
	for _, score in self.resultScores do
		score.Text = tostring(snapshot.score) .. "  ОЧКОВ"
	end
	for _, note in self.resultNotes do
		note.Text = if won
			then "Цель 1000 достигнута! Осталось ходов: " .. snapshot.moves
			else "Ходы закончились. До цели не хватило " .. math.max(
				0,
				Config.Goal - snapshot.score
			) .. " очков."
	end
	self:reveal(if won then self.victoryScreen else self.defeatScreen)
	self.gui:SetAttribute("Screen", if won then "Victory" else "Defeat")
end

return UI
