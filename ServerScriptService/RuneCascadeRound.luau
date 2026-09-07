--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared.RuneCascade
local Config = require(Shared.Config)
local Board = require(Shared.Board)
local Types = require(Shared.Types)

export type RoundData = {
	board: Types.Board,
	score: number,
	moves: number,
	roundId: number,
	version: number,
	outcome: string,
	rng: Random,
}

local Round = {}

function Round.new(id: number, seed: number?): RoundData
	local rng = if seed then Random.new(seed) else Random.new()
	return {
		board = Board.generate(rng),
		score = 0,
		moves = Config.Moves,
		roundId = id,
		version = 0,
		outcome = "",
		rng = rng,
	}
end

function Round.snapshot(round: RoundData): Types.Snapshot
	return {
		board = table.clone(round.board),
		score = round.score,
		moves = round.moves,
		roundId = round.roundId,
		version = round.version,
		outcome = round.outcome,
	}
end

function Round.swap(
	round: RoundData,
	a: number,
	b: number,
	nextKind: (() -> number)?,
	maxCascades: number?
): Types.Response
	local response: Types.Response =
		{ ok = true, code = "", valid = false, waves = {}, shuffled = false, guarded = false, unlockAt = 0 }
	local grid = round.board
	grid[a], grid[b] = grid[b], grid[a]
	local lines, cells = Board.findMatches(grid)
	if #lines == 0 then
		grid[a], grid[b] = grid[b], grid[a]
		response.snapshot = Round.snapshot(round)
		return response
	end
	response.valid = true
	round.moves -= 1
	round.version += 1
	local nextRune = nextKind or function(): number
		return round.rng:NextInteger(1, Config.Kinds)
	end
	for multiplier = 1, maxCascades or Config.MaxCascades do
		local points = 0
		for _, line in lines do
			points += line.points * multiplier
		end
		round.score += points
		local movements = Board.collapse(grid, cells)
		local spawns = Board.refill(grid, nextRune)
		table.insert(response.waves, {
			lines = lines,
			cells = cells,
			points = points,
			multiplier = multiplier,
			movements = movements,
			spawns = spawns,
			board = table.clone(grid),
		})
		lines, cells = Board.findMatches(grid)
		if #lines == 0 then
			break
		end
	end
	if #lines > 0 then
		round.board = Board.fallback(round.rng)
		response.guarded, response.shuffled = true, true
	elseif not Board.legalMove(grid) then
		round.board = Board.shuffle(grid, round.rng)
		response.shuffled = true
	end
	round.outcome = if round.score >= Config.Goal then "Won" elseif round.moves <= 0 then "Lost" else ""
	response.snapshot = Round.snapshot(round)
	return response
end

function Round.duration(response: Types.Response): number
	-- Completed handlers resume on a later frame; include their scheduling cost.
	if not response.valid then
		return Config.SwapTime * 2 + Config.ShakeTime + 5 * Config.TweenFrameAllowance + Config.RequestTimeAllowance
	end
	return Config.SwapTime
		+ Config.TweenFrameAllowance
		+ Config.RequestTimeAllowance
		+ #response.waves * (Config.ClearTime + Config.FallTime + Config.RefillTime + 5 * Config.TweenFrameAllowance)
		+ (if response.shuffled then Config.ShuffleTime + 2 * Config.TweenFrameAllowance else 0)
end

return Round
