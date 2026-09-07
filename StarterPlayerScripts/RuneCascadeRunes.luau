--!strict

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.RuneCascade.Config)

type Host = TextButton | TextLabel
type Binding = { image: ImageLabel, symbol: string, connections: { RBXScriptConnection } }
-- A loader owns assigning the probe's Image. Tests can complete it without requesting an asset.
export type Loader = (ImageLabel, string, (boolean) -> ()) -> ()
local Runes = {}
Runes.__index = Runes
type Fields = {
	probe: ImageLabel,
	bindings: { [Host]: Binding },
	ready: boolean,
	destroyed: boolean,
}
export type Controller = typeof(setmetatable({} :: Fields, Runes))

local function setText(host: Host, text: string)
	if host:IsA("TextButton") then
		host.Text = text
	else
		(host :: TextLabel).Text = text
	end
end

function Runes.rect(kind: number): (Vector2, Vector2)
	assert(kind >= 1 and kind <= Config.Kinds and kind % 1 == 0, "Rune atlas kind must be an integer from 1 to 6")
	local index = kind - 1
	return Vector2.new(
		(index % Config.AtlasColumns) * Config.AtlasCellSize.X,
		math.floor(index / Config.AtlasColumns) * Config.AtlasCellSize.Y
	),
		Config.AtlasCellSize
end

local function load(probe: ImageLabel, content: string, complete: (boolean) -> ())
	probe.Image = content
	task.spawn(function()
		local loaded = false
		local ok = pcall(function()
			ContentProvider:PreloadAsync({ probe }, function(_, status)
				loaded = status == Enum.AssetFetchStatus.Success
			end)
		end)
		complete(ok and loaded and probe.IsLoaded)
	end)
end

function Runes.refresh(self: Controller, host: Host, binding: Binding)
	binding.image.Image = if self.ready then self.probe.Image else ""
	binding.image.ImageTransparency = host.TextTransparency
	binding.image.ZIndex = host.ZIndex + 1
	binding.image.Visible = self.ready
	setText(host, if self.ready then "" else binding.symbol)
end

function Runes.new(imageId: string, loader: Loader?): Controller
	local self = setmetatable(
		{
			probe = Instance.new("ImageLabel"),
			bindings = {},
			ready = false,
			destroyed = false,
		} :: Fields,
		Runes
	)
	if imageId ~= "" then
		local content = if string.match(imageId, "^%d+$") then "rbxassetid://" .. imageId else imageId
		local ok = pcall(loader or load, self.probe, content, function(loaded: boolean)
			if self.destroyed then
				return
			end
			self.ready = loaded
			for host, binding in self.bindings do
				-- Destroying can be deferred; do not wait for its handler to remove a dead host.
				if host.Parent then
					self:refresh(host, binding)
				else
					self:detach(host)
				end
			end
		end)
		if not ok then
			self.ready = false
		end
	end
	return self
end

function Runes.detach(self: Controller, host: Host)
	local binding = self.bindings[host]
	if not binding then
		return
	end
	self.bindings[host] = nil
	for _, connection in binding.connections do
		connection:Disconnect()
	end
	binding.image:Destroy()
end

function Runes.attach(self: Controller, host: Host, kind: number): ImageLabel
	assert(not self.destroyed, "Cannot attach a rune to a destroyed renderer")
	local offset, size = Runes.rect(kind)
	self:detach(host)
	local image = Instance.new("ImageLabel")
	image.Name = "RuneImage"
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	-- Chips already have 12% UIPadding; decorative runes need the same inset here.
	image.Size = if host:FindFirstChild("SymbolPadding") then UDim2.fromScale(1, 1) else UDim2.fromScale(0.76, 0.76)
	image.ScaleType = Enum.ScaleType.Fit
	image.ImageColor3 = Color3.new(1, 1, 1)
	image.ImageRectOffset, image.ImageRectSize = offset, size
	image.Active = false
	image.Parent = host
	local binding: Binding = { image = image, symbol = Config.Symbols[kind], connections = {} }
	self.bindings[host] = binding
	self:refresh(host, binding)
	table.insert(
		binding.connections,
		host:GetPropertyChangedSignal("TextTransparency"):Connect(function()
			image.ImageTransparency = host.TextTransparency
		end)
	)
	table.insert(
		binding.connections,
		host:GetPropertyChangedSignal("ZIndex"):Connect(function()
			image.ZIndex = host.ZIndex + 1
		end)
	)
	table.insert(
		binding.connections,
		host.Destroying:Connect(function()
			self:detach(host)
		end)
	)
	return image
end

function Runes.destroy(self: Controller)
	if self.destroyed then
		return
	end
	self.destroyed = true
	for host, binding in table.clone(self.bindings) do
		if host.Parent then
			setText(host, binding.symbol)
		end
		self:detach(host)
	end
	self.probe:Destroy()
end

return Runes
