--!strict

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)
type Grid = Types.Board
type Line = Types.Line
type Movement = Types.Movement

local Board = {}
local N = Config.Size

function Board.adjacent(a: number, b: number): boolean
	return math.abs(math.floor((a - 1) / N) - math.floor((b - 1) / N)) + math.abs((a - 1) % N - (b - 1) % N) == 1
end

function Board.findMatches(grid: Grid): ({ Line }, { number })
	local lines: { Line } = {}
	local marked: { [number]: boolean } = {}
	for axis = 1, 2 do
		for outer = 1, N do
			local cursor = 1
			while cursor <= N do
				local function index(inner: number): number
					return if axis == 1 then (outer - 1) * N + inner else (inner - 1) * N + outer
				end
				local kind = grid[index(cursor)]
				local finish = cursor + 1
				while finish <= N and grid[index(finish)] == kind do
					finish += 1
				end
				local length = finish - cursor
				if kind ~= 0 and length >= 3 then
					local cells = {}
					for inner = cursor, finish - 1 do
						local cell = index(inner)
						table.insert(cells, cell)
						marked[cell] = true
					end
					table.insert(
						lines,
						{ cells = cells, points = if length == 3 then 30 elseif length == 4 then 60 else 100 }
					)
				end
				cursor = finish
			end
		end
	end
	local cells = {}
	for cell = 1, N * N do
		if marked[cell] then
			table.insert(cells, cell)
		end
	end
	return lines, cells
end

function Board.legalMove(grid: Grid): (number?, number?)
	for a = 1, N * N do
		for _, b in { a + 1, a + N } do
			if b <= N * N and Board.adjacent(a, b) and grid[a] ~= grid[b] then
				grid[a], grid[b] = grid[b], grid[a]
				local lines = Board.findMatches(grid)
				grid[a], grid[b] = grid[b], grid[a]
				if #lines > 0 then
					return a, b
				end
			end
		end
	end
	return nil, nil
end

function Board.fallback(rng: Random): Grid
	local palette = { 1, 2, 3, 4, 5, 6 }
	for i = #palette, 2, -1 do
		local j = rng:NextInteger(1, i)
		palette[i], palette[j] = palette[j], palette[i]
	end
	local grid = {}
	for row = 1, N do
		for column = 1, N do
			grid[(row - 1) * N + column] = palette[(row + column - 2) % Config.Kinds + 1]
		end
	end
	-- A B A above B A D guarantees a swap without an existing line.
	grid[1], grid[2], grid[3], grid[10] = palette[1], palette[2], palette[1], palette[1]
	return grid
end

function Board.generate(rng: Random): Grid
	for _ = 1, Config.MaxAttempts do
		local grid: Grid = {}
		for cell = 1, N * N do
			local choices = {}
			local column = (cell - 1) % N + 1
			for kind = 1, Config.Kinds do
				if
					not (column >= 3 and grid[cell - 1] == kind and grid[cell - 2] == kind)
					and not (cell > N * 2 and grid[cell - N] == kind and grid[cell - N * 2] == kind)
				then
					table.insert(choices, kind)
				end
			end
			grid[cell] = choices[rng:NextInteger(1, #choices)]
		end
		if Board.legalMove(grid) then
			return grid
		end
	end
	return Board.fallback(rng)
end

function Board.shuffle(grid: Grid, rng: Random): Grid
	local copy = table.clone(grid)
	for _ = 1, Config.MaxAttempts do
		for i = #copy, 2, -1 do
			local j = rng:NextInteger(1, i)
			copy[i], copy[j] = copy[j], copy[i]
		end
		local lines = Board.findMatches(copy)
		if #lines == 0 and Board.legalMove(copy) then
			return copy
		end
	end
	return Board.fallback(rng)
end

function Board.collapse(grid: Grid, cells: { number }): { Movement }
	for _, cell in cells do
		grid[cell] = 0
	end
	local movements: { Movement } = {}
	for column = 1, N do
		local targetRow = N
		for row = N, 1, -1 do
			local from = (row - 1) * N + column
			local kind = grid[from]
			if kind ~= 0 then
				local to = (targetRow - 1) * N + column
				if from ~= to then
					grid[to], grid[from] = kind, 0
					table.insert(movements, { from = from, to = to, kind = kind })
				end
				targetRow -= 1
			end
		end
	end
	return movements
end

function Board.refill(grid: Grid, nextKind: () -> number): { Movement }
	local spawns: { Movement } = {}
	for column = 1, N do
		local empty = 0
		while empty < N and grid[empty * N + column] == 0 do
			empty += 1
		end
		for row = 1, empty do
			local cell = (row - 1) * N + column
			local kind = nextKind()
			grid[cell] = kind
			-- Negative source rows keep simultaneous falling tiles in column order.
			table.insert(spawns, { from = (row - empty - 2) * N + column, to = cell, kind = kind })
		end
	end
	return spawns
end

return Board
