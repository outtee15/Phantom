if not game:IsLoaded() then
	game.Loaded:Wait()
end

if game.GameId ~= 3508322461 then
	return
end

if not game:GetService("Players").LocalPlayer.Character then
	game:GetService("Players").LocalPlayer.CharacterAdded:Wait()
end

local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local StarterGui = game:GetService("StarterGui")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local CONFIG = {
	HiddenFolderName = "Hidden",
	MarkHiddenStats = true,
	HiddenStatPrefix = "*",
	HiddenStatColor = Color3.fromRGB(255, 200, 60),
	MovesetAttribute = "Moveset",
	MovesetGameId = 3508322461,
	MovesetFallback = "None",
	ToggleKey = Enum.KeyCode.Tab,
	FriendRefreshSeconds = 60,
	HighlightFillColor = Color3.fromRGB(255, 200, 60),
	HighlightFillTransparency = 0.7,
	HighlightOutlineColor = Color3.fromRGB(255, 255, 255),
	HighlightNameColor = Color3.fromRGB(255, 255, 0),
	MaxStats = 8,
	MaxHeightScale = 0.6,
	NameWidth = 160,
	StatWidth = 80,
	RowHeight = 41,
	HeaderHeight = 24,
	CloseWidth = 26,
	MenuWidth = 293,
	MenuHeaderHeight = 64,
	MenuRowHeight = 56,
}

local COLORS = {
	Background = Color3.fromRGB(17, 18, 22),
	MenuHeader = Color3.fromRGB(35, 37, 43),
	Text = Color3.fromRGB(255, 255, 255),
	SubText = Color3.fromRGB(190, 192, 198),
}

local FONT = Enum.Font.BuilderSansMedium
local FONT_BOLD = Enum.Font.BuilderSansBold

local GLYPH_VERIFIED = utf8.char(0xE000)

local SHOW_MOVESET = game.GameId == CONFIG.MovesetGameId

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local GUI_NAME = "CustomLeaderboard"
local KILL_NAME = "Kill"

local alive = true
local scriptConnections = {}
local promptConnections = {}

local function track(connection)
	table.insert(scriptConnections, connection)
	return connection
end

local function stopRunningCopies()
	local replacedCopy = false
	for _, oldGui in ipairs(playerGui:GetChildren()) do
		if oldGui.Name == GUI_NAME then
			replacedCopy = true
			local kill = oldGui:FindFirstChild(KILL_NAME)
			if kill and kill:IsA("BindableEvent") then
				kill:Fire()
				local deadline = os.clock() + 1
				while oldGui.Parent and os.clock() < deadline do
					task.wait()
				end
			end
			if oldGui.Parent then
				oldGui:Destroy()
			end
		end
	end
	return replacedCopy
end

local replacedCopy = stopRunningCopies()

if not replacedCopy and not StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.PlayerList) then
	return
end

-- Instant ProximityPrompts
local function isPrompt(object)
	local ok, result = pcall(function()
		return object:IsA("ProximityPrompt")
	end)
	return ok and result
end

local function makeInstant(object)
	if not alive or not isPrompt(object) or promptConnections[object] then
		return
	end
	object.HoldDuration = 0
	promptConnections[object] = object:GetPropertyChangedSignal("HoldDuration"):Connect(function()
		if alive and object.HoldDuration ~= 0 then
			object.HoldDuration = 0
		end
	end)
end

track(game.DescendantAdded:Connect(makeInstant))
track(game.DescendantRemoving:Connect(function(object)
	local conn = promptConnections[object]
	if conn then
		conn:Disconnect()
		promptConnections[object] = nil
	end
end))

task.spawn(function()
	for _, object in ipairs(game:GetDescendants()) do
		if not alive then
			return
		end
		makeInstant(object)
	end
end)

local function disableDefaultList()
	for _ = 1, 20 do
		if not alive then
			return
		end
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		end)
		if ok then
			return
		end
		task.wait(0.25)
	end
	warn("[CustomLeaderboard] Could not disable the default leaderboard")
end

task.spawn(disableDefaultList)

track(StarterGui.CoreGuiChangedSignal:Connect(function(coreGuiType, enabled)
	if enabled and (coreGuiType == Enum.CoreGuiType.PlayerList or coreGuiType == Enum.CoreGuiType.All) then
		task.defer(disableDefaultList)
	end
end))

local function create(className, props, parent)
	local object = Instance.new(className)
	if object:IsA("GuiObject") then
		object.BorderSizePixel = 0
	end
	for key, value in pairs(props) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function label(props, parent)
	local object = create("TextLabel", {
		BackgroundTransparency = 1,
		Font = FONT,
		TextColor3 = COLORS.Text,
		TextSize = 15,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, nil)
	for key, value in pairs(props) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function divider(parent)
	return create("Frame", {
		Name = "Divider",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.85,
	}, parent)
end

local function iconLine(parent, x, y, length, rotation)
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(length, 2),
		Rotation = rotation,
		BackgroundColor3 = COLORS.Text,
	}, parent)
end

local function iconOutline(parent, x, y, width, height, radius)
	local shape = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, height),
		BackgroundTransparency = 1,
	}, parent)
	create("UICorner", { CornerRadius = UDim.new(0, radius) }, shape)
	create("UIStroke", { Color = COLORS.Text, Thickness = 2 }, shape)
end

local function iconPath(parent, points)
	for index = 1, #points do
		local from = points[index]
		local to = points[index % #points + 1]
		local offset = to - from
		local middle = (from + to) / 2
		iconLine(parent, middle.X, middle.Y, offset.Magnitude + 1, math.deg(math.atan2(offset.Y, offset.X)))
	end
end

local function drawIcon(kind, props, parent)
	local holder = create("Frame", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(24, 24),
	}, nil)
	for key, value in pairs(props) do
		holder[key] = value
	end

	if kind == "Friend" or kind == "AddFriend" or kind == "Unfriend" then
		iconOutline(holder, 9, 7, 7, 7, 4)
		iconOutline(holder, 9, 18, 13, 6, 3)
		if kind ~= "Friend" then
			iconLine(holder, 20, 8, 8, 0)
		end
		if kind == "AddFriend" then
			iconLine(holder, 20, 8, 8, 90)
		end
	elseif kind == "Inspect" then
		iconOutline(holder, 10, 10, 15, 15, 8)
		iconLine(holder, 19, 19, 9, 45)
		iconLine(holder, 10, 10, 8, 0)
		iconLine(holder, 10, 10, 8, 90)
	elseif kind == "Block" then
		iconOutline(holder, 12, 12, 18, 18, 9)
		iconLine(holder, 12, 12, 18, 45)
	elseif kind == "Report" then
		iconLine(holder, 4, 12, 20, 90)
		iconOutline(holder, 13, 8, 15, 9, 1)
	elseif kind == "Moveset" then
		iconLine(holder, 12, 12, 24, 45)
		iconLine(holder, 12, 12, 24, -45)
		iconLine(holder, 7, 17, 8, 45)
		iconLine(holder, 17, 17, 8, -45)
	elseif kind == "Plus" then
		iconPath(holder, {
			Vector2.new(12, 1),
			Vector2.new(22, 6.5),
			Vector2.new(22, 17.5),
			Vector2.new(12, 23),
			Vector2.new(2, 17.5),
			Vector2.new(2, 6.5),
		})
		label({
			Name = "Letter",
			Text = "P",
			Font = FONT_BOLD,
			TextSize = 17,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 1),
		}, holder)
	elseif kind == "Creator" then
		iconPath(holder, {
			Vector2.new(3, 6),
			Vector2.new(5, 20),
			Vector2.new(19, 20),
			Vector2.new(21, 6),
			Vector2.new(16, 12),
			Vector2.new(12, 4),
			Vector2.new(8, 12),
		})
	elseif kind == "Highlight" then
		iconOutline(holder, 12, 12, 8, 8, 4)
		iconLine(holder, 12, 2, 4, 90)
		iconLine(holder, 12, 22, 4, 90)
		iconLine(holder, 2, 12, 4, 0)
		iconLine(holder, 22, 12, 4, 0)
		iconLine(holder, 5, 5, 4, 45)
		iconLine(holder, 19, 19, 4, 45)
		iconLine(holder, 19, 5, 4, -45)
		iconLine(holder, 5, 19, 4, -45)
	elseif kind == "Close" then
		iconLine(holder, 12, 12, 14, 45)
		iconLine(holder, 12, 12, 14, -45)
	end

	holder.Parent = parent
	return holder
end

local screenGui = create("ScreenGui", {
	Name = GUI_NAME,
	ResetOnSpawn = false,
	DisplayOrder = 50,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local listFrame = create("Frame", {
	Name = "List",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -4, 0, 4),
	Size = UDim2.fromOffset(CONFIG.NameWidth, CONFIG.HeaderHeight),
	BackgroundColor3 = COLORS.Background,
	BackgroundTransparency = 0.25,
	Active = true,
}, screenGui)
create("UICorner", { CornerRadius = UDim.new(0, 6) }, listFrame)

local headerFrame = create("Frame", {
	Name = "Header",
	Size = UDim2.new(1, 0, 0, CONFIG.HeaderHeight),
	BackgroundTransparency = 1,
}, listFrame)
divider(headerFrame)

label({
	Name = "Title",
	Text = "People",
	TextSize = 13,
	TextColor3 = COLORS.SubText,
	TextXAlignment = Enum.TextXAlignment.Left,
	Position = UDim2.fromOffset(15, 0),
	Size = UDim2.new(0, CONFIG.NameWidth - 15, 1, 0),
}, headerFrame)

local scroller = create("ScrollingFrame", {
	Name = "Scroller",
	Position = UDim2.fromOffset(0, CONFIG.HeaderHeight),
	Size = UDim2.new(1, 0, 1, -CONFIG.HeaderHeight),
	BackgroundTransparency = 1,
	CanvasSize = UDim2.new(),
	ScrollingDirection = Enum.ScrollingDirection.Y,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = Color3.new(1, 1, 1),
	ScrollBarImageTransparency = 0.6,
	ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
}, listFrame)

local listLayout = create("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
}, scroller)

local rows = {}
local teamRows = {}
local headerCells = {}
local playerConnections = {}
local statConnections = {}
local statFirstSeen = {}
local statCounter = 0
local friends = {}
local creators = {}
local highlighted = {}
local highlights = {}
local friendVersion = 0
local blocked = {}
local columnCount = 0

local openPlayer = nil
local menuFrame = nil
local menuConnections = {}

local queueRefresh
local openMenu
local closeMenu

local function disconnectAll(connections)
	if connections then
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		table.clear(connections)
	end
end

local function notify(title, text)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = title, Text = text, Duration = 5 })
	end)
end

local function readStat(stat, into, isHidden)
	if not stat:IsA("ValueBase") then
		return
	end
	if not statFirstSeen[stat.Name] then
		statCounter += 1
		statFirstSeen[stat.Name] = statCounter
	end
	local priority = stat:FindFirstChild("Priority")
	into[stat.Name] = {
		value = (stat :: any).Value,
		isHidden = isHidden,
		isPrimary = stat:FindFirstChild("IsPrimary") ~= nil,
		priority = if priority and priority:IsA("ValueBase") then tonumber((priority :: any).Value) or 0 else 0,
	}
end

local function collectStats(player)
	local stats = {}
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		for _, child in ipairs(leaderstats:GetChildren()) do
			if child.Name ~= CONFIG.HiddenFolderName then
				readStat(child, stats, false)
			end
		end
		local hidden = leaderstats:FindFirstChild(CONFIG.HiddenFolderName)
		if hidden then
			for _, child in ipairs(hidden:GetChildren()) do
				readStat(child, stats, true)
			end
		end
	end
	return stats
end

local function buildColumns(statsByPlayer)
	local merged = {}
	for _, stats in pairs(statsByPlayer) do
		for name, info in pairs(stats) do
			local column = merged[name]
			if not column then
				column = { name = name, isHidden = false, isPrimary = false, priority = 0 }
				merged[name] = column
			end
			column.isHidden = column.isHidden or info.isHidden
			column.isPrimary = column.isPrimary or info.isPrimary
			column.priority = math.max(column.priority, info.priority)
		end
	end

	local columns = {}
	for _, column in pairs(merged) do
		table.insert(columns, column)
	end
	table.sort(columns, function(a, b)
		if a.isPrimary ~= b.isPrimary then
			return a.isPrimary
		end
		if a.priority ~= b.priority then
			return a.priority > b.priority
		end
		return statFirstSeen[a.name] < statFirstSeen[b.name]
	end)

	local available = screenGui.AbsoluteSize.X * 0.7 - CONFIG.NameWidth - CONFIG.CloseWidth
	local limit = math.clamp(math.floor(available / CONFIG.StatWidth), 1, CONFIG.MaxStats)
	while #columns > limit do
		table.remove(columns)
	end
	return columns
end

local SUFFIXES = {
	{ 1e15, "Qa" },
	{ 1e12, "T" },
	{ 1e9, "B" },
	{ 1e6, "M" },
}

local function formatNumber(value)
	if value ~= value or value == math.huge or value == -math.huge then
		return tostring(value)
	end
	local sign = if value < 0 then "-" else ""
	local absolute = math.abs(value)

	if absolute >= 1e7 then
		for _, suffix in ipairs(SUFFIXES) do
			if absolute >= suffix[1] then
				return sign .. string.format("%.2f", math.floor(absolute / suffix[1] * 100) / 100) .. suffix[2]
			end
		end
	end

	local whole = math.floor(absolute)
	local digits = string.format("%d", whole)
	local withCommas = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	local fraction = absolute - whole
	if fraction >= 0.01 then
		withCommas ..= string.format("%.2f", math.floor(fraction * 100) / 100):sub(2)
	end
	return sign .. withCommas
end

local function formatValue(value)
	if value == nil then
		return "-"
	elseif type(value) == "number" then
		return formatNumber(value)
	end
	return tostring(value)
end

local function sortKey(value)
	if type(value) == "string" and tonumber(value) then
		value = tonumber(value)
	end
	if value == nil or value ~= value then
		return 0, 0
	elseif type(value) == "number" then
		return 2, value
	end
	return 1, string.lower(tostring(value))
end

local function setCells(cells, parent, count, bold)
	while #cells > count do
		table.remove(cells):Destroy()
	end
	while #cells < count do
		local index = #cells
		table.insert(cells, label({
			Name = "Stat" .. (index + 1),
			Font = if bold then FONT_BOLD else FONT,
			Position = UDim2.fromOffset(CONFIG.NameWidth + index * CONFIG.StatWidth, 0),
			Size = UDim2.new(0, CONFIG.StatWidth - 8, 1, 0),
		}, parent))
	end
end

local function updateRowHighlight(player)
	local row = rows[player]
	if not row then
		return
	end
	if openPlayer == player then
		row.button.BackgroundTransparency = 0.85
	elseif row.hovered then
		row.button.BackgroundTransparency = 0.92
	else
		row.button.BackgroundTransparency = 1
	end
end

local function hasPlus(player)
	local ok, result = pcall(function()
		return player.HasRobloxSubscription
	end)
	return ok and result == true
end

local function createPlayerRow(player)
	local isLocal = player == localPlayer
	local font = if isLocal then FONT_BOLD else FONT

	local button = create("TextButton", {
		Name = player.Name,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, CONFIG.RowHeight),
	}, scroller)
	divider(button)

	local icons = {}
	for _, kind in ipairs({ "Creator", "Friend", "Plus" }) do
		local icon = drawIcon(kind, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 14, 0.5, 0),
			Visible = false,
		}, button)
		create("UIScale", { Scale = 0.7 }, icon)
		icons[kind] = icon
	end

	local nameLabel = label({
		Name = "PlayerName",
		Font = font,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(40, 0),
		Size = UDim2.new(0, CONFIG.NameWidth - 44, 1, 0),
	}, button)

	local row = {
		button = button,
		icons = icons,
		nameLabel = nameLabel,
		cells = {},
		hovered = false,
		bold = isLocal,
	}
	rows[player] = row

	button.MouseEnter:Connect(function()
		row.hovered = true
		updateRowHighlight(player)
	end)
	button.MouseLeave:Connect(function()
		row.hovered = false
		updateRowHighlight(player)
	end)
	button.Activated:Connect(function()
		if openPlayer == player then
			closeMenu()
		else
			openMenu(player)
		end
	end)

	return row
end

local function updatePlayerRow(row, player, stats, columns, order)
	row.button.LayoutOrder = order

	local name = player.DisplayName
	if player.HasVerifiedBadge then
		name ..= " " .. GLYPH_VERIFIED
	end
	row.nameLabel.Text = name
	row.nameLabel.TextColor3 = if highlighted[player] then CONFIG.HighlightNameColor else COLORS.Text

	local shownIcon = nil
	if creators[player.UserId] then
		shownIcon = "Creator"
	elseif friends[player.UserId] then
		shownIcon = "Friend"
	elseif hasPlus(player) then
		shownIcon = "Plus"
	end
	for kind, icon in pairs(row.icons) do
		icon.Visible = kind == shownIcon
	end

	setCells(row.cells, row.button, #columns, row.bold)
	for index, column in ipairs(columns) do
		local info = stats[column.name]
		row.cells[index].Text = formatValue(if info then info.value else nil)
		row.cells[index].TextColor3 = if CONFIG.MarkHiddenStats and info and info.isHidden
			then CONFIG.HiddenStatColor
			else COLORS.Text
	end
end

local function createTeamRow(key)
	local frame = create("Frame", {
		Name = "Team",
		BackgroundTransparency = 0.35,
		Size = UDim2.new(1, 0, 0, CONFIG.HeaderHeight + 4),
	}, scroller)
	local nameLabel = label({
		Name = "TeamName",
		Font = FONT_BOLD,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(15, 0),
		Size = UDim2.new(0, CONFIG.NameWidth - 19, 1, 0),
	}, frame)
	local row = { frame = frame, nameLabel = nameLabel, cells = {} }
	teamRows[key] = row
	return row
end

local function updateListSize()
	local width = CONFIG.NameWidth + columnCount * CONFIG.StatWidth + CONFIG.CloseWidth
	local content = listLayout.AbsoluteContentSize.Y
	local maxHeight = screenGui.AbsoluteSize.Y * CONFIG.MaxHeightScale
	listFrame.Size = UDim2.fromOffset(width, math.min(content + CONFIG.HeaderHeight, maxHeight))
	scroller.CanvasSize = UDim2.fromOffset(0, content)
end

local function refresh()
	local statsByPlayer = {}
	local playerList = Players:GetPlayers()
	for _, player in ipairs(playerList) do
		statsByPlayer[player] = collectStats(player)
	end

	local columns = buildColumns(statsByPlayer)
	columnCount = #columns

	setCells(headerCells, headerFrame, #columns, false)
	for index, column in ipairs(columns) do
		local marked = CONFIG.MarkHiddenStats and column.isHidden
		headerCells[index].Text = if marked then CONFIG.HiddenStatPrefix .. column.name else column.name
		headerCells[index].TextSize = 13
		headerCells[index].TextColor3 = if marked then CONFIG.HiddenStatColor else COLORS.SubText
	end

	local mainStat = if columns[1] then columns[1].name else nil
	local function mainValue(player)
		local info = mainStat and statsByPlayer[player][mainStat]
		return if info then info.value else nil
	end
	table.sort(playerList, function(a, b)
		local rankA, valueA = sortKey(mainValue(a))
		local rankB, valueB = sortKey(mainValue(b))
		if rankA ~= rankB then
			return rankA > rankB
		end
		if valueA ~= valueB then
			return valueA > valueB
		end
		local nameA, nameB = string.lower(a.DisplayName), string.lower(b.DisplayName)
		if nameA ~= nameB then
			return nameA < nameB
		end
		return a.UserId < b.UserId
	end)

	local order = 0
	local function place(player)
		order += 1
		local row = rows[player] or createPlayerRow(player)
		updatePlayerRow(row, player, statsByPlayer[player], columns, order)
	end

	local usedTeams = {}
	local teamList = Teams:GetTeams()
	if #teamList == 0 then
		for _, player in ipairs(playerList) do
			place(player)
		end
	else
		local groups = {}
		local groupByKey = {}
		for index, team in ipairs(teamList) do
			local group = {
				key = team,
				name = team.Name,
				color = team.TeamColor.Color,
				members = {},
				totals = {},
				index = index,
			}
			table.insert(groups, group)
			groupByKey[team] = group
		end

		local neutral = {
			key = "Neutral",
			name = "Neutral",
			color = Color3.fromRGB(120, 122, 128),
			members = {},
			totals = {},
			index = math.huge,
		}
		for _, player in ipairs(playerList) do
			local group = if player.Team and not player.Neutral then groupByKey[player.Team] else nil
			table.insert((group or neutral).members, player)
		end
		if #neutral.members > 0 then
			table.insert(groups, neutral)
		end

		for _, group in ipairs(groups) do
			for _, player in ipairs(group.members) do
				for index, column in ipairs(columns) do
					local info = statsByPlayer[player][column.name]
					local value = info and info.value
					if type(value) == "number" and value == value then
						group.totals[index] = (group.totals[index] or 0) + value
					end
				end
			end
		end

		table.sort(groups, function(a, b)
			if (a.key == "Neutral") ~= (b.key == "Neutral") then
				return b.key == "Neutral"
			end
			local totalA, totalB = a.totals[1] or 0, b.totals[1] or 0
			if totalA == totalA and totalB == totalB and totalA ~= totalB then
				return totalA > totalB
			end
			return a.index < b.index
		end)

		for _, group in ipairs(groups) do
			order += 1
			usedTeams[group.key] = true
			local row = teamRows[group.key] or createTeamRow(group.key)
			row.frame.LayoutOrder = order
			row.frame.BackgroundColor3 = group.color
			row.nameLabel.Text = group.name
			setCells(row.cells, row.frame, #columns, true)
			for index in ipairs(columns) do
				local total = group.totals[index]
				row.cells[index].Text = if total then formatNumber(total) else ""
			end
			for _, player in ipairs(group.members) do
				place(player)
			end
		end
	end

	for key, row in pairs(teamRows) do
		if not usedTeams[key] then
			row.frame:Destroy()
			teamRows[key] = nil
		end
	end

	updateListSize()
end

local refreshQueued = false
queueRefresh = function()
	if refreshQueued or not alive then
		return
	end
	refreshQueued = true
	task.delay(0.05, function()
		refreshQueued = false
		if alive then
			refresh()
		end
	end)
end

listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updateListSize)
screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(queueRefresh)

closeMenu = function()
	local previous = openPlayer
	openPlayer = nil
	disconnectAll(menuConnections)
	if menuFrame then
		menuFrame:Destroy()
		menuFrame = nil
	end
	if previous then
		updateRowHighlight(previous)
	end
end

local function getMoveset(player)
	local value = player:GetAttribute(CONFIG.MovesetAttribute)
	if value == nil and player.Character then
		value = player.Character:GetAttribute(CONFIG.MovesetAttribute)
	end
	if value == nil or value == "" then
		return CONFIG.MovesetFallback
	end
	return tostring(value)
end

local function promptCore(name, player)
	local ok, err = pcall(function()
		StarterGui:SetCore(name, player)
	end)
	if not ok then
		warn("[CustomLeaderboard] " .. name .. " failed: " .. tostring(err))
		notify("Unavailable", "Roblox could not open that prompt.")
	end
end

local function clearHighlight(player)
	if highlights[player] then
		highlights[player]:Destroy()
		highlights[player] = nil
	end
end

local function applyHighlight(player)
	clearHighlight(player)
	local character = player.Character
	if not alive or not highlighted[player] or not character then
		return
	end
	highlights[player] = create("Highlight", {
		Name = "LeaderboardHighlight",
		Adornee = character,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
		FillColor = CONFIG.HighlightFillColor,
		FillTransparency = CONFIG.HighlightFillTransparency,
		OutlineColor = CONFIG.HighlightOutlineColor,
	}, character)
end

local function toggleHighlight(player)
	highlighted[player] = if highlighted[player] then nil else true
	applyHighlight(player)
	queueRefresh()
end

local function getMenuActions(player)
	local actions = {}
	local isLocal = player == localPlayer
	local isBlocked = blocked[player.UserId] == true

	if not isLocal and not isBlocked then
		if friends[player.UserId] then
			table.insert(actions, { "Unfriend", "Unfriend", function()
				promptCore("PromptUnfriend", player)
			end })
		else
			table.insert(actions, { "AddFriend", "Friend request", function()
				promptCore("PromptSendFriendRequest", player)
			end })
		end
	end

	table.insert(actions, { "Inspect", "Examine Avatar", function()
		local ok, err = pcall(function()
			GuiService:InspectPlayerFromUserId(player.UserId)
		end)
		if not ok then
			warn("[CustomLeaderboard] Examine Avatar failed: " .. tostring(err))
		end
	end })

	table.insert(actions, {
		"Highlight",
		if highlighted[player] then "Remove Highlight" else "Add Highlight",
		function()
			toggleHighlight(player)
		end,
	})

	if not isLocal then
		if isBlocked then
			table.insert(actions, { "Block", "Unblock", function()
				promptCore("PromptUnblockPlayer", player)
			end })
		else
			table.insert(actions, { "Block", "Block", function()
				promptCore("PromptBlockPlayer", player)
			end })
		end
		table.insert(actions, { "Report", "Report Abuse", function()
			notify("Report Abuse", "Press Esc, open the Report tab, then choose @" .. player.Name .. ".")
		end })
	end

	return actions
end

openMenu = function(player)
	closeMenu()
	local row = rows[player]
	if not row or not alive then
		return
	end
	openPlayer = player
	updateRowHighlight(player)

	local actions = getMenuActions(player)
	local buttonsTop = CONFIG.MenuHeaderHeight + (if SHOW_MOVESET then CONFIG.MenuRowHeight else 0)
	local height = buttonsTop + #actions * CONFIG.MenuRowHeight

	local menu = create("Frame", {
		Name = "PlayerMenu",
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(CONFIG.MenuWidth, height),
		BackgroundColor3 = COLORS.Background,
		BackgroundTransparency = 0.15,
		Active = true,
	}, screenGui)
	create("UICorner", { CornerRadius = UDim.new(0, 6) }, menu)
	menuFrame = menu

	local header = create("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, CONFIG.MenuHeaderHeight),
		BackgroundColor3 = COLORS.MenuHeader,
		BackgroundTransparency = 0.2,
	}, menu)
	create("UICorner", { CornerRadius = UDim.new(0, 6) }, header)
	divider(header)

	create("ImageLabel", {
		Name = "Avatar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 9, 1, 0),
		Size = UDim2.fromOffset(80, 80),
		BackgroundTransparency = 1,
		Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", player.UserId),
	}, header)

	label({
		Name = "DisplayName",
		Text = player.DisplayName .. (if player.HasVerifiedBadge then " " .. GLYPH_VERIFIED else ""),
		Font = FONT_BOLD,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(100, 11),
		Size = UDim2.new(1, -108, 0, 22),
	}, header)
	label({
		Name = "Username",
		Text = "@" .. player.Name,
		TextSize = 16,
		TextColor3 = COLORS.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(100, 34),
		Size = UDim2.new(1, -108, 0, 20),
	}, header)

	if SHOW_MOVESET then
		local movesetRow = create("Frame", {
			Name = "Moveset",
			Position = UDim2.fromOffset(0, CONFIG.MenuHeaderHeight),
			Size = UDim2.new(1, 0, 0, CONFIG.MenuRowHeight),
			BackgroundTransparency = 1,
		}, menu)
		divider(movesetRow)
		drawIcon("Moveset", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 9, 0.5, 0),
		}, movesetRow)
		label({
			Name = "Label",
			Text = "Moveset",
			Font = FONT_BOLD,
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(49, 0),
			Size = UDim2.new(0, 80, 1, 0),
		}, movesetRow)
		local movesetValue = label({
			Name = "Value",
			Text = getMoveset(player),
			TextSize = 17,
			TextColor3 = COLORS.SubText,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.fromOffset(133, 0),
			Size = UDim2.new(1, -147, 1, 0),
		}, movesetRow)

		local characterConnection = nil
		local function updateMoveset()
			movesetValue.Text = getMoveset(player)
		end
		local function watchCharacter(character)
			if characterConnection then
				characterConnection:Disconnect()
				characterConnection = nil
			end
			if character then
				characterConnection = character:GetAttributeChangedSignal(CONFIG.MovesetAttribute):Connect(updateMoveset)
				table.insert(menuConnections, characterConnection)
			end
			updateMoveset()
		end
		table.insert(
			menuConnections,
			player:GetAttributeChangedSignal(CONFIG.MovesetAttribute):Connect(updateMoveset)
		)
		table.insert(menuConnections, player.CharacterAdded:Connect(watchCharacter))
		watchCharacter(player.Character)
	end

	for index, action in ipairs(actions) do
		local kind, text, callback = action[1], action[2], action[3]
		local button = create("TextButton", {
			Name = text,
			Text = "",
			AutoButtonColor = false,
			Position = UDim2.fromOffset(0, buttonsTop + (index - 1) * CONFIG.MenuRowHeight),
			Size = UDim2.new(1, 0, 0, CONFIG.MenuRowHeight),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 1,
		}, menu)
		if index < #actions then
			divider(button)
		end
		drawIcon(kind, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 9, 0.5, 0),
		}, button)
		label({
			Name = "Label",
			Text = text,
			Font = FONT_BOLD,
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(49, 0),
			Size = UDim2.new(1, -57, 1, 0),
		}, button)
		button.MouseEnter:Connect(function()
			button.BackgroundTransparency = 0.9
		end)
		button.MouseLeave:Connect(function()
			button.BackgroundTransparency = 1
		end)
		button.Activated:Connect(function()
			closeMenu()
			callback()
		end)
	end

	local function reposition()
		local origin = screenGui.AbsolutePosition
		local x = listFrame.AbsolutePosition.X - origin.X - 4
		local lowest = math.max(screenGui.AbsoluteSize.Y - height - 4, 20)
		local y = math.clamp(row.button.AbsolutePosition.Y - origin.Y, 20, lowest)
		menu.Position = UDim2.fromOffset(x, y)
	end
	reposition()
	table.insert(menuConnections, row.button:GetPropertyChangedSignal("AbsolutePosition"):Connect(reposition))
	table.insert(menuConnections, listFrame:GetPropertyChangedSignal("AbsolutePosition"):Connect(reposition))
end

local function watchStats(player)
	statConnections[player] = statConnections[player] or {}
	local connections = statConnections[player]
	disconnectAll(connections)

	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		local function watchValue(object)
			if object:IsA("ValueBase") then
				table.insert(connections, (object :: any).Changed:Connect(queueRefresh))
			end
		end
		for _, object in ipairs(leaderstats:GetDescendants()) do
			watchValue(object)
		end
		table.insert(connections, leaderstats.DescendantAdded:Connect(function(object)
			watchValue(object)
			queueRefresh()
		end))
		table.insert(connections, leaderstats.DescendantRemoving:Connect(queueRefresh))
	end
	queueRefresh()
end

local function checkFriend(player)
	if player == localPlayer then
		return
	end
	task.spawn(function()
		local ok, isFriend = pcall(function()
			return localPlayer:IsFriendsWith(player.UserId)
		end)
		if ok and alive and player.Parent then
			friends[player.UserId] = isFriend
			queueRefresh()
			if openPlayer == player then
				openMenu(player)
			end
		end
	end)
end

local function checkCreator(player)
	if game.CreatorType == Enum.CreatorType.User then
		creators[player.UserId] = player.UserId == game.CreatorId
		return
	end
	task.spawn(function()
		local ok, rank = pcall(function()
			return player:GetRankInGroup(game.CreatorId)
		end)
		if ok and alive and player.Parent then
			creators[player.UserId] = rank == 255
			queueRefresh()
		end
	end)
end

local function addPlayer(player)
	if playerConnections[player] or not alive then
		return
	end
	playerConnections[player] = {
		player.ChildAdded:Connect(function(child)
			if child.Name == "leaderstats" then
				watchStats(player)
			end
		end),
		player.ChildRemoved:Connect(function(child)
			if child.Name == "leaderstats" then
				watchStats(player)
			end
		end),
		player:GetPropertyChangedSignal("Team"):Connect(queueRefresh),
		player:GetPropertyChangedSignal("Neutral"):Connect(queueRefresh),
		player:GetPropertyChangedSignal("DisplayName"):Connect(queueRefresh),
		player:GetPropertyChangedSignal("HasRobloxSubscription"):Connect(queueRefresh),
		player.CharacterAdded:Connect(function()
			applyHighlight(player)
		end),
	}
	watchStats(player)
	checkFriend(player)
	checkCreator(player)
end

local function removePlayer(player)
	if openPlayer == player then
		closeMenu()
	end
	disconnectAll(playerConnections[player])
	disconnectAll(statConnections[player])
	playerConnections[player] = nil
	statConnections[player] = nil
	friends[player.UserId] = nil
	creators[player.UserId] = nil
	highlighted[player] = nil
	clearHighlight(player)
	if rows[player] then
		rows[player].button:Destroy()
		rows[player] = nil
	end
	queueRefresh()
end

track(Players.PlayerAdded:Connect(addPlayer))
track(Players.PlayerRemoving:Connect(removePlayer))
for _, player in ipairs(Players:GetPlayers()) do
	addPlayer(player)
end

local teamConnections = {}
local function watchTeam(team)
	if team:IsA("Team") and not teamConnections[team] then
		teamConnections[team] = track(team.Changed:Connect(queueRefresh))
	end
	queueRefresh()
end
track(Teams.ChildAdded:Connect(watchTeam))
track(Teams.ChildRemoved:Connect(function(team)
	if teamConnections[team] then
		teamConnections[team]:Disconnect()
		teamConnections[team] = nil
	end
	queueRefresh()
end))
for _, team in ipairs(Teams:GetTeams()) do
	watchTeam(team)
end

local function getCore(name)
	for _ = 1, 20 do
		if not alive then
			return nil
		end
		local ok, result = pcall(function()
			return StarterGui:GetCore(name)
		end)
		if ok then
			return result
		end
		task.wait(0.5)
	end
	return nil
end

local function onCoreEvent(name, callback)
	task.spawn(function()
		local event = getCore(name)
		if event and alive then
			track(event.Event:Connect(function(player)
				callback(player)
				queueRefresh()
				if openPlayer == player then
					openMenu(player)
				end
			end))
		end
	end)
end

onCoreEvent("PlayerFriendedEvent", function(player)
	friendVersion += 1
	friends[player.UserId] = true
end)
onCoreEvent("PlayerUnfriendedEvent", function(player)
	friendVersion += 1
	friends[player.UserId] = false
end)
onCoreEvent("PlayerBlockedEvent", function(player)
	blocked[player.UserId] = true
end)
onCoreEvent("PlayerUnblockedEvent", function(player)
	blocked[player.UserId] = nil
end)

task.spawn(function()
	local blockedIds = getCore("GetBlockedUserIds")
	if type(blockedIds) == "table" then
		for _, userId in ipairs(blockedIds) do
			blocked[userId] = true
		end
	end
end)

local function fetchFriendIds()
	local ids = {}
	local pages = Players:GetFriendsAsync(localPlayer.UserId)
	while true do
		for _, friend in ipairs(pages:GetCurrentPage()) do
			ids[friend.Id] = true
		end
		if pages.IsFinished then
			return ids
		end
		pages:AdvanceToNextPageAsync()
	end
end

local function refreshFriends()
	local versionBefore = friendVersion
	local ok, ids = pcall(fetchFriendIds)
	if not ok or not alive or versionBefore ~= friendVersion then
		return
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= localPlayer then
			local isFriend = ids[player.UserId] == true
			if (friends[player.UserId] == true) ~= isFriend then
				friends[player.UserId] = isFriend
				queueRefresh()
				if openPlayer == player then
					openMenu(player)
				end
			end
		end
	end
end

task.spawn(function()
	while alive do
		task.wait(CONFIG.FriendRefreshSeconds)
		if alive then
			refreshFriends()
		end
	end
end)

local function isInside(guiObject, position)
	local corner, size = guiObject.AbsolutePosition, guiObject.AbsoluteSize
	return position.X >= corner.X
		and position.X <= corner.X + size.X
		and position.Y >= corner.Y
		and position.Y <= corner.Y + size.Y
end

track(UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == CONFIG.ToggleKey then
		if not UserInputService:GetFocusedTextBox() then
			closeMenu()
			listFrame.Visible = not listFrame.Visible
		end
		return
	end

	local isPress = input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	if isPress and menuFrame then
		if not isInside(menuFrame, input.Position) and not isInside(listFrame, input.Position) then
			closeMenu()
		end
	end
end))

local function restoreDefaultList()
	for _ = 1, 20 do
		if playerGui:FindFirstChild(GUI_NAME) then
			return
		end
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, true)
		end)
		if ok then
			return
		end
		task.wait(0.25)
	end
	warn("[CustomLeaderboard] Could not restore the default leaderboard")
end

local function shutdown(restoreDefault)
	if not alive then
		return
	end
	alive = false

	closeMenu()
	disconnectAll(scriptConnections)
	for _, connection in pairs(promptConnections) do
		connection:Disconnect()
	end
	for _, connections in pairs(playerConnections) do
		disconnectAll(connections)
	end
	for _, connections in pairs(statConnections) do
		disconnectAll(connections)
	end
	for _, highlight in pairs(highlights) do
		highlight:Destroy()
	end
	table.clear(highlights)
	table.clear(highlighted)
	table.clear(promptConnections)
	table.clear(playerConnections)
	table.clear(statConnections)
	table.clear(teamConnections)
	table.clear(rows)
	table.clear(teamRows)
	screenGui:Destroy()

	if restoreDefault then
		task.spawn(restoreDefaultList)
	end
end

local killEvent = create("BindableEvent", { Name = KILL_NAME }, screenGui)
track(killEvent.Event:Connect(function()
	shutdown(false)
end))

local closeButton = create("TextButton", {
	Name = "Close",
	Text = "",
	AutoButtonColor = false,
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromScale(1, 0),
	Size = UDim2.fromOffset(CONFIG.CloseWidth, CONFIG.HeaderHeight),
	BackgroundColor3 = Color3.fromRGB(200, 50, 50),
	BackgroundTransparency = 1,
	ZIndex = 5,
}, listFrame)
create("UICorner", { CornerRadius = UDim.new(0, 6) }, closeButton)
drawIcon("Close", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
}, closeButton)
closeButton.MouseEnter:Connect(function()
	closeButton.BackgroundTransparency = 0.2
end)
closeButton.MouseLeave:Connect(function()
	closeButton.BackgroundTransparency = 1
end)
closeButton.Activated:Connect(function()
	shutdown(true)
end)

queueRefresh()
