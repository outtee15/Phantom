local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local TextChatService = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CoreGui = game:GetService("CoreGui")

local localPlayer = Players.LocalPlayer

local CONFIG = {
	SourceLang = "auto",     -- "auto" translates any non-English language (or set e.g. "es")
	TargetLang = "en",
	IgnoreSelf = true,       -- Skip translating your own messages
	ShowOriginal = true,     -- Show the original message underneath
	ShowLangTag = true,      -- Show detected language tag e.g. [ES]
	MaxMessages = 60,
	WindowSize = Vector2.new(340, 220),
}

local GUI_NAME = "PhantomTranslatorGui"

-- Clean up previous instance if re-executed
if getgenv then
	local env = getgenv()
	if env.__PhantomTranslatorCleanup then
		pcall(env.__PhantomTranslatorCleanup)
		env.__PhantomTranslatorCleanup = nil
	end
elseif _G.__PhantomTranslatorCleanup then
	pcall(_G.__PhantomTranslatorCleanup)
	_G.__PhantomTranslatorCleanup = nil
end

local function getGuiParent()
	if gethui then
		local ok, hui = pcall(gethui)
		if ok and hui then
			return hui
		end
	end
	local ok = pcall(function()
		return CoreGui:GetChildren()
	end)
	if ok then
		return CoreGui
	end
	return localPlayer:WaitForChild("PlayerGui")
end

local guiParent = getGuiParent()
local existing = guiParent:FindFirstChild(GUI_NAME)
if existing then
	existing:Destroy()
end

-- State
local isActive = true
local isMinimized = false
local isUnloaded = false
local connections = {}
local messageFrames = {}
local translationCache = {}
local cacheOrder = {}
local MAX_CACHE = 100
local pendingCount = 0

-- Colors (Dark theme)
local COLORS = {
	Background = Color3.fromRGB(16, 16, 20),
	Header = Color3.fromRGB(24, 24, 30),
	Surface = Color3.fromRGB(22, 22, 28),
	Border = Color3.fromRGB(46, 46, 56),
	ButtonHover = Color3.fromRGB(40, 40, 50),
	Text = Color3.fromRGB(235, 235, 245),
	Muted = Color3.fromRGB(138, 138, 155),
	Sender = "#7ab4ff",
	Active = Color3.fromRGB(80, 220, 130),
	Paused = Color3.fromRGB(120, 120, 135),
	Warning = Color3.fromRGB(240, 190, 80),
	Close = Color3.fromRGB(220, 90, 90),
}

-- Helpers
local function escapeRichText(str)
	str = tostring(str or "")
	str = str:gsub("&", "&amp;")
	str = str:gsub("<", "&lt;")
	str = str:gsub(">", "&gt;")
	str = str:gsub('"', "&quot;")
	str = str:gsub("'", "&apos;")
	return str
end

local function trim(str)
	return (str:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function shouldSkipText(text)
	local cleaned = trim(text)
	if cleaned == "" or #cleaned < 2 then
		return true
	end
	-- Skip pure ASCII numbers / punctuation / whitespace while allowing non-Latin UTF-8 scripts
	if not cleaned:match("[%a\128-\255]") then
		return true
	end
	-- Skip URLs
	if cleaned:match("^https?://%S+$") then
		return true
	end
	return false
end

local function httpGet(url)
	local reqFunc = (typeof(request) == "function" and request)
		or (typeof(http_request) == "function" and http_request)
		or (syn and typeof(syn.request) == "function" and syn.request)
		or (http and typeof(http.request) == "function" and http.request)

	if reqFunc then
		local ok, res = pcall(reqFunc, {
			Url = url,
			Method = "GET",
			Headers = {
				["User-Agent"] = "Mozilla/5.0",
			},
		})
		if ok and res and res.Body and (res.Success ~= false) and (not res.StatusCode or res.StatusCode == 200) then
			return true, res.Body
		end
	end

	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	return ok, body
end

local function cachePut(key, entry)
	if not translationCache[key] then
		table.insert(cacheOrder, key)
		if #cacheOrder > MAX_CACHE then
			local oldest = table.remove(cacheOrder, 1)
			translationCache[oldest] = nil
		end
	end
	translationCache[key] = entry
end

-- Build GUI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = GUI_NAME
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = guiParent

local mainFrame = Instance.new("Frame")
mainFrame.Name = "Main"
mainFrame.AnchorPoint = Vector2.new(1, 1)
mainFrame.Position = UDim2.new(1, -16, 1, -16)
mainFrame.Size = UDim2.fromOffset(CONFIG.WindowSize.X, CONFIG.WindowSize.Y)
mainFrame.BackgroundColor3 = COLORS.Background
mainFrame.BackgroundTransparency = 0.08
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 8)
mainCorner.Parent = mainFrame

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = COLORS.Border
mainStroke.Thickness = 1
mainStroke.Parent = mainFrame

-- Header
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 30)
header.BackgroundColor3 = COLORS.Header
header.BorderSizePixel = 0
header.Parent = mainFrame

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 8)
headerCorner.Parent = header

-- Square off bottom corners of header when expanded
local headerFill = Instance.new("Frame")
headerFill.Name = "HeaderFill"
headerFill.Size = UDim2.new(1, 0, 0, 8)
headerFill.Position = UDim2.new(0, 0, 1, -8)
headerFill.BackgroundColor3 = COLORS.Header
headerFill.BorderSizePixel = 0
headerFill.Parent = header

local headerDivider = Instance.new("Frame")
headerDivider.Name = "Divider"
headerDivider.Size = UDim2.new(1, 0, 0, 1)
headerDivider.Position = UDim2.new(0, 0, 1, -1)
headerDivider.BackgroundColor3 = COLORS.Border
headerDivider.BorderSizePixel = 0
headerDivider.Parent = header

local statusDot = Instance.new("Frame")
statusDot.Name = "StatusDot"
statusDot.AnchorPoint = Vector2.new(0, 0.5)
statusDot.Position = UDim2.new(0, 10, 0.5, 0)
statusDot.Size = UDim2.fromOffset(7, 7)
statusDot.BackgroundColor3 = COLORS.Active
statusDot.BorderSizePixel = 0
statusDot.Parent = header

local dotCorner = Instance.new("UICorner")
dotCorner.CornerRadius = UDim.new(1, 0)
dotCorner.Parent = statusDot

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "Title"
titleLabel.BackgroundTransparency = 1
titleLabel.Position = UDim2.new(0, 23, 0, 0)
titleLabel.Size = UDim2.new(1, -145, 1, 0)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.Text = "Auto -> EN Chat"
titleLabel.TextColor3 = COLORS.Text
titleLabel.TextSize = 12
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

local function createHeaderButton(name, text, xOffset, width, textColor)
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Position = UDim2.new(1, xOffset, 0.5, 0)
	btn.Size = UDim2.fromOffset(width, 20)
	btn.BackgroundColor3 = COLORS.Surface
	btn.BackgroundTransparency = 1
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.GothamMedium
	btn.Text = text
	btn.TextColor3 = textColor or COLORS.Muted
	btn.TextSize = 11
	btn.Parent = header

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = btn

	table.insert(connections, btn.MouseEnter:Connect(function()
		btn.BackgroundTransparency = 0
		btn.BackgroundColor3 = COLORS.ButtonHover
	end))
	table.insert(connections, btn.MouseLeave:Connect(function()
		btn.BackgroundTransparency = 1
	end))

	return btn
end

local closeBtn = createHeaderButton("Close", "X", -6, 22, COLORS.Close)
local minBtn = createHeaderButton("Minimize", "-", -30, 22, COLORS.Muted)
local clearBtn = createHeaderButton("Clear", "CLR", -54, 30, COLORS.Muted)
local toggleBtn = createHeaderButton("Toggle", "ON", -86, 30, COLORS.Active)

-- Body / Scrolling Log
local scrollFrame = Instance.new("ScrollingFrame")
scrollFrame.Name = "Log"
scrollFrame.Position = UDim2.new(0, 0, 0, 30)
scrollFrame.Size = UDim2.new(1, 0, 1, -30)
scrollFrame.BackgroundTransparency = 1
scrollFrame.BorderSizePixel = 0
scrollFrame.ScrollBarThickness = 3
scrollFrame.ScrollBarImageColor3 = COLORS.Border
scrollFrame.CanvasSize = UDim2.fromOffset(0, 0)
scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
scrollFrame.Parent = mainFrame

local listPadding = Instance.new("UIPadding")
listPadding.PaddingTop = UDim.new(0, 6)
listPadding.PaddingBottom = UDim.new(0, 6)
listPadding.PaddingLeft = UDim.new(0, 8)
listPadding.PaddingRight = UDim.new(0, 8)
listPadding.Parent = scrollFrame

local listLayout = Instance.new("UIListLayout")
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Padding = UDim.new(0, 5)
listLayout.Parent = scrollFrame

local emptyLabel = Instance.new("TextLabel")
emptyLabel.Name = "EmptyHint"
emptyLabel.Position = UDim2.new(0, 0, 0, 30)
emptyLabel.Size = UDim2.new(1, 0, 1, -30)
emptyLabel.BackgroundTransparency = 1
emptyLabel.Font = Enum.Font.Gotham
emptyLabel.Text = "Waiting for non-English chat messages..."
emptyLabel.TextColor3 = COLORS.Muted
emptyLabel.TextTransparency = 0.35
emptyLabel.TextSize = 11
emptyLabel.Parent = mainFrame

local messageOrder = 0

local function isNearBottom()
	local maxY = math.max(0, scrollFrame.AbsoluteCanvasSize.Y - scrollFrame.AbsoluteSize.Y)
	return (maxY - scrollFrame.CanvasPosition.Y) <= 45
end

local function scrollToBottom()
	task.defer(function()
		if isUnloaded then
			return
		end
		local maxY = math.max(0, scrollFrame.AbsoluteCanvasSize.Y - scrollFrame.AbsoluteSize.Y)
		scrollFrame.CanvasPosition = Vector2.new(0, maxY)
	end)
end

local function addMessageEntry(senderName, translatedText, originalText, detectedLang)
	if isUnloaded then
		return
	end

	local autoScroll = isNearBottom()
	emptyLabel.Visible = false
	messageOrder += 1

	local entry = Instance.new("Frame")
	entry.Name = "Msg"
	entry.LayoutOrder = messageOrder
	entry.Size = UDim2.new(1, 0, 0, 0)
	entry.AutomaticSize = Enum.AutomaticSize.Y
	entry.BackgroundColor3 = COLORS.Surface
	entry.BackgroundTransparency = 0.35
	entry.BorderSizePixel = 0
	entry.Parent = scrollFrame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = entry

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = entry

	local entryLayout = Instance.new("UIListLayout")
	entryLayout.SortOrder = Enum.SortOrder.LayoutOrder
	entryLayout.Padding = UDim.new(0, 1)
	entryLayout.Parent = entry

	local langTag = ""
	if CONFIG.ShowLangTag and detectedLang and detectedLang ~= "" then
		langTag = string.format(' <font color="#8a8a9b">[%s]</font>', escapeRichText(detectedLang:upper()))
	end

	local mainLabel = Instance.new("TextLabel")
	mainLabel.LayoutOrder = 1
	mainLabel.Size = UDim2.new(1, 0, 0, 0)
	mainLabel.AutomaticSize = Enum.AutomaticSize.Y
	mainLabel.BackgroundTransparency = 1
	mainLabel.RichText = true
	mainLabel.Font = Enum.Font.Gotham
	mainLabel.Text = string.format(
		'<font color="%s"><b>%s</b></font>%s: %s',
		COLORS.Sender,
		escapeRichText(senderName),
		langTag,
		escapeRichText(translatedText)
	)
	mainLabel.TextColor3 = COLORS.Text
	mainLabel.TextSize = 12
	mainLabel.TextWrapped = true
	mainLabel.TextXAlignment = Enum.TextXAlignment.Left
	mainLabel.Parent = entry

	if CONFIG.ShowOriginal and originalText and trim(originalText):lower() ~= trim(translatedText):lower() then
		local origLabel = Instance.new("TextLabel")
		origLabel.LayoutOrder = 2
		origLabel.Size = UDim2.new(1, 0, 0, 0)
		origLabel.AutomaticSize = Enum.AutomaticSize.Y
		origLabel.BackgroundTransparency = 1
		origLabel.Font = Enum.Font.Gotham
		origLabel.Text = originalText
		origLabel.TextColor3 = COLORS.Muted
		origLabel.TextSize = 10
		origLabel.TextWrapped = true
		origLabel.TextXAlignment = Enum.TextXAlignment.Left
		origLabel.Parent = entry
	end

	table.insert(messageFrames, entry)
	while #messageFrames > CONFIG.MaxMessages do
		local oldest = table.remove(messageFrames, 1)
		if oldest then
			oldest:Destroy()
		end
	end

	if autoScroll then
		scrollToBottom()
	end
end

local function clearMessages()
	for _, frame in ipairs(messageFrames) do
		frame:Destroy()
	end
	table.clear(messageFrames)
	emptyLabel.Visible = not isMinimized
end

-- Translation (with fallback endpoints)
local function decodeJson(body)
	if type(body) ~= "string" then
		return nil
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(body)
	end)
	if ok then
		return data
	end
	return nil
end

local function tryGoogleClients5(encoded)
	local url = string.format(
		"https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=auto&tl=%s&q=%s",
		CONFIG.TargetLang,
		encoded
	)
	local ok, body = httpGet(url)
	if not ok then
		return nil, nil
	end
	local data = decodeJson(body)
	if type(data) ~= "table" then
		return nil, nil
	end

	local first = data[1]
	if type(first) == "table" and type(first[1]) == "string" then
		local translated = trim(first[1])
		local detectedLang = type(first[2]) == "string" and first[2]:lower() or ""
		if translated ~= "" then
			return translated, detectedLang
		end
	elseif type(first) == "string" then
		local translated = trim(first)
		if translated ~= "" then
			return translated, ""
		end
	end
	return nil, nil
end

local function tryGoogleSingle(encoded)
	local url = string.format(
		"https://translate.googleapis.com/translate_a/single?client=dict-chrome-ex&sl=auto&tl=%s&dt=t&q=%s",
		CONFIG.TargetLang,
		encoded
	)
	local ok, body = httpGet(url)
	if not ok then
		return nil, nil
	end
	local data = decodeJson(body)
	if type(data) ~= "table" or type(data[1]) ~= "table" then
		return nil, nil
	end

	local parts = {}
	for _, chunk in ipairs(data[1]) do
		if type(chunk) == "table" and type(chunk[1]) == "string" then
			table.insert(parts, chunk[1])
		end
	end
	local translated = trim(table.concat(parts))
	local detectedLang = type(data[3]) == "string" and data[3]:lower() or ""
	if translated ~= "" then
		return translated, detectedLang
	end
	return nil, nil
end

local function tryMyMemory(encoded)
	local url = string.format(
		"https://api.mymemory.translated.net/get?q=%s&langpair=autodetect|%s",
		encoded,
		CONFIG.TargetLang
	)
	local ok, body = httpGet(url)
	if not ok then
		return nil, nil
	end
	local data = decodeJson(body)
	if type(data) ~= "table" or data.responseStatus ~= 200 or type(data.responseData) ~= "table" then
		return nil, nil
	end
	local translated = type(data.responseData.translatedText) == "string" and trim(data.responseData.translatedText) or ""
	local detectedLang = type(data.responseData.detectedLanguage) == "string" and data.responseData.detectedLanguage:lower() or ""
	if translated ~= "" then
		return translated, detectedLang
	end
	return nil, nil
end

local function translateText(text)
	local cleaned = trim(text)
	local cacheKey = cleaned:lower()
	local cached = translationCache[cacheKey]
	if cached then
		return cached.translated, cached.detectedLang, true
	end

	local encoded = HttpService:UrlEncode(cleaned)
	local providers = { tryGoogleClients5, tryGoogleSingle, tryMyMemory }
	for _, provider in ipairs(providers) do
		local translated, detectedLang = provider(encoded)
		if translated then
			cachePut(cacheKey, {
				translated = translated,
				detectedLang = detectedLang or "",
			})
			return translated, detectedLang or "", true
		end
	end

	return nil, nil, false
end

local function matchesLang(lang, target)
	if not lang or lang == "" then
		return false
	end
	return lang == target or lang:sub(1, #target + 1) == (target .. "-")
end

local function handleIncomingMessage(senderName, text, isSelf)
	if isUnloaded or not isActive then
		return
	end
	if CONFIG.IgnoreSelf and isSelf then
		return
	end
	if shouldSkipText(text) then
		return
	end
	if pendingCount >= 8 then
		return
	end

	pendingCount += 1
	task.spawn(function()
		local translated, detectedLang, ok = translateText(text)
		pendingCount = math.max(0, pendingCount - 1)

		if isUnloaded or not isActive then
			return
		end

		if not ok then
			statusDot.BackgroundColor3 = COLORS.Warning
			return
		end

		statusDot.BackgroundColor3 = COLORS.Active

		if not translated then
			return
		end

		local isTarget = matchesLang(detectedLang, CONFIG.TargetLang)
		local langMatches = (CONFIG.SourceLang == "auto" and not isTarget)
			or matchesLang(detectedLang, CONFIG.SourceLang)

		if langMatches and trim(translated):lower() ~= trim(text):lower() then
			addMessageEntry(senderName, translated, trim(text), detectedLang)
		end
	end)
end

-- Dragging (mouse & touch)
local dragging = false
local dragStart
local startPos

table.insert(connections, header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = mainFrame.Position
		local endConn
		endConn = input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				dragging = false
				if endConn then
					endConn:Disconnect()
				end
			end
		end)
	end
end))

table.insert(connections, UserInputService.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = input.Position - dragStart
		mainFrame.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + delta.X,
			startPos.Y.Scale,
			startPos.Y.Offset + delta.Y
		)
	end
end))

-- Button actions
local function updateToggleUI()
	toggleBtn.Text = isActive and "ON" or "OFF"
	toggleBtn.TextColor3 = isActive and COLORS.Active or COLORS.Paused
	statusDot.BackgroundColor3 = isActive and COLORS.Active or COLORS.Paused
end

table.insert(connections, toggleBtn.MouseButton1Click:Connect(function()
	isActive = not isActive
	updateToggleUI()
end))

table.insert(connections, clearBtn.MouseButton1Click:Connect(clearMessages))

table.insert(connections, minBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	minBtn.Text = isMinimized and "+" or "-"
	scrollFrame.Visible = not isMinimized
	headerFill.Visible = not isMinimized
	headerDivider.Visible = not isMinimized
	emptyLabel.Visible = (not isMinimized) and (#messageFrames == 0)
	mainFrame.Size = isMinimized
		and UDim2.fromOffset(CONFIG.WindowSize.X, 30)
		or UDim2.fromOffset(CONFIG.WindowSize.X, CONFIG.WindowSize.Y)
end))

local function cleanup()
	if isUnloaded then
		return
	end
	isUnloaded = true
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
	if screenGui then
		screenGui:Destroy()
	end
end

table.insert(connections, closeBtn.MouseButton1Click:Connect(cleanup))

if getgenv then
	getgenv().__PhantomTranslatorCleanup = cleanup
else
	_G.__PhantomTranslatorCleanup = cleanup
end

-- Chat listeners (supports TextChatService, Legacy Chat, and Player.Chatted fallback)
local hookedChat = false

if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
	hookedChat = true
	table.insert(connections, TextChatService.MessageReceived:Connect(function(message)
		if not message or not message.TextSource then
			return
		end
		if message.Status ~= Enum.TextChatMessageStatus.Success then
			return
		end
		local userId = message.TextSource.UserId
		local sender = Players:GetPlayerByUserId(userId)
		local displayName = sender and (sender.DisplayName or sender.Name) or message.TextSource.Name or "Unknown"
		handleIncomingMessage(displayName, message.Text, userId == localPlayer.UserId)
	end))
end

if not hookedChat then
	local defaultChatEvents = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
	local onMessageDoneFiltering = defaultChatEvents and defaultChatEvents:FindFirstChild("OnMessageDoneFiltering")
	if onMessageDoneFiltering and onMessageDoneFiltering:IsA("RemoteEvent") then
		hookedChat = true
		table.insert(connections, onMessageDoneFiltering.OnClientEvent:Connect(function(data)
			if type(data) ~= "table" or type(data.Message) ~= "string" then
				return
			end
			local speakerName = tostring(data.FromSpeaker or "Unknown")
			local sender = Players:FindFirstChild(speakerName)
			local displayName = sender and sender.DisplayName or speakerName
			local isSelf = (sender == localPlayer) or (speakerName == localPlayer.Name)
			handleIncomingMessage(displayName, data.Message, isSelf)
		end))
	end
end

if not hookedChat then
	local function hookPlayer(player)
		table.insert(connections, player.Chatted:Connect(function(msg)
			handleIncomingMessage(player.DisplayName, msg, player == localPlayer)
		end))
	end
	for _, player in ipairs(Players:GetPlayers()) do
		hookPlayer(player)
	end
	table.insert(connections, Players.PlayerAdded:Connect(hookPlayer))
end
