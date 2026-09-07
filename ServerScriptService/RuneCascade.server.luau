--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local Round = require(script.Parent.RuneCascadeRound)
local Types = require(ReplicatedStorage.Shared.RuneCascade.Types)

local folder = Instance.new("Folder")
folder.Name = "RuneCascade"
folder.Parent = ReplicatedStorage
local request = Instance.new("RemoteFunction")
request.Name = "Request"
request.Parent = folder

type Session = { round: Round.RoundData?, busyUntil: number, serial: number, lastResponse: Types.Response? }
local sessions: { [Player]: Session } = {}
local fixtures: { [Player]: { seed: number?, score: number?, moves: number?, scenario: string? } } = {}
local fixtureRefills: { [Player]: () -> number } = {}

local function getSession(player: Player): Session
	local session = sessions[player]
	if not session then
		session = { round = nil, busyUntil = 0, serial = 0, lastResponse = nil }
		sessions[player] = session
	end
	return session
end

local function reject(session: Session, code: string): Types.Response
	return {
		ok = false,
		code = code,
		valid = false,
		snapshot = if session.round then Round.snapshot(session.round) else nil,
		waves = {},
		shuffled = false,
		guarded = false,
		unlockAt = session.busyUntil,
	}
end

local function validCell(value: any): boolean
	return type(value) == "number" and value == value and value % 1 == 0 and value >= 1 and value <= 64
end

local function handle(player: Player, action: any, roundId: any, version: any, a: any, b: any): Types.Response
	local session = getSession(player)
	local now = Workspace:GetServerTimeNow()
	if now < session.busyUntil then
		return reject(session, "Busy")
	end
	if action == "Start" then
		session.serial += 1
		local fixture = fixtures[player]
		fixtures[player] = nil
		fixtureRefills[player] = nil
		local round = Round.new(session.serial, if fixture then fixture.seed else nil)
		if fixture then
			round.score = fixture.score or 0
			round.moves = fixture.moves or 20
			if RunService:IsStudio() and fixture.scenario == "Shuffle" then
				local board, refill = require(script.Parent.RuneCascadeTests).shuffleFixture()
				round.board, fixtureRefills[player] = board, refill
			end
		end
		session.round = round
		session.busyUntil = now + 0.25
		local response: Types.Response = {
			ok = true,
			code = "",
			valid = true,
			snapshot = Round.snapshot(round),
			waves = {},
			shuffled = false,
			guarded = false,
			unlockAt = session.busyUntil,
		}
		session.lastResponse = response
		return response
	end
	local round = session.round
	if action ~= "Swap" or not round then
		return reject(session, "InvalidRequest")
	end
	if round.outcome ~= "" then
		return reject(session, "GameOver")
	end
	if roundId ~= round.roundId or version ~= round.version then
		return reject(session, "Stale")
	end
	if not validCell(a) or not validCell(b) then
		return reject(session, "InvalidCell")
	end
	local Board = require(ReplicatedStorage.Shared.RuneCascade.Board)
	if not Board.adjacent(a, b) then
		return reject(session, "NotAdjacent")
	end
	local response = Round.swap(round, a, b, fixtureRefills[player])
	if response.valid then
		fixtureRefills[player] = nil
	end
	response.unlockAt = now + Round.duration(response)
	session.busyUntil = response.unlockAt
	session.lastResponse = response
	return response
end

request.OnServerInvoke = handle
Players.PlayerRemoving:Connect(function(player: Player)
	sessions[player], fixtures[player] = nil, nil
	fixtureRefills[player] = nil
end)

-- This local Studio-only hook never crosses the client/server boundary.
if RunService:IsStudio() then
	local testHook = Instance.new("BindableFunction")
	testHook.Name = "RuneCascadeTest"
	testHook.OnInvoke = function(action: string, player: Player, payload: any)
		if action == "Inspect" then
			local session = getSession(player)
			return {
				snapshot = if session.round then Round.snapshot(session.round) else nil,
				busyUntil = session.busyUntil,
				lastResponse = session.lastResponse,
			}
		elseif action == "NextRound" then
			fixtures[player] = payload
			return true
		elseif action == "Request" then
			return handle(player, table.unpack(payload))
		end
		return nil
	end
	testHook.Parent = ServerStorage
end

print("[RuneCascade][Server] Ready")
