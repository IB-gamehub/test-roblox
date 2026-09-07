--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage.Shared.RuneCascade
local Board = require(Shared.Board)
local Round = require(script.Parent.RuneCascadeRound)
local Types = require(Shared.Types)
local Config = require(Shared.Config)

local Tests = {}

function Tests.shuffleFixture(): (Types.Board, () -> number)
	assert(RunService:IsStudio(), "Fixtures are only available in Studio")
	local grid: Types.Board = {}
	for row = 1, 8 do
		for col = 1, 8 do
			grid[(row - 1) * 8 + col] = (row + col - 2) % 6 + 1
		end
	end
	grid[1] = 3
	local refillIndex = 0
	return grid, function()
		refillIndex += 1
		return (refillIndex - 1) % 3 + 1
	end
end

local function same(a: Types.Board, b: Types.Board): boolean
	if #a ~= #b then
		return false
	end
	for i, value in a do
		if value ~= b[i] then
			return false
		end
	end
	return true
end

local function stable(grid: Types.Board)
	assert(#grid == 64, "Expected 64 cells")
	for _, kind in grid do
		assert(kind >= 1 and kind <= 6, "Invalid rune")
	end
	assert(#Board.findMatches(grid) == 0, "Unresolved matches")
	assert(Board.legalMove(grid) ~= nil, "No legal move")
end

function Tests.run(): { [string]: any }
	assert(RunService:IsStudio(), "Tests are only available in Studio")
	local passed: { string } = {}
	local function pass(name: string)
		table.insert(passed, name)
	end
	for _, length in { 3, 4, 5, 8 } do
		for _, vertical in { false, true } do
			local grid = table.create(64, 0)
			for i = 1, length do
				grid[if vertical then (i - 1) * 8 + 1 else i] = 1
			end
			local lines, cells = Board.findMatches(grid)
			assert(#lines == 1 and #cells == length, "Unexpected line count or length")
			assert(
				lines[1].points == (if length == 3 then 30 elseif length == 4 then 60 else 100),
				"Incorrect base score"
			)
		end
	end
	pass("horizontal/vertical 3,4,5,8 and score thresholds")
	local cross = table.create(64, 0)
	for _, cell in { 27, 28, 29, 20, 36 } do
		cross[cell] = 2
	end
	local lines, cells = Board.findMatches(cross)
	assert(
		#lines == 2 and #cells == 5 and lines[1].points + lines[2].points == 60,
		"Cross must remove five cells and score two lines"
	)
	for _, cell in { 49, 50, 51, 52 } do
		cross[cell] = 3
	end
	lines, cells = Board.findMatches(cross)
	assert(#lines == 3 and #cells == 9, "Disjoint match was not included")
	pass("intersections deduplicate removal; disjoint matches clear together")
	assert(Board.adjacent(1, 2) and Board.adjacent(1, 9), "Orthogonal neighbors must be adjacent")
	assert(
		not Board.adjacent(8, 9) and not Board.adjacent(1, 10) and not Board.adjacent(1, 1),
		"Non-neighbors accepted"
	)
	pass("adjacency excludes diagonal, wraparound and same cell")
	local falling = table.create(64, 0)
	falling[1], falling[9], falling[17], falling[25], falling[33], falling[41], falling[49], falling[57] =
		1, 2, 3, 4, 5, 6, 1, 2
	local movements = Board.collapse(falling, { 17, 41 })
	assert(#movements == 4, "Unexpected number of falling runes")
	assert(falling[1] == 0 and falling[9] == 0, "Holes must collect at column top")
	for i, value in { 1, 2, 4, 5, 1, 2 } do
		assert(falling[(i + 1) * 8 + 1] == value, "Column order changed")
	end
	local spawns = Board.refill(falling, function()
		return 6
	end)
	assert(#spawns == 58 and #falling == 64, "Wrong refill count")
	for _, spawn in spawns do
		assert(spawn.from < 1 and spawn.kind == 6, "Refill must start above board")
	end
	pass("collapse preserves column order; refill sources above board")
	for seed = 1, 256 do
		stable(Board.generate(Random.new(seed)))
		stable(Board.fallback(Random.new(seed)))
	end
	pass("256 generated and 256 fallback boards: full, stable, playable")
	local dead = {}
	for row = 1, 8 do
		for col = 1, 8 do
			dead[(row - 1) * 8 + col] = (row + col - 2) % 6 + 1
		end
	end
	assert(#Board.findMatches(dead) == 0 and Board.legalMove(dead) == nil, "Dead board fixture is not dead")
	stable(Board.shuffle(dead, Random.new(101)))
	stable(Board.shuffle(table.create(64, 1), Random.new(102)))
	pass("dead board reshuffle and bounded impossible-multiset fallback")
	local exhausted = Round.new(99, 1)
	local fixtureBoard, fixtureRefill = Tests.shuffleFixture()
	exhausted.board = fixtureBoard
	local exhaustedResult = Round.swap(exhausted, 2, 10, fixtureRefill)
	assert(exhaustedResult.shuffled and not exhaustedResult.guarded, "Dead field must trigger automatic shuffle")
	assert(exhausted.score == 30 and exhausted.moves == 19, "Shuffle must not award points or spend moves")
	stable(exhausted.board)
	pass("turn automatically reshuffles dead field without extra score or move cost")
	local invalid = Round.new(1, 21)
	local before = table.clone(invalid.board)
	local found = false
	for a = 1, 64 do
		if found then
			break
		end
		for _, b in { a + 1, a + 8 } do
			if b <= 64 and Board.adjacent(a, b) then
				local trial = Round.new(1, 21)
				local result = Round.swap(trial, a, b)
				if not result.valid then
					assert(
						trial.score == 0 and trial.moves == 20 and trial.version == 0 and same(before, trial.board),
						"Invalid swap changed round state"
					)
					found = true
					break
				end
			end
		end
	end
	assert(found, "No invalid swap fixture found")
	pass("invalid swap restores exact board and preserves moves/score/version")
	local cascadeSeed, cascadeA, cascadeB = 0, 0, 0
	local cascadeCount = 0
	for seed = 1, 128 do
		local round = Round.new(seed, seed)
		local a, b = Board.legalMove(round.board)
		assert(a and b, "Expected a legal move")
		local result = Round.swap(round, a, b)
		local total = 0
		for i, wave in result.waves do
			local base = 0
			for _, line in wave.lines do
				base += line.points
			end
			assert(wave.multiplier == i and wave.points == base * i, "Incorrect cascade multiplier or score")
			total += wave.points
		end
		assert(
			round.score == total and round.moves == 19 and round.version == 1,
			"Turn must spend one move and award exact score"
		)
		stable(round.board)
		if #result.waves >= 3 and cascadeSeed == 0 then
			cascadeSeed, cascadeA, cascadeB, cascadeCount = seed, a, b, #result.waves
		end
	end
	assert(cascadeSeed > 0, "No three-wave fixture found")
	pass("128 successful turns: one move, exact cascade score, stable final board")
	local guarded = Round.new(50, 5)
	guarded.board = Board.fallback(Random.new(5))
	local a, b = Board.legalMove(guarded.board)
	assert(a and b, "Expected a legal move")
	local result = Round.swap(guarded, a, b, function()
		return 1
	end, 2)
	assert(
		result.guarded and result.shuffled and #result.waves == 2 and guarded.moves == 19,
		"Cascade guard did not recover"
	)
	stable(guarded.board)
	pass("cascade guard recovers without resetting earned score or charging extra moves")
	local win = Round.new(10, 1)
	win.score, win.moves = 980, 1
	a, b = Board.legalMove(win.board)
	assert(a and b, "Expected a legal move")
	Round.swap(win, a, b)
	assert(win.outcome == "Won" and win.moves == 0 and win.score >= 1000, "Victory must take priority on last move")
	local loss = Round.new(11, 1)
	loss.moves = 1
	a, b = Board.legalMove(loss.board)
	assert(a and b, "Expected a legal move")
	Round.swap(loss, a, b)
	assert(loss.outcome == "Lost" and loss.moves == 0 and loss.score < 1000, "Zero moves below target must lose")
	local restarted = Round.new(12, 3)
	assert(
		restarted.score == 0 and restarted.moves == 20 and restarted.outcome == "" and restarted.version == 0,
		"Restart must reset round"
	)
	pass("win priority on final move, defeat and fresh restart")
	local timed = Round.swap(Round.new(100, 45), 6, 14)
	local expected = Config.SwapTime
		+ Config.TweenFrameAllowance
		+ Config.RequestTimeAllowance
		+ 3 * (Config.ClearTime + Config.FallTime + Config.RefillTime + 5 * Config.TweenFrameAllowance)
	assert(math.abs(Round.duration(timed) - expected) < 1e-6, "Server lock must budget all client phases")
	assert(Round.duration(timed) >= 3.217, "Budget must include measured Studio scheduling overhead")
	pass("animation duration includes shared phase and scheduling budgets")
	local report = {
		passed = passed,
		groups = #passed,
		cascadeFixture = { seed = cascadeSeed, a = cascadeA, b = cascadeB, waves = cascadeCount },
		finalFixture = { seed = 1, a = a, b = b, lossScore = loss.score },
	}
	print("[RuneCascade][Tests] " .. #passed .. " groups passed")
	return report
end

return Tests
