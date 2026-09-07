--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Config = require(ReplicatedStorage.Shared.RuneCascade.Config)
local Types = require(ReplicatedStorage.Shared.RuneCascade.Types)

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
	tweens: { [Tween]: boolean },
	startScreen: Frame,
	victoryScreen: Frame,
	defeatScreen: Frame,
	modalCards: { Frame },
	startButton: TextButton,
	victoryButton: TextButton,
	defeatButton: TextButton,
	resultScores: { TextLabel },
	resultNotes: { TextLabel },
	onCell: ((number) -> ())?,
	onStart: (() -> ())?,
	selected: number?,
	generation: number,
}
export type View = typeof(setmetatable({} :: Fields, UI))

function UI.tween(
	self: View,
	object: Instance,
	duration: number,
	goals: { [string]: any },
	style: Enum.EasingStyle?
): Tween
	local tween = TweenService:Create(
		object,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goals
	)
	self.tweens[tween] = true
	tween.Completed:Once(function()
		self.tweens[tween] = nil
	end)
	tween:Play()
	return tween
end

function UI.cancel(self: View)
	self.generation += 1
	for tween in self.tweens do
		tween:Cancel()
	end
	table.clear(self.tweens)
	for _, child in self.fx:GetChildren() do
		child:Destroy()
	end
	self.combo.TextTransparency = 1
	self.flash.BackgroundTransparency = 1
	self.selected = nil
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
	corner(card, 24)
	stroke(card, Color3.fromRGB(95, 126, 170), 1, 0.55)
	node(
		"UIGradient",
		"Gradient",
		card,
		{ Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(155, 176, 210)), Rotation = 75 }
	)
	node("UIScale", "ResponsiveScale", card, { Scale = 1 })
	table.insert(self.modalCards, card)
	for i = 1, 6 do
		local rune = label(card, "Rune" .. i, Config.Symbols[i], 22, {
			Position = UDim2.fromOffset(123 + (i - 1) * 44, 26),
			Size = UDim2.fromOffset(34, 34),
			BackgroundTransparency = 0,
			BackgroundColor3 = Config.Colors[i],
			TextColor3 = INK,
		})
		corner(rune, 9)
	end
	label(
		card,
		"Eyebrow",
		if mode == "Start" then "АРКАННАЯ ГОЛОВОЛОМКА" else "RUNE CASCADE",
		12,
		{ Position = UDim2.fromOffset(20, 83), Size = UDim2.fromOffset(460, 20), TextColor3 = ACCENT }
	)
	label(
		card,
		"Title",
		if mode == "Start" then "RUNE" elseif mode == "Won" then "ПОБЕДА" else "ЕЩЁ ОДИН",
		50,
		{ Position = UDim2.fromOffset(20, 110), Size = UDim2.fromOffset(460, 62), Font = Enum.Font.GothamBlack }
	)
	label(
		card,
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
			card,
			"Description",
			"Соединяй руны. Запускай цепную реакцию.",
			15,
			{ Position = UDim2.fromOffset(28, 233), Size = UDim2.fromOffset(444, 28), TextColor3 = MUTED }
		)
		local rules = {
			"Выбери две соседние руны",
			"Собирай линии из 3 и больше",
			"Набери 1000 очков за 20 ходов",
		}
		for i, text in rules do
			label(card, "Step" .. i, "0" .. i, 12, {
				Position = UDim2.fromOffset(53, 277 + (i - 1) * 35),
				Size = UDim2.fromOffset(29, 26),
				TextColor3 = ACCENT,
			})
			label(card, "Rule" .. i, text, 15, {
				Position = UDim2.fromOffset(94, 277 + (i - 1) * 35),
				Size = UDim2.fromOffset(365, 26),
				TextXAlignment = Enum.TextXAlignment.Left,
			})
		end
	else
		local score = label(
			card,
			"FinalScore",
			"0",
			52,
			{ Position = UDim2.fromOffset(30, 252), Size = UDim2.fromOffset(440, 62), Font = Enum.Font.GothamBold }
		)
		local note = label(
			card,
			"FinalNote",
			"",
			15,
			{ Position = UDim2.fromOffset(35, 325), Size = UDim2.fromOffset(430, 44), TextColor3 = MUTED }
		)
		table.insert(self.resultScores, score)
		table.insert(self.resultNotes, note)
	end
	local action =
		button(card, "PlayButton", if mode == "Start" then "ИГРАТЬ   →" else "ИГРАТЬ СНОВА   →")
	action.Position = UDim2.fromOffset(42, 408)
	action.Size = UDim2.fromOffset(416, 54)
	action.Activated:Connect(function()
		if self.onStart then
			self.onStart()
		end
	end)
	label(
		card,
		"Footnote",
		if mode == "Start"
			then "8 × 8    /    6 РУН    /    БЕСКОНЕЧНЫЕ ВОЗМОЖНОСТИ"
			else "Каждый раунд — новая комбинация",
		10,
		{ Position = UDim2.fromOffset(20, 480), Size = UDim2.fromOffset(460, 20), TextColor3 = MUTED }
	)
	return screen, action
end

function UI.new(parent: PlayerGui): View
	local self = setmetatable(
		{ chips = {}, tweens = {}, values = {}, modalCards = {}, resultScores = {}, resultNotes = {}, generation = 0 } :: any,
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
	self.boardPanel = node("Frame", "Board", self.game, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(17, 25, 44),
	})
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
		"Выбери руну и её соседа",
		12,
		{ Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, 32), TextColor3 = MUTED }
	)
	self.restart = button(self.footer, "RestartButton", "НОВЫЙ РАУНД")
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
		self:layout()
	end)
	self:layout()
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
	chip.Activated:Connect(function()
		if self.onCell then
			self.onCell(chip:GetAttribute("Cell") :: number)
		end
	end)
	return chip
end

function UI.render(self: View, board: Types.Board)
	for _, chip in self.chips do
		chip:Destroy()
	end
	table.clear(self.chips)
	for cell, kind in board do
		self.chips[cell] = self:makeChip(cell, kind)
	end
end

function UI.setState(self: View, state: Types.State)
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
		self:tween(previous:FindFirstChild("Pulse") :: UIScale, 0.1, { Scale = 1 })
	end
	self.selected = cell
	self.gui:SetAttribute("SelectedCell", cell or 0)
	if cell then
		local chip = self.chips[cell]
		local outline = chip:FindFirstChild("Outline") :: UIStroke
		outline.Transparency = 0
		outline.Thickness = 3
		local token = self.generation
		local pulse = self:tween(chip:FindFirstChild("Pulse") :: UIScale, 0.1, { Scale = 1.08 })
		pulse.Completed:Once(function()
			if self.generation == token and self.selected == cell and chip.Parent then
				self:tween(chip:FindFirstChild("Pulse") :: UIScale, 0.12, { Scale = 1.03 })
			end
		end)
	end
end

function UI.statsUpdate(self: View, score: number, moves: number, multiplier: number)
	self.values[1].Text = tostring(score)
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

function UI.swap(self: View, a: number, b: number)
	local first, second = self.chips[a], self.chips[b]
	self:tween(first, Config.SwapTime, { Position = position(b) })
	self:tween(second, Config.SwapTime, { Position = position(a) }).Completed:Wait()
	self.chips[a], self.chips[b] = second, first
	self:rename()
end

function UI.shake(self: View, a: number, b: number)
	for _, angle in { -7, 7, 0 } do
		self:tween(self.chips[a], Config.ShakeTime / 3, { Rotation = angle })
		self:tween(self.chips[b], Config.ShakeTime / 3, { Rotation = angle }).Completed:Wait()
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
		self.combo.Text = "КОМБО ×" .. wave.multiplier
		self.combo.TextTransparency = 0
		self:tween(self.combo, 0.8, { TextTransparency = 1 })
	end
	if long then
		self.flash.BackgroundTransparency = 0.92
		self:tween(self.flash, 0.25, { BackgroundTransparency = 1 })
	end
	local lastTween: Tween? = nil
	for _, cell in wave.cells do
		local chip = self.chips[cell]
		self:tween(chip:FindFirstChild("Pulse") :: UIScale, Config.ClearTime, { Scale = 1.18 })
		self:tween(chip:FindFirstChild("Outline") :: UIStroke, Config.ClearTime, { Transparency = 1 })
		lastTween = self:tween(chip, Config.ClearTime, { BackgroundTransparency = 1, TextTransparency = 1 })
	end
	if lastTween then
		lastTween.Completed:Wait()
	end
	for _, cell in wave.cells do
		self.chips[cell]:Destroy()
		self.chips[cell] = nil
	end
end

function UI.fall(self: View, movements: { Types.Movement })
	local old = table.clone(self.chips)
	for _, movement in movements do
		self.chips[movement.from] = nil
	end
	local lastTween: Tween? = nil
	for _, movement in movements do
		local chip = old[movement.from]
		self.chips[movement.to] = chip
		lastTween = self:tween(chip, Config.FallTime, { Position = position(movement.to) }, Enum.EasingStyle.Quad)
	end
	if lastTween then
		lastTween.Completed:Wait()
	else
		task.wait(Config.FallTime)
	end
	self:rename()
end

function UI.refill(self: View, spawns: { Types.Movement })
	local lastTween: Tween? = nil
	for _, spawn in spawns do
		local chip = self:makeChip(spawn.to, spawn.kind)
		chip.Position = position(spawn.from)
		self.chips[spawn.to] = chip
		lastTween = self:tween(chip, Config.RefillTime, { Position = position(spawn.to) }, Enum.EasingStyle.Bounce)
	end
	if lastTween then
		lastTween.Completed:Wait()
	end
end

function UI.shuffle(self: View, board: Types.Board)
	self.status.Text = "Новых ходов нет — перемешиваем руны"
	local lastTween: Tween? = nil
	for _, chip in self.chips do
		lastTween = self:tween(chip, Config.ShuffleTime / 2, { BackgroundTransparency = 1, TextTransparency = 1 })
	end
	if lastTween then
		lastTween.Completed:Wait()
	end
	self:render(board)
	for _, chip in self.chips do
		chip.BackgroundTransparency, chip.TextTransparency = 1, 1
		lastTween = self:tween(chip, Config.ShuffleTime / 2, { BackgroundTransparency = 0, TextTransparency = 0 })
	end
	if lastTween then
		lastTween.Completed:Wait()
	end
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
	self.gui:SetAttribute("Screen", if won then "Victory" else "Defeat")
end

return UI
