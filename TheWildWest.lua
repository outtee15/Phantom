local animalHP = {
	Bear = 300,
	Bison = 150,
	Deer = 50,
	Gator = 300,
}

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local localPlayer = Players.LocalPlayer
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
local window = Rayfield:CreateWindow({
	name = "TWW Phantom",
	subtitle = "by outtee",
	configuration = {
		autoSave = true,
		customFolder = "Phantom",
		fileName = "TWWPhantom",
	},
})

local visualsTab = window:CreateTab({ name = "Visuals" })
local miscTab = window:CreateTab({ name = "Misc" })

local enabled = false
local animalsFolder
local folderConnections = {}
local watchedAnimals = {}
local animalToggle
local notificationEnabled = false
local notificationFolderConnections = {}
local notificationStates = {}
local activeSounds = {}
local notificationToggle
local showNames = false
local showDistance = false
local refreshOverlay

local function disconnectConnections(connections)
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function destroyOverlay(state)
	if state.distanceConnection then
		state.distanceConnection:Disconnect()
		state.distanceConnection = nil
	end
	if state.billboard then
		state.billboard:Destroy()
		state.billboard = nil
		state.nameLabel = nil
		state.distanceLabel = nil
	end
end

local function clearAnimal(animal)
	local state = watchedAnimals[animal]
	if not state then
		return
	end

	disconnectConnections(state.connections)
	destroyOverlay(state)
	if state.highlight then
		state.highlight:Destroy()
	end
	watchedAnimals[animal] = nil
end

refreshOverlay = function(animal, state)
	if not enabled or not state.highlight or (not showNames and not showDistance) then
		destroyOverlay(state)
		return
	end

	if not state.billboard then
		local adornee = animal:FindFirstChildWhichIsA("BasePart", true)
		if not adornee then
			return
		end

		local billboard = Instance.new("BillboardGui")
		billboard.Name = "LegendaryAnimalInfo"
		billboard.Adornee = adornee
		billboard.AlwaysOnTop = true
		billboard.Size = UDim2.fromOffset(220, 44)
		billboard.StudsOffset = Vector3.new(0, 3, 0)
		billboard.Parent = animal

		local function createLabel(name, yPosition)
			local label = Instance.new("TextLabel")
			label.Name = name
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromOffset(0, yPosition)
			label.Size = UDim2.new(1, 0, 0, 22)
			label.Font = Enum.Font.GothamBold
			label.TextColor3 = Color3.fromRGB(255, 170, 75)
			label.TextSize = 14
			label.TextStrokeColor3 = Color3.fromRGB(40, 24, 10)
			label.TextStrokeTransparency = 0.2
			label.TextXAlignment = Enum.TextXAlignment.Center
			label.Parent = billboard
			return label
		end

		state.billboard = billboard
		state.nameLabel = createLabel("AnimalName", 0)
		state.distanceLabel = createLabel("AnimalDistance", 22)
	end

	state.nameLabel.Visible = showNames
	state.nameLabel.Text = animal.Name
	state.distanceLabel.Visible = showDistance
	state.distanceLabel.Position = UDim2.fromOffset(0, showNames and 22 or 0)

	if showDistance and not state.distanceConnection then
		state.distanceConnection = RunService.Heartbeat:Connect(function()
			if not enabled or not state.highlight or not animal.Parent then
				destroyOverlay(state)
				return
			end

			local character = localPlayer and localPlayer.Character
			if character then
				local distance = (character:GetPivot().Position - animal:GetPivot().Position).Magnitude
				state.distanceLabel.Text = string.format("%d studs", math.floor(distance + 0.5))
			else
				state.distanceLabel.Text = "-- studs"
			end
		end)
	elseif not showDistance and state.distanceConnection then
		state.distanceConnection:Disconnect()
		state.distanceConnection = nil
	end
end

local function getHealthValue(animal)
	local health = animal:FindFirstChild("Health", true)
	if health and (health:IsA("NumberValue") or health:IsA("IntValue")) then
		return health
	end
	return nil
end

local function addHighlight(animal, state)
	if state.highlight or not enabled or not animal.Parent then
		return
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = "LegendaryAnimalHighlight"
	highlight.Adornee = animal
	highlight.FillColor = Color3.fromRGB(255, 145, 40)
	highlight.FillTransparency = 0.55
	highlight.OutlineColor = Color3.fromRGB(255, 190, 90)
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = animal
	state.highlight = highlight
	disconnectConnections(state.connections)
	refreshOverlay(animal, state)
end

local function watchAnimal(animal)
	local threshold = animalHP[animal.Name]
	if not enabled or not threshold or not animal:IsA("Model") or watchedAnimals[animal] then
		return
	end

	local state = { connections = {} }
	watchedAnimals[animal] = state

	local function inspectHealth()
		if not enabled or not animal.Parent or state.highlight then
			return
		end

		local health = getHealthValue(animal)
		if not health then
			return
		end

		if state.health ~= health then
			if state.healthConnection then
				state.healthConnection:Disconnect()
				state.healthConnection = nil
			end
			state.health = health
			state.healthConnection = health:GetPropertyChangedSignal("Value"):Connect(function()
				if health.Value > threshold then
					addHighlight(animal, state)
				end
			end)
			table.insert(state.connections, state.healthConnection)
		end

		if health.Value > threshold then
			addHighlight(animal, state)
		end
	end

	table.insert(state.connections, animal.DescendantAdded:Connect(function(descendant)
		if descendant.Name == "Health" then
			inspectHealth()
		end
	end))
	table.insert(state.connections, animal.DescendantRemoving:Connect(function(descendant)
		local health = state.health
		if health and (descendant == health or health:IsDescendantOf(descendant)) then
			if state.healthConnection then
				state.healthConnection:Disconnect()
				state.healthConnection = nil
			end
			state.health = nil
			task.defer(inspectHealth)
		end
	end))
	inspectHealth()
end

local function findAnimalsFolder()
	local entities = workspace:FindFirstChild("WORKSPACE_Entities")
	return entities and entities:FindFirstChild("Animals")
end

local function notifyLegendary(animal)
	window:Notify({
		title = "Legendary Animal",
		content = animal.Name .. " has spawned!",
		duration = 5,
	})

	local sound = Instance.new("Sound")
	sound.Name = "LegendaryAnimalNotification"
	sound.SoundId = "rbxassetid://135478009117226"
	sound.Volume = 1
	sound.Parent = SoundService
	local endedConnection
	endedConnection = sound.Ended:Connect(function()
		endedConnection:Disconnect()
		activeSounds[sound] = nil
		sound:Destroy()
	end)
	activeSounds[sound] = endedConnection
	sound:Play()
end

local function clearNotificationAnimal(animal)
	local state = notificationStates[animal]
	if not state then
		return
	end

	disconnectConnections(state.connections)
	if state.healthConnection then
		state.healthConnection:Disconnect()
	end
	notificationStates[animal] = nil
end

local function watchForLegendary(animal)
	local threshold = animalHP[animal.Name]
	if not notificationEnabled or not threshold or not animal:IsA("Model") or notificationStates[animal] then
		return
	end

	local state = { connections = {}, notified = false }
	notificationStates[animal] = state

	local function inspectHealth()
		if not notificationEnabled or state.notified or not animal.Parent then
			return
		end

		local health = getHealthValue(animal)
		if state.health ~= health then
			if state.healthConnection then
				state.healthConnection:Disconnect()
				state.healthConnection = nil
			end
			state.health = health
			if health then
				state.healthConnection = health:GetPropertyChangedSignal("Value"):Connect(function()
					if notificationEnabled and not state.notified and health.Value > threshold then
						state.notified = true
						notifyLegendary(animal)
					end
				end)
			end
		end

		if health and health.Value > threshold then
			state.notified = true
			notifyLegendary(animal)
		end
	end

	table.insert(state.connections, animal.DescendantAdded:Connect(function(descendant)
		if descendant.Name == "Health" then
			inspectHealth()
		end
	end))
	table.insert(state.connections, animal.DescendantRemoving:Connect(function(descendant)
		local health = state.health
		if health and (descendant == health or health:IsDescendantOf(descendant)) then
			if state.healthConnection then
				state.healthConnection:Disconnect()
				state.healthConnection = nil
			end
			state.health = nil
			task.defer(inspectHealth)
		end
	end))
	inspectHealth()
end

local function stopNotifications()
	notificationEnabled = false
	disconnectConnections(notificationFolderConnections)

	local animals = {}
	for animal in pairs(notificationStates) do
		table.insert(animals, animal)
	end
	for _, animal in ipairs(animals) do
		clearNotificationAnimal(animal)
	end
end

local function startNotifications()
	local notificationAnimalsFolder = findAnimalsFolder()
	if not notificationAnimalsFolder then
		warn("TWW Phantom: workspace.WORKSPACE_Entities.Animals was not found.")
		window:Notify({
			title = "Notify When Legendary",
			content = "Couldn't find workspace.WORKSPACE_Entities.Animals.",
			duration = 4,
		})
		return false
	end

	notificationEnabled = true
	table.insert(notificationFolderConnections, notificationAnimalsFolder.ChildAdded:Connect(watchForLegendary))
	table.insert(notificationFolderConnections, notificationAnimalsFolder.ChildRemoved:Connect(clearNotificationAnimal))
	for _, animal in ipairs(notificationAnimalsFolder:GetChildren()) do
		watchForLegendary(animal)
	end
	return true
end

local function stopTracking()
	enabled = false
	disconnectConnections(folderConnections)

	local animals = {}
	for animal in pairs(watchedAnimals) do
		table.insert(animals, animal)
	end
	for _, animal in ipairs(animals) do
		clearAnimal(animal)
	end
	animalsFolder = nil
end

local function startTracking()
	animalsFolder = findAnimalsFolder()
	if not animalsFolder then
		warn("TWW Phantom: workspace.WORKSPACE_Entities.Animals was not found.")
		window:Notify({
			title = "Legendary Animal Highlight",
			content = "Couldn't find workspace.WORKSPACE_Entities.Animals.",
			duration = 4,
		})
		return false
	end

	enabled = true
	table.insert(folderConnections, animalsFolder.ChildAdded:Connect(watchAnimal))
	table.insert(folderConnections, animalsFolder.ChildRemoved:Connect(clearAnimal))
	for _, animal in ipairs(animalsFolder:GetChildren()) do
		watchAnimal(animal)
	end
	return true
end

visualsTab:CreateSection({ name = "Animals" })

animalToggle = visualsTab:CreateToggle({
	name = "Legendary Animal Highlight",
	flag = "LegendaryAnimalHighlight",
	value = false,
	callback = function(value)
		if value then
			if not startTracking() then
				animalToggle:Set(false, true)
			end
		else
			stopTracking()
		end
	end,
})

visualsTab:CreateToggle({
	name = "Show Names",
	flag = "ShowAnimalNames",
	value = false,
	callback = function(value)
		showNames = value
		for animal, state in pairs(watchedAnimals) do
			refreshOverlay(animal, state)
		end
	end,
})

visualsTab:CreateToggle({
	name = "Show Distance",
	flag = "ShowAnimalDistance",
	value = false,
	callback = function(value)
		showDistance = value
		for animal, state in pairs(watchedAnimals) do
			refreshOverlay(animal, state)
		end
	end,
})

notificationToggle = visualsTab:CreateToggle({
	name = "Notify When Legendary",
	flag = "NotifyWhenLegendary",
	value = false,
	callback = function(value)
		if value then
			if not startNotifications() then
				notificationToggle:Set(false, true)
			end
		else
			stopNotifications()
		end
	end,
})

miscTab:CreateSection({ name = "General" })

miscTab:CreateButton({
	name = "Unload",
	callback = function()
		stopTracking()
		stopNotifications()
		local sounds = {}
		for sound, connection in pairs(activeSounds) do
			table.insert(sounds, { sound = sound, connection = connection })
		end
		for _, activeSound in ipairs(sounds) do
			activeSound.connection:Disconnect()
			activeSound.sound:Destroy()
			activeSounds[activeSound.sound] = nil
		end
		window:Unload()
	end,
})

window:Load()