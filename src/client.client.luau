local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientController =
    require(ReplicatedStorage:WaitForChild("Pirates"):WaitForChild("ClientController"))

ClientController.start(script)
