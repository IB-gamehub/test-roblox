--!strict

return table.freeze({
	Size = 8,
	Kinds = 6,
	Moves = 20,
	Goal = 1000,
	MaxAttempts = 100,
	MaxCascades = 50,
	SwapTime = 0.18,
	ShakeTime = 0.16,
	ClearTime = 0.24,
	FallTime = 0.25,
	RefillTime = 0.34,
	ShuffleTime = 0.36,
	Symbols = { "◆", "●", "▲", "★", "+", "=" },
	Colors = {
		Color3.fromRGB(64, 221, 242),
		Color3.fromRGB(167, 139, 250),
		Color3.fromRGB(251, 113, 133),
		Color3.fromRGB(251, 191, 36),
		Color3.fromRGB(74, 222, 128),
		Color3.fromRGB(96, 165, 250),
	},
})
