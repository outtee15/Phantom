if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

local TARGET_GAME_ID = 5750914919

local env = (getgenv and getgenv()) or _G
local FLAG = "__AntiAFK_Running"

local function sendChatMessage(text, color3, hexColor)
	pcall(function()
		if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
			local channels = TextChatService:FindFirstChild("TextChannels")
			local general = channels and channels:FindFirstChild("RBXGeneral")
			if general then
				general:DisplaySystemMessage('<font color="' .. hexColor .. '">' .. text .. "</font>")
			end
		else
			StarterGui:SetCore("ChatMakeSystemMessage", {
				Text = text,
				Color = color3,
				Font = Enum.Font.SourceSansBold,
				FontSize = Enum.FontSize.Size18,
			})
		end
	end)
end

local function reportInfo(msg)
	local text = "[Anti-AFK] " .. tostring(msg)
	print(text)
	sendChatMessage(text, Color3.fromRGB(255, 200, 60), "#FFC83C")
end

local function reportError(msg)
	local text = "[Anti-AFK ERROR] " .. tostring(msg)
	task.spawn(error, text)
	sendChatMessage(text, Color3.fromRGB(255, 60, 60), "#FF3C3C")
end

local existing = env[FLAG]
if existing then
	if existing.cleanup then
		pcall(existing.cleanup)
	end
	env[FLAG] = nil
	reportInfo("First instance cancelled. Starting new instance.")
end

local ok, err = pcall(function()
	local player = Players.LocalPlayer
	if not player then
		Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
		player = Players.LocalPlayer
	end
	if not player then
		error("LocalPlayer not found")
	end

	local state = {
		player = player,
		active = true,
	}
	env[FLAG] = state

	local connection
	local ancestryConnection
	local oldNamecall

	local function cleanup()
		if not state.active then
			return
		end
		state.active = false

		if connection then
			connection:Disconnect()
			connection = nil
		end
		if ancestryConnection then
			ancestryConnection:Disconnect()
			ancestryConnection = nil
		end
		if oldNamecall and hookmetamethod then
			pcall(hookmetamethod, game, "__namecall", oldNamecall)
		end
		if env[FLAG] == state then
			env[FLAG] = nil
		end
	end

	state.cleanup = cleanup

	connection = player.Idled:Connect(function()
		if not state.active then
			return
		end
		local success, result = pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new(0, 0))
		end)
		if not success then
			reportError("Failed to send anti-AFK input: " .. tostring(result))
		end
	end)

	if game.GameId == TARGET_GAME_ID then
		local Event = game:GetService("ReplicatedStorage").events.afk
		Event:FireServer(false)

		if hookmetamethod and getnamecallmethod then
			local eventsFolder = ReplicatedStorage:FindFirstChild("events")
			local afkRemote = eventsFolder and eventsFolder:FindFirstChild("afk")

			local hookFn = function(self, ...)
				if state.active and not (checkcaller and checkcaller()) and getnamecallmethod() == "FireServer" then
					if not afkRemote or not afkRemote.Parent then
						eventsFolder = ReplicatedStorage:FindFirstChild("events")
						afkRemote = eventsFolder and eventsFolder:FindFirstChild("afk")
					end

					if (afkRemote and self == afkRemote)
						or (typeof(self) == "Instance"
							and self.Name == "afk"
							and self.Parent
							and self.Parent.Name == "events"
							and self.Parent.Parent == ReplicatedStorage)
					then
						return nil
					end
				end

				return oldNamecall(self, ...)
			end

			oldNamecall = hookmetamethod(game, "__namecall", newcclosure and newcclosure(hookFn) or hookFn)
		else
			reportError("Executor does not support hookmetamethod/getnamecallmethod for afk remote hook.")
		end
	end

	ancestryConnection = player.AncestryChanged:Connect(function(_, parent)
		if not parent then
			cleanup()
		end
	end)
end)

if not ok then
	env[FLAG] = nil
	reportError(err)
end