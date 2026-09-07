--!strict

export type State = "Idle" | "Selected" | "Swapping" | "Resolving" | "Falling" | "Refilling" | "GameOver"
export type Board = { number }
export type Line = { cells: { number }, points: number }
export type Movement = { from: number, to: number, kind: number }
export type Wave = {
	cells: { number },
	lines: { Line },
	points: number,
	multiplier: number,
	movements: { Movement },
	spawns: { Movement },
	board: Board,
}
export type Snapshot = {
	board: Board,
	score: number,
	moves: number,
	roundId: number,
	version: number,
	outcome: string,
}
export type Response = {
	ok: boolean,
	code: string,
	valid: boolean,
	snapshot: Snapshot?,
	waves: { Wave },
	shuffled: boolean,
	guarded: boolean,
	unlockAt: number,
}

return {}
