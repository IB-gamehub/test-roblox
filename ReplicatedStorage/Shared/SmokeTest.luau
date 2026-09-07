--!strict

export type SmokeTest = {
    message: string,
}

local smokeTest: SmokeTest = {
    message = "shared module loaded",
}

return table.freeze(smokeTest)
