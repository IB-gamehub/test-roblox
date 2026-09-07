--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
assert(sharedFolder:IsA("Folder"), "ReplicatedStorage.Shared must be a Folder")

local smokeTestModule = sharedFolder:WaitForChild("SmokeTest")
assert(smokeTestModule:IsA("ModuleScript"), "Shared.SmokeTest must be a ModuleScript")

local smokeTest = require(smokeTestModule) :: { message: string }

print("[ScriptSyncSmokeTest][Client] " .. smokeTest.message)
