-- NEON HUB 3.6 — PREMIUM GLASS UI (with Waypoints Run, Teleport & Share)
-- Run the complete file once in your executor.

print("[NeonHub] 3.6 starting")

local Players = game:GetService("Players")

--[[ Webhooks (optional) ------------------------------------------------------
The loader passes a config table as the global NEONHUB_CONFIG:
    { webhook = "https://discord.com/api/webhooks/...",
      counter = { namespace = "neonhub-something" } }
Leave it unset and the hub runs exactly as before, with no network calls.
--]]

local nhConfig = (type(NEONHUB_CONFIG) == "table") and NEONHUB_CONFIG or nil
nhWebhook = (nhConfig and type(nhConfig.webhook) == "string" and nhConfig.webhook ~= "") and nhConfig.webhook or nil
local nhCounterNamespace = (nhConfig and type(nhConfig.counter) == "table" and type(nhConfig.counter.namespace) == "string" and nhConfig.counter.namespace ~= "") and nhConfig.counter.namespace or nil
local nhErrorSent = false

-- Which fields the launch message shows. Toggled from Settings and remembered
-- in the same file as the webhook link.
nhFields = {
	player = true,
	userId = true,
	game = true,
	server = true,
	executor = true,
	platform = true,
	time = true,
	counter = true,
}
local nhFieldKeys = { "player", "userId", "game", "server", "executor", "platform", "time", "counter" }
if nhConfig and type(nhConfig.fields) == "table" then
	for _, key in ipairs(nhFieldKeys) do
		if type(nhConfig.fields[key]) == "boolean" then
			nhFields[key] = nhConfig.fields[key]
		end
	end
end

local function nhTrim(text)
	text = string.gsub(text, "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	return text
end

local function nhFieldsLine()
	local enabled = {}
	for _, key in ipairs(nhFieldKeys) do
		if nhFields[key] then
			enabled[#enabled + 1] = key
		end
	end
	return table.concat(enabled, ",")
end

-- The Settings page can change the webhook and the field set at runtime. The
-- state is remembered when the executor supports writefile/readfile; otherwise
-- it simply lasts for the current session.
local function nhPersist()
	if type(writefile) ~= "function" then
		return
	end
	pcall(writefile, "neonhub_webhook.txt", (nhWebhook or "") .. "\nfields=" .. nhFieldsLine())
end

local function nhSaveWebhook(url)
	nhWebhook = (type(url) == "string" and url ~= "") and url or nil
	nhPersist()
end

local function nhLoadSavedWebhook()
	if type(readfile) ~= "function" or type(isfile) ~= "function" then
		return
	end
	local okFile, exists = pcall(isfile, "neonhub_webhook.txt")
	if not okFile or not exists then
		return
	end
	local okRead, content = pcall(readfile, "neonhub_webhook.txt")
	if not okRead or type(content) ~= "string" then
		return
	end
	for line in string.gmatch(content, "[^\r\n]+") do
		line = nhTrim(line)
		if string.sub(line, 1, 7) == "fields=" then
			for _, key in ipairs(nhFieldKeys) do
				nhFields[key] = false
			end
			for key in string.gmatch(string.sub(line, 8), "[^,]+") do
				key = nhTrim(key)
				if nhFields[key] ~= nil then
					nhFields[key] = true
				end
			end
		elseif line ~= "" and not nhWebhook then
			nhWebhook = line
		end
	end
end

local function nhPost(payload)
	if not nhWebhook then
		return false, "no webhook"
	end
	local okJson, body = pcall(function()
		return game:GetService("HttpService"):JSONEncode(payload)
	end)
	if not okJson or type(body) ~= "string" then
		return false, "json failed"
	end
	local headers = { ["Content-Type"] = "application/json" }
	local send = nil
	if type(request) == "function" then
		send = function()
			return request({ Url = nhWebhook, Method = "POST", Headers = headers, Body = body })
		end
	elseif type(http_request) == "function" then
		send = function()
			return http_request({ Url = nhWebhook, Method = "POST", Headers = headers, Body = body })
		end
	elseif type(syn) == "table" and type(syn.request) == "function" then
		send = function()
			return syn.request({ Url = nhWebhook, Method = "POST", Headers = headers, Body = body })
		end
	elseif type(http) == "table" and type(http.post) == "function" then
		send = function()
			return http.post(nhWebhook, body, headers)
		end
	end
	if not send then
		return false, "executor has no POST"
	end
	local okSend = pcall(send)
	return okSend, okSend and "sent" or "request failed"
end

local function nhLaunchData()
	local data = {
		who = "unknown",
		uid = "unknown",
		place = tostring(game.PlaceId),
		server = tostring(game.JobId),
		executor = "unknown",
		platform = "PC",
		time = os.date("!%Y-%m-%d %H:%M:%S"),
	}
	local localPlayer = Players.LocalPlayer
	if localPlayer then
		data.who = localPlayer.Name
		data.uid = tostring(localPlayer.UserId)
	end
	if data.server == "" then
		data.server = "studio"
	end
	if type(identifyexecutor) == "function" then
		local okExec, name = pcall(identifyexecutor)
		if okExec and type(name) == "string" then
			data.executor = name
		end
	end
	local uis = game:GetService("UserInputService")
	if uis.TouchEnabled and not uis.KeyboardEnabled then
		data.platform = "Mobile"
	end
	return data
end

local function nhBuildFields(data, count)
	local fields = {}
	local function add(name, value, inline)
		fields[#fields + 1] = {
			name = name,
			value = string.sub(tostring(value), 1, 200),
			inline = inline ~= false,
		}
	end
	if nhFields.player then add("Player", data.who) end
	if nhFields.userId then add("User ID", data.uid) end
	if nhFields.game then add("Game", data.place) end
	if nhFields.server then add("Server", data.server, false) end
	if nhFields.executor then add("Executor", data.executor) end
	if nhFields.platform then add("Platform", data.platform) end
	if nhFields.time then add("Time (UTC)", data.time) end
	if nhFields.counter and count then add("Launch", "#" .. count) end
	return fields
end

local function nhLogLaunch()
	if not nhWebhook then
		return
	end
	task.spawn(function()
		local count = nil
		if nhCounterNamespace then
			local okHit, response = pcall(function()
				return game:HttpGet("https://abacus.jasoncameron.dev/hit/" .. nhCounterNamespace .. "/launch")
			end)
			if okHit and type(response) == "string" then
				count = tonumber(string.match(response, "\"value\"%s*:%s*(%d+)"))
			end
		end
		local fields = nhBuildFields(nhLaunchData(), count)
		nhPost({
			username = "NEON HUB",
			embeds = { {
				title = (nhFields.counter and count) and ("Launch #" .. count) or "Launch",
				color = 6708607,
				fields = (#fields > 0) and fields or nil,
				footer = { text = "NEON HUB 3.6" },
			} },
		})
	end)
end

local function nhSendTest()
	if not nhWebhook then
		return false, "no webhook"
	end
	local fields = nhBuildFields(nhLaunchData(), nil)
	return nhPost({
		username = "NEON HUB",
		embeds = { {
			title = "Test message",
			description = "If you see this, the webhook works. The fields below match a real launch.",
			color = 6708607,
			fields = (#fields > 0) and fields or nil,
			footer = { text = "NEON HUB 3.6" },
		} },
	})
end

local function nhLogError(message)
	if nhErrorSent or not nhWebhook then
		return
	end
	nhErrorSent = true
	task.spawn(function()
		nhPost({
			username = "NEON HUB",
			embeds = { {
				title = "Script error",
				color = 15548997,
				description = "```\n" .. string.sub(tostring(message), 1, 1800) .. "\n```",
				footer = { text = "NEON HUB 3.6" },
			} },
		})
	end)
end

local __nhOk, __nhErr = xpcall(function()
nhLoadSavedWebhook()
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
if not player then
    repeat task.wait(0.1) until Players.LocalPlayer
    player = Players.LocalPlayer
end
local playerGui = player:FindFirstChild("PlayerGui") or player:WaitForChild("PlayerGui", 15)
if not playerGui then
    warn("[NeonHub] PlayerGui not found")
    return
end

-- Prefer the executor's protected GUI layer (gethui) when available, so game UI
-- can never cover or delete the hub. Falls back to PlayerGui.
local guiParent = playerGui
if gethui then
    local okHui, hui = pcall(gethui)
    if okHui and typeof(hui) == "Instance" then
        guiParent = hui
    end
end

local old = guiParent:FindFirstChild("NeonHubPremium")
if old then old:Destroy() end

local connections = {}
local function connect(signal, callback)
    local c = signal:Connect(callback)
    table.insert(connections, c)
    return c
end

local function cleanupConnections()
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(connections)
end

local function tween(obj, duration, props, style, direction)
    local info = TweenInfo.new(duration or 0.2, style or Enum.EasingStyle.Quart, direction or Enum.EasingDirection.Out)
    local t = TweenService:Create(obj, info, props)
    t:Play()
    return t
end

local gui = Instance.new("ScreenGui")
gui.Name = "NeonHubPremium"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 1000000
gui.Parent = guiParent

local scale = Instance.new("UIScale")
scale.Parent = gui

local function updateScale()
    local camera = workspace.CurrentCamera
    if not camera then return end
    local v = camera.ViewportSize
    scale.Scale = math.clamp(math.min(v.X / 1100, v.Y / 720), 0.68, 1)
end
updateScale()
if workspace.CurrentCamera then
    connect(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), updateScale)
end

local palette = {
    bg = Color3.fromRGB(9, 10, 20),
    panel = Color3.fromRGB(17, 19, 35),
    panel2 = Color3.fromRGB(23, 25, 45),
    panel3 = Color3.fromRGB(30, 32, 57),
    purple = Color3.fromRGB(151, 92, 255),
    purple2 = Color3.fromRGB(100, 74, 230),
    cyan = Color3.fromRGB(68, 220, 245),
    pink = Color3.fromRGB(255, 91, 190),
    text = Color3.fromRGB(242, 242, 255),
    muted = Color3.fromRGB(143, 149, 179),
    green = Color3.fromRGB(88, 232, 173),
    orange = Color3.fromRGB(255, 184, 102),
    red = Color3.fromRGB(245, 88, 110)
}

local function corner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 12)
    c.Parent = parent
    return c
end

local function stroke(parent, color, transparency, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color or palette.purple
    s.Transparency = transparency == nil and 0.45 or transparency
    s.Thickness = thickness or 1
    s.Parent = parent
    return s
end

local function gradient(parent, colors, rotation)
    local g = Instance.new("UIGradient")
    local keypoints = {}
    local count = #colors
    for i, color in ipairs(colors) do
        local time = (i - 1) / math.max(count - 1, 1)
        keypoints[#keypoints + 1] = ColorSequenceKeypoint.new(time, color)
    end
    g.Color = ColorSequence.new(keypoints)
    g.Rotation = rotation or 0
    g.Parent = parent
    return g
end

local function label(parent, text, size, color, font, xalign)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency = 1
    l.Text = text
    l.TextSize = size or 13
    l.TextColor3 = color or palette.text
    l.Font = font or Enum.Font.Gotham
    l.TextXAlignment = xalign or Enum.TextXAlignment.Left
    l.TextYAlignment = Enum.TextYAlignment.Center
    l.Parent = parent
    return l
end

local function button(parent, text, size, position, primary)
    local b = Instance.new("TextButton")
    b.Size = size
    b.Position = position
    b.BackgroundColor3 = primary and palette.purple2 or palette.panel3
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Text = text
    b.TextColor3 = palette.text
    b.TextSize = 12
    b.Font = Enum.Font.GothamSemibold
    b.Parent = parent
    corner(b, 10)
    local s = stroke(b, primary and palette.cyan or Color3.fromRGB(94, 99, 145), 0.58, 1)
    -- No UIGradient here: on a TextButton it also tints the label, making white text unreadable.
    connect(b.MouseEnter, function()
        tween(b, 0.16, {BackgroundColor3 = primary and palette.purple or Color3.fromRGB(47, 49, 82)})
        tween(s, 0.16, {Transparency = 0.15})
    end)
    connect(b.MouseLeave, function()
        tween(b, 0.16, {BackgroundColor3 = primary and palette.purple2 or palette.panel3})
        tween(s, 0.16, {Transparency = 0.58})
    end)
    return b
end

-- Outer shell and ambient background
local shell = Instance.new("Frame")
shell.Name = "Window"
shell.Size = UDim2.fromOffset(900, 570)
shell.Position = UDim2.new(0.5, -450, 0.5, -285)
shell.BackgroundColor3 = palette.bg
shell.BorderSizePixel = 0
shell.Parent = gui
corner(shell, 22)
stroke(shell, Color3.fromRGB(154, 111, 255), 0.12, 1.5)
shellScale = Instance.new("UIScale")
shellScale.Scale = 0.94
shellScale.Parent = shell
tween(shellScale, 0.28, {Scale = 1})

shellGradient = gradient(shell, {
    Color3.fromRGB(18, 16, 37),
    Color3.fromRGB(9, 15, 29),
    Color3.fromRGB(15, 10, 29)
}, 35)

glowTop = Instance.new("Frame")
glowTop.Size = UDim2.new(1, -6, 0, 3)
glowTop.Position = UDim2.fromOffset(3, 1)
glowTop.BackgroundColor3 = palette.cyan
glowTop.BorderSizePixel = 0
glowTop.Parent = shell
gradient(glowTop, {palette.cyan, palette.purple, palette.pink}, 0)
corner(glowTop, 4)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, -28, 0, 66)
header.Position = UDim2.fromOffset(14, 12)
header.BackgroundColor3 = Color3.fromRGB(19, 20, 39)
header.BackgroundTransparency = 0.05
header.BorderSizePixel = 0
header.Parent = shell
corner(header, 15)
stroke(header, Color3.fromRGB(99, 102, 160), 0.72, 1)

logo = Instance.new("Frame")
logo.Size = UDim2.fromOffset(42, 42)
logo.Position = UDim2.fromOffset(14, 12)
logo.BackgroundColor3 = palette.purple2
logo.BorderSizePixel = 0
logo.Parent = header
corner(logo, 12)
gradient(logo, {palette.cyan, palette.purple, palette.pink}, 45)
logoText = label(logo, "N", 24, Color3.new(1,1,1), Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
logoText.Size = UDim2.fromScale(1,1)

local title = label(header, "NEON HUB", 19, palette.text, Enum.Font.GothamBlack)
title.Position = UDim2.fromOffset(68, 10)
title.Size = UDim2.fromOffset(210, 25)
local subtitle = label(header, "PREMIUM CLIENT VISUALS  •  v3.6", 9, palette.muted, Enum.Font.GothamMedium)
subtitle.Position = UDim2.fromOffset(69, 35)
subtitle.Size = UDim2.fromOffset(260, 16)

local fpsLabel = label(header, "-- FPS", 9, palette.muted, Enum.Font.GothamMedium, Enum.TextXAlignment.Right)
fpsLabel.Position = UDim2.new(1, -252, 0, 20)
fpsLabel.Size = UDim2.fromOffset(64, 22)

statusDot = Instance.new("Frame")
statusDot.Size = UDim2.fromOffset(7,7)
statusDot.Position = UDim2.new(1, -178, 0, 29)
statusDot.BackgroundColor3 = palette.green
statusDot.BorderSizePixel = 0
statusDot.Parent = header
corner(statusDot, 10)
local online = label(header, "ONLINE", 10, palette.green, Enum.Font.GothamBold)
online.Position = UDim2.new(1, -168, 0, 21)
online.Size = UDim2.fromOffset(56, 22)

local minimize = button(header, "—", UDim2.fromOffset(36, 36), UDim2.new(1, -54, 0, 14), false)
minimize.TextSize = 20
local close = button(header, "×", UDim2.fromOffset(36, 36), UDim2.new(1, -98, 0, 14), false)
close.TextSize = 20

-- Main layout
sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 190, 1, -124)
sidebar.Position = UDim2.fromOffset(14, 88)
sidebar.BackgroundColor3 = Color3.fromRGB(15, 17, 32)
sidebar.BorderSizePixel = 0
sidebar.Parent = shell
corner(sidebar, 15)
stroke(sidebar, Color3.fromRGB(85, 91, 145), 0.78, 1)

sideCaption = label(sidebar, "WORKSPACE", 9, palette.muted, Enum.Font.GothamBold)
sideCaption.Position = UDim2.fromOffset(17, 17)
sideCaption.Size = UDim2.new(1, -30, 0, 18)

navHolder = Instance.new("Frame")
navHolder.BackgroundTransparency = 1
navHolder.Position = UDim2.fromOffset(9, 44)
navHolder.Size = UDim2.new(1, -18, 0, 260)
navHolder.Parent = sidebar
navLayout = Instance.new("UIListLayout")
navLayout.Padding = UDim.new(0, 7)
navLayout.SortOrder = Enum.SortOrder.LayoutOrder
navLayout.Parent = navHolder

sideBottom = Instance.new("Frame")
sideBottom.Size = UDim2.new(1, -22, 0, 112)
sideBottom.Position = UDim2.new(0, 11, 1, -124)
sideBottom.BackgroundColor3 = Color3.fromRGB(25, 26, 47)
sideBottom.BorderSizePixel = 0
sideBottom.Parent = sidebar
corner(sideBottom, 12)
stroke(sideBottom, Color3.fromRGB(100, 105, 165), 0.72, 1)
sideLine = Instance.new("Frame")
sideLine.Size = UDim2.new(1, -20, 0, 2)
sideLine.Position = UDim2.fromOffset(10, 0)
sideLine.BackgroundColor3 = palette.purple
sideLine.BorderSizePixel = 0
sideLine.Parent = sideBottom
gradient(sideLine, {palette.cyan, palette.purple, palette.pink}, 0)

avatarFrame = Instance.new("Frame")
avatarFrame.Size = UDim2.fromOffset(54, 54)
avatarFrame.Position = UDim2.fromOffset(12, 28)
avatarFrame.BackgroundColor3 = Color3.fromRGB(44, 37, 83)
avatarFrame.BorderSizePixel = 0
avatarFrame.Parent = sideBottom
corner(avatarFrame, 13)
stroke(avatarFrame, palette.cyan, 0.25, 1.2)
avatarImage = Instance.new("ImageLabel")
avatarImage.Name = "PlayerAvatar"
avatarImage.BackgroundTransparency = 1
avatarImage.Size = UDim2.new(1, -4, 1, -4)
avatarImage.Position = UDim2.fromOffset(2, 2)
avatarImage.ScaleType = Enum.ScaleType.Crop
avatarImage.Image = ""
avatarImage.Parent = avatarFrame
corner(avatarImage, 11)

sideUser = label(sideBottom, "PLAYER SESSION", 8, palette.muted, Enum.Font.GothamBold)
sideUser.Position = UDim2.fromOffset(76, 31)
sideUser.Size = UDim2.new(1, -86, 0, 14)
playerName = label(sideBottom, player.DisplayName, 12, palette.text, Enum.Font.GothamBold)
playerName.Position = UDim2.fromOffset(76, 47)
playerName.Size = UDim2.new(1, -86, 0, 20)
playerHandle = label(sideBottom, "@" .. player.Name, 9, palette.muted, Enum.Font.Gotham)
playerHandle.Position = UDim2.fromOffset(76, 68)
playerHandle.Size = UDim2.new(1, -86, 0, 16)

task.spawn(function()
    local ok, content = pcall(function()
local image, _ready = Players:GetUserThumbnailAsync(
player.UserId,
Enum.ThumbnailType.HeadShot,
Enum.ThumbnailSize.Size150x150
)
return image
end)
if ok and avatarImage and avatarImage.Parent then
avatarImage.Image = content
end
end)
pageArea = Instance.new("Frame")
pageArea.Position = UDim2.fromOffset(218, 88)
pageArea.Size = UDim2.new(1, -232, 1, -124)
pageArea.BackgroundColor3 = Color3.fromRGB(13, 15, 29)
pageArea.BorderSizePixel = 0
pageArea.Parent = shell
corner(pageArea, 16)
stroke(pageArea, Color3.fromRGB(83, 91, 145), 0.78, 1)
local pages = {}
local navButtons = {}
local activePage = "Dashboard"
local statusText
local function makePage(name)
local p = Instance.new("ScrollingFrame")
p.Name = name
p.BackgroundTransparency = 1
p.BorderSizePixel = 0
p.Size = UDim2.new(1, -24, 1, -24)
p.Position = UDim2.fromOffset(12, 12)
p.ScrollBarThickness = 3
p.ScrollBarImageColor3 = palette.purple
p.CanvasSize = UDim2.new(0,0,0,0)
p.Visible = false
p.Parent = pageArea
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 12)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = p
connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
p.CanvasSize = UDim2.new(0,0,0,layout.AbsoluteContentSize.Y + 12)
end)
pages[name] = p
return p
end
dashboard = makePage("Dashboard")
visuals = makePage("Visuals")
waypointsPage = makePage("Waypoints")
local settings = makePage("Settings")
local about = makePage("About")
local function navIconFactory(kind)
local holder = Instance.new("Frame")
holder.BackgroundTransparency = 1
holder.Size = UDim2.fromOffset(34, 42)
local parts = {}
local function addFill(size, pos, radius, rotation)
local f = Instance.new("Frame")
f.Size = size
f.Position = pos
f.BackgroundColor3 = palette.muted
f.BorderSizePixel = 0
f.Rotation = rotation or 0
f.Parent = holder
if radius then corner(f, radius) end
table.insert(parts, {obj = f, prop = "BackgroundColor3"})
return f
end
local function addRing(frame, thickness)
local s = Instance.new("UIStroke")
s.Color = palette.muted
s.Thickness = thickness or 1.5
s.Parent = frame
table.insert(parts, {obj = s, prop = "Color"})
end
if kind == "Dashboard" then
addFill(UDim2.fromOffset(6, 6), UDim2.fromOffset(10, 14), 2)
addFill(UDim2.fromOffset(6, 6), UDim2.fromOffset(19, 14), 2)
addFill(UDim2.fromOffset(6, 6), UDim2.fromOffset(10, 23), 2)
addFill(UDim2.fromOffset(6, 6), UDim2.fromOffset(19, 23), 2)
elseif kind == "Visuals" then
addFill(UDim2.fromOffset(11, 11), UDim2.fromOffset(11, 15), 2, 45)
addFill(UDim2.fromOffset(4, 4), UDim2.fromOffset(21, 12), 2)
addFill(UDim2.fromOffset(3, 3), UDim2.fromOffset(9, 25), 1)
elseif kind == "Waypoints" then
addFill(UDim2.fromOffset(2, 17), UDim2.fromOffset(11, 13), 1)
addFill(UDim2.fromOffset(10, 7), UDim2.fromOffset(13, 13), 2)
elseif kind == "Settings" then
for i = 1, 3 do
local y = 13 + (i - 1) * 7
addFill(UDim2.fromOffset(16, 2), UDim2.fromOffset(9, y), 1)
local knobX = ({17, 11, 19})[i]
addFill(UDim2.fromOffset(5, 5), UDim2.fromOffset(knobX, y - 2), 3)
end
elseif kind == "About" then
local ring = Instance.new("Frame")
ring.Size = UDim2.fromOffset(14, 14)
ring.Position = UDim2.fromOffset(10, 14)
ring.BackgroundTransparency = 1
ring.Parent = holder
corner(ring, 8)
addRing(ring, 1.5)
addFill(UDim2.fromOffset(2, 2), UDim2.fromOffset(16, 17), 1)
addFill(UDim2.fromOffset(2, 6), UDim2.fromOffset(16, 21), 1)
end
local function setColor(color)
for _, item in ipairs(parts) do
item.obj[item.prop] = color
end
end
return holder, setColor
end
local function makeNav(name)
local b = Instance.new("TextButton")
b.Size = UDim2.new(1, 0, 0, 42)
b.BackgroundColor3 = Color3.fromRGB(25, 27, 48)
b.BackgroundTransparency = 1
b.BorderSizePixel = 0
b.Text = ""
b.AutoButtonColor = false
b.Parent = navHolder
corner(b, 10)
local accent = Instance.new("Frame")
accent.Size = UDim2.new(0, 3, 1, -14)
accent.Position = UDim2.fromOffset(0, 7)
accent.BackgroundColor3 = palette.cyan
accent.BorderSizePixel = 0
accent.Visible = false
accent.Parent = b
corner(accent, 3)
local iconHolder, setIconColor = navIconFactory(name)
iconHolder.Parent = b
local txt = label(b, name, 12, palette.muted, Enum.Font.GothamSemibold)
txt.Position = UDim2.fromOffset(39, 0)
txt.Size = UDim2.new(1, -45, 1, 0)
navButtons[name] = {button=b, accent=accent, setIconColor=setIconColor, text=txt}
connect(b.MouseButton1Click, function()
for pageName, data in pairs(navButtons) do
local selected = pageName == name
data.accent.Visible = selected
data.text.TextColor3 = selected and palette.text or palette.muted
data.setIconColor(selected and palette.cyan or palette.muted)
tween(data.button, 0.18, {BackgroundTransparency = selected and 0 or 1, BackgroundColor3 = selected and Color3.fromRGB(51, 37, 91) or Color3.fromRGB(25,27,48)})
end
for pageName, page in pairs(pages) do page.Visible = pageName == name end
activePage = name
end)
connect(b.MouseEnter, function()
if activePage ~= name then
tween(b, 0.16, {BackgroundTransparency = 0.85, BackgroundColor3 = Color3.fromRGB(25, 27, 48)})
end
end)
connect(b.MouseLeave, function()
if activePage ~= name then
tween(b, 0.16, {BackgroundTransparency = 1})
end
end)
return b
end
makeNav("Dashboard")
makeNav("Visuals")
makeNav("Waypoints")
makeNav("Settings")
makeNav("About")
local function selectPage(name)
local data = navButtons[name]
if not data then return end
for pageName, item in pairs(navButtons) do
local selected = pageName == name
item.accent.Visible = selected
item.text.TextColor3 = selected and palette.text or palette.muted
item.setIconColor(selected and palette.cyan or palette.muted)
item.button.BackgroundTransparency = selected and 0 or 1
if selected then item.button.BackgroundColor3 = Color3.fromRGB(51,37,91) end
end
for pageName, page in pairs(pages) do page.Visible = pageName == name end
activePage = name
end
local function card(parent, height, color)
local f = Instance.new("Frame")
f.Size = UDim2.new(1, 0, 0, height)
f.BackgroundColor3 = color or palette.panel
f.BorderSizePixel = 0
f.Parent = parent
corner(f, 14)
stroke(f, Color3.fromRGB(94, 100, 153), 0.78, 1)
return f
end
local function sectionTitle(parent, text, desc)
local holder = Instance.new("Frame")
holder.BackgroundTransparency = 1
holder.Size = UDim2.new(1,0,0,46)
holder.Parent = parent
local t = label(holder, text, 19, palette.text, Enum.Font.GothamBold)
t.Size = UDim2.new(1,0,0,25)
local d = label(holder, desc or "", 10, palette.muted, Enum.Font.Gotham)
d.Position = UDim2.fromOffset(0,25)
d.Size = UDim2.new(1,0,0,17)
return holder
end
local function addStatus(text)
if statusText then statusText.Text = text end
end
-- Dashboard page
sectionTitle(dashboard, "Welcome back, " .. player.DisplayName, "Your visual workspace is ready. Customize your client experience.")
hero = card(dashboard, 130, Color3.fromRGB(27, 22, 54))
hero.ClipsDescendants = true
gradient(hero, {Color3.fromRGB(47, 30, 91), Color3.fromRGB(23, 48, 77), Color3.fromRGB(38, 21, 60)}, 10)
heroTag = label(hero, "NEON EXPERIENCE  /  03", 9, Color3.fromRGB(167, 224, 255), Enum.Font.GothamBold)
heroTag.Position = UDim2.fromOffset(18, 13)
heroTag.Size = UDim2.new(1,-36,0,18)
heroTitle = label(hero, "MAKE YOUR WORLD\nGLOW DIFFERENT.", 22, palette.text, Enum.Font.GothamBlack)
heroTitle.Position = UDim2.fromOffset(18, 35)
heroTitle.Size = UDim2.new(0.7,0,0,58)
heroTitle.TextYAlignment = Enum.TextYAlignment.Top
heroDesc = label(hero, "Personal client-side visuals & pathing. Lightweight, clean and easy to control.", 10, Color3.fromRGB(199, 197, 230))
heroDesc.Position = UDim2.fromOffset(19, 99)
heroDesc.Size = UDim2.new(0.8,0,0,17)
orb = Instance.new("Frame")
orb.Size = UDim2.fromOffset(100,100)
orb.Position = UDim2.new(1,-124,0.5,-50)
orb.BackgroundColor3 = palette.purple
orb.BackgroundTransparency = 0.12
orb.Parent = hero
corner(orb, 100)
gradient(orb, {palette.cyan, palette.purple, palette.pink}, 45)
orbStroke = stroke(orb, Color3.fromRGB(255,255,255), 0.6, 2)
orbInner = Instance.new("Frame")
orbInner.Size = UDim2.fromOffset(62,62)
orbInner.Position = UDim2.fromOffset(19,19)
orbInner.BackgroundColor3 = Color3.fromRGB(22,20,50)
orbInner.Parent = orb
corner(orbInner, 100)
stroke(orbInner, palette.cyan, 0.3, 1)
orbGlyph = label(orbInner, "N", 32, palette.text, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
orbGlyph.Size = UDim2.fromScale(1,1)
statRow = Instance.new("Frame")
statRow.Size = UDim2.new(1,0,0,86)
statRow.BackgroundTransparency = 1
statRow.Parent = dashboard
statLayout = Instance.new("UIGridLayout")
statLayout.CellPadding = UDim2.fromOffset(10,0)
statLayout.CellSize = UDim2.new(1/3,-8,1,0)
statLayout.Parent = statRow
local function statCard(parent, titleText, valueText, accentColor, tag)
local f = Instance.new("Frame")
f.BackgroundColor3 = palette.panel2
f.BorderSizePixel = 0
f.Parent = parent
corner(f, 12)
stroke(f, accentColor, 0.68, 1)
local ic = label(f, tag, 12, accentColor, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
ic.Position = UDim2.fromOffset(10,10)
ic.Size = UDim2.fromOffset(27,27)
local value = label(f, valueText, 18, palette.text, Enum.Font.GothamBold)
value.Position = UDim2.fromOffset(45,8)
value.Size = UDim2.new(1,-52,0,25)
local caption = label(f, titleText, 9, palette.muted, Enum.Font.GothamMedium)
caption.Position = UDim2.fromOffset(45,36)
caption.Size = UDim2.new(1,-52,0,18)
return {value = value, caption = caption}
end
statEffects = statCard(statRow, "ACTIVE EFFECTS", "0", palette.cyan, "FX")
statWaypoints = statCard(statRow, "WAYPOINTS", "0", palette.purple, "WP")
statSession = statCard(statRow, "SESSION", "00:00", palette.green, "UP")
sectionTitle(dashboard, "Quick controls", "Switch your favorite effects without leaving the dashboard.")
quick = card(dashboard, 104)
quickAura = button(quick, "TOGGLE AURA", UDim2.new(0.48,0,0,38), UDim2.fromOffset(12,15), true)
quickTrail = button(quick, "TOGGLE TRAIL", UDim2.new(0.48,0,0,38), UDim2.new(0.52,-2,0,15), false)
quickInfo = label(quick, "Aura and trail are rendered locally on your character.", 9, palette.muted)
quickInfo.Position = UDim2.fromOffset(14,62)
quickInfo.Size = UDim2.new(1,-28,0,18)
-- Visuals page
sectionTitle(visuals, "Visual laboratory", "Fine-tune your own client appearance.")
auraCard = card(visuals, 88)
auraName = label(auraCard, "PLAYER AURA", 13, palette.text, Enum.Font.GothamBold)
auraName.Position = UDim2.fromOffset(16,12)
auraName.Size = UDim2.new(0.65,0,0,20)
auraDesc = label(auraCard, "Soft neon outline around your character.", 9, palette.muted)
auraDesc.Position = UDim2.fromOffset(16,37)
auraDesc.Size = UDim2.new(0.65,0,0,17)
auraToggle = button(auraCard, "ENABLE", UDim2.fromOffset(104,34), UDim2.new(1,-120,0.5,-17), false)
trailCard = card(visuals, 88)
trailName = label(trailCard, "NEON TRAIL", 13, palette.text, Enum.Font.GothamBold)
trailName.Position = UDim2.fromOffset(16,12)
trailName.Size = UDim2.new(0.65,0,0,20)
trailDesc = label(trailCard, "Gradient trail that follows your movement.", 9, palette.muted)
trailDesc.Position = UDim2.fromOffset(16,37)
trailDesc.Size = UDim2.new(0.65,0,0,17)
trailToggle = button(trailCard, "ENABLE", UDim2.fromOffset(104,34), UDim2.new(1,-120,0.5,-17), false)
sectionTitle(visuals, "Atmosphere presets", "Local lighting only — choose a mood.")
presetRow = Instance.new("Frame")
presetRow.BackgroundTransparency = 1
presetRow.Size = UDim2.new(1,0,0,92)
presetRow.Parent = visuals
presetLayout = Instance.new("UIGridLayout")
presetLayout.CellPadding = UDim2.fromOffset(9,0)
presetLayout.CellSize = UDim2.new(1/3,-6,1,0)
presetLayout.Parent = presetRow
cyber = button(presetRow, "CYBER NIGHT", UDim2.fromScale(1,1), UDim2.fromScale(0,0), true)
cyber.TextWrapped = true
golden = button(presetRow, "GOLDEN HOUR", UDim2.fromScale(1,1), UDim2.fromScale(0,0), false)
golden.TextWrapped = true
soft = button(presetRow, "SOFT DAY", UDim2.fromScale(1,1), UDim2.fromScale(0,0), false)
soft.TextWrapped = true
restore = button(visuals, "RESTORE ORIGINAL LIGHTING", UDim2.new(1,0,0,40), UDim2.new(0,0,0,0), false)
sectionTitle(visuals, "Post-processing shaders", "Toggle local effects. Some effects may reduce FPS on weaker devices.")
shaderGrid = Instance.new("Frame")
shaderGrid.BackgroundTransparency = 1
shaderGrid.Size = UDim2.new(1,0,0,174)
shaderGrid.Parent = visuals
shaderLayout = Instance.new("UIGridLayout")
shaderLayout.CellPadding = UDim2.fromOffset(9,8)
shaderLayout.CellSize = UDim2.new(0.5,-5,0,52)
shaderLayout.Parent = shaderGrid
local function shaderCard(titleText, detailText)
local f = Instance.new("Frame")
f.BackgroundColor3 = palette.panel2
f.BorderSizePixel = 0
f.Parent = shaderGrid
corner(f, 11)
stroke(f, Color3.fromRGB(95, 101, 153), 0.72, 1)
local titleLabel = label(f, titleText, 10, palette.text, Enum.Font.GothamBold)
titleLabel.Position = UDim2.fromOffset(10,7)
titleLabel.Size = UDim2.new(1,-76,0,16)
local detailLabel = label(f, detailText, 8, palette.muted, Enum.Font.Gotham)
detailLabel.Position = UDim2.fromOffset(10,25)
detailLabel.Size = UDim2.new(1,-76,0,14)
local toggle = button(f, "OFF", UDim2.fromOffset(54,28), UDim2.new(1,-64,0.5,-14), false)
toggle.TextSize = 9
return toggle
end
bloomToggle = shaderCard("BLOOM", "Soft light glow")
raysToggle = shaderCard("SUN RAYS", "Light shafts")
colorToggle = shaderCard("COLOR GRADE", "Contrast & saturation")
depthToggle = shaderCard("DEPTH OF FIELD", "Cinematic focus")
blurToggle = shaderCard("SOFT BLUR", "Subtle background blur")
atmosphereToggle = shaderCard("ATMOSPHERE", "Light fog ambience")
-- Waypoints page
sectionTitle(waypointsPage, "Waypoints & Navigation", "Set coordinates on the map to run or teleport between them.")
wpControlCard = card(waypointsPage, 106)
addWpBtn = button(wpControlCard, "+  ADD CURRENT POINT", UDim2.new(0.48, 0, 0, 38), UDim2.fromOffset(12, 12), true)
clearWpBtn = button(wpControlCard, "×  CLEAR ALL POINTS", UDim2.new(0.48, 0, 0, 38), UDim2.new(0.52, -2, 0, 12), false)
runWpBtn = button(wpControlCard, "RUN ROUTE", UDim2.new(0.32, 0, 0, 38), UDim2.fromOffset(12, 58), false)
tpWpBtn = button(wpControlCard, "TELEPORT ROUTE", UDim2.new(0.36, 0, 0, 38), UDim2.new(0.34, 4, 0, 58), false)
loopWpBtn = button(wpControlCard, "LOOP: ON", UDim2.new(0.26, 0, 0, 38), UDim2.new(0.72, 2, 0, 58), false)
loopWpBtn.BackgroundColor3 = Color3.fromRGB(67, 49, 116)
wpShareCard = card(waypointsPage, 78)
exportWpBtn = button(wpShareCard, "EXPORT ROUTE", UDim2.new(0.48, 0, 0, 36), UDim2.fromOffset(12, 12), true)
importWpBtn = button(wpShareCard, "IMPORT ROUTE", UDim2.new(0.48, 0, 0, 36), UDim2.new(0.52, -2, 0, 12), false)
wpShareHint = label(wpShareCard, "Share all saved points as one code. Paste it on another account to load them.", 9, palette.muted)
wpShareHint.Position = UDim2.fromOffset(14, 50)
wpShareHint.Size = UDim2.new(1, -28, 0, 16)
wpListHeader = label(waypointsPage, "SAVED WAYPOINTS (0)", 10, palette.muted, Enum.Font.GothamBold)
wpListHeader.Size = UDim2.new(1, 0, 0, 20)
wpListContainer = Instance.new("Frame")
wpListContainer.BackgroundTransparency = 1
wpListContainer.Size = UDim2.new(1, 0, 0, 0)
wpListContainer.AutomaticSize = Enum.AutomaticSize.Y
wpListContainer.Parent = waypointsPage
wpListLayout = Instance.new("UIListLayout")
wpListLayout.Padding = UDim.new(0, 8)
wpListLayout.SortOrder = Enum.SortOrder.LayoutOrder
wpListLayout.Parent = wpListContainer
-- Settings page
sectionTitle(settings, "Preferences", "Small quality-of-life options for the interface.")
keyCard = card(settings, 72)
keyTitle = label(keyCard, "HIDE / SHOW WINDOW", 12, palette.text, Enum.Font.GothamBold)
keyTitle.Position = UDim2.fromOffset(15,10)
keyTitle.Size = UDim2.new(0.6,0,0,20)
keyDesc = label(keyCard, "Press RightShift at any time.", 9, palette.muted)
keyDesc.Position = UDim2.fromOffset(15,34)
keyDesc.Size = UDim2.new(0.6,0,0,17)
keyPill = label(keyCard, "RIGHT SHIFT", 9, palette.cyan, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
keyPill.Size = UDim2.fromOffset(100,28)
keyPill.Position = UDim2.new(1,-116,0.5,-14)
keyPill.BackgroundTransparency = 0
keyPill.BackgroundColor3 = Color3.fromRGB(28,39,62)
corner(keyPill, 8)
cleanCard = card(settings, 90)
cleanTitle = label(cleanCard, "RESET VISUALS & WAYPOINTS", 12, palette.text, Enum.Font.GothamBold)
cleanTitle.Position = UDim2.fromOffset(15,12)
cleanTitle.Size = UDim2.new(0.6,0,0,20)
cleanDesc = label(cleanCard, "Turn off aura/trail, clear waypoints and restore lighting.", 9, palette.muted)
cleanDesc.Position = UDim2.fromOffset(15,37)
cleanDesc.Size = UDim2.new(0.72,0,0,18)
resetBtn = button(cleanCard, "RESET", UDim2.fromOffset(90,34), UDim2.new(1,-106,0.5,-17), false)
hookCard = card(settings, 268)
hookTitle = label(hookCard, "DISCORD WEBHOOK", 12, palette.text, Enum.Font.GothamBold)
hookTitle.Position = UDim2.fromOffset(15, 10)
hookTitle.Size = UDim2.new(1, -30, 0, 20)
hookDesc = label(hookCard, "Log launches, errors and shared routes to a Discord channel.", 9, palette.muted)
hookDesc.Position = UDim2.fromOffset(15, 31)
hookDesc.Size = UDim2.new(1, -30, 0, 16)
hookBox = Instance.new("TextBox")
hookBox.Size = UDim2.new(1, -30, 0, 34)
hookBox.Position = UDim2.fromOffset(15, 52)
hookBox.BackgroundColor3 = palette.panel2
hookBox.BorderSizePixel = 0
hookBox.Text = nhWebhook or ""
hookBox.PlaceholderText = "https://discord.com/api/webhooks/..."
hookBox.PlaceholderColor3 = palette.muted
hookBox.TextColor3 = palette.text
hookBox.Font = Enum.Font.Gotham
hookBox.TextSize = 11
hookBox.TextXAlignment = Enum.TextXAlignment.Left
hookBox.ClearTextOnFocus = false
hookBox.Parent = hookCard
corner(hookBox, 8)
stroke(hookBox, Color3.fromRGB(94, 99, 145), 0.5, 1)
hookSave = button(hookCard, "SAVE", UDim2.fromOffset(110, 32), UDim2.fromOffset(15, 94), true)
hookTest = button(hookCard, "TEST", UDim2.fromOffset(110, 32), UDim2.fromOffset(133, 94), false)
hookStatus = label(hookCard, nhWebhook and "Webhooks are ON." or "Webhooks are OFF. Paste a link and press SAVE.", 9, nhWebhook and Color3.fromRGB(120, 220, 170) or palette.muted)
hookStatus.Position = UDim2.fromOffset(15, 131)
hookStatus.Size = UDim2.new(1, -30, 0, 16)
hookFieldsTitle = label(hookCard, "SHOW IN MESSAGE", 9, palette.muted, Enum.Font.GothamBold)
hookFieldsTitle.Position = UDim2.fromOffset(15, 154)
hookFieldsTitle.Size = UDim2.new(1, -30, 0, 16)
local function hookToggle(key, text, x, y)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(104, 28)
	b.Position = UDim2.fromOffset(x, y)
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Text = text
	b.TextSize = 9
	b.Font = Enum.Font.GothamBold
	b.Parent = hookCard
	corner(b, 8)
	local s = stroke(b, Color3.fromRGB(94, 99, 145), 0.5, 1)
	local function paint()
		if nhFields[key] then
			b.BackgroundColor3 = Color3.fromRGB(45, 38, 86)
			b.TextColor3 = palette.cyan
			s.Color = palette.cyan
			s.Transparency = 0.4
		else
			b.BackgroundColor3 = palette.panel2
			b.TextColor3 = palette.muted
			s.Color = Color3.fromRGB(94, 99, 145)
			s.Transparency = 0.7
		end
	end
	paint()
	connect(b.MouseButton1Click, function()
		nhFields[key] = not nhFields[key]
		paint()
		nhPersist()
		addStatus("Webhook fields updated")
	end)
end
hookToggle("player", "PLAYER", 15, 174)
hookToggle("userId", "USER ID", 125, 174)
hookToggle("game", "GAME", 235, 174)
hookToggle("server", "SERVER", 345, 174)
hookToggle("executor", "EXECUTOR", 15, 206)
hookToggle("platform", "PLATFORM", 125, 206)
hookToggle("time", "TIME (UTC)", 235, 206)
hookToggle("counter", "LAUNCH #", 345, 206)
hookHint = label(hookCard, "Click a field to include or drop it. TEST sends one message with the current set.", 9, palette.muted)
hookHint.Position = UDim2.fromOffset(15, 240)
hookHint.Size = UDim2.new(1, -30, 0, 16)
connect(hookSave.MouseButton1Click, function()
	local url = nhTrim(hookBox.Text)
	if url == "" then
		nhSaveWebhook(nil)
		hookBox.Text = ""
		hookStatus.Text = "Webhooks are OFF."
		hookStatus.TextColor3 = palette.muted
		addStatus("Webhook disabled")
		return
	end
	if not string.match(url, "^https?://") then
		hookStatus.Text = "A webhook link must start with https://"
		hookStatus.TextColor3 = palette.orange
		addStatus("Invalid webhook link")
		return
	end
	nhSaveWebhook(url)
	hookBox.Text = url
	hookStatus.Text = "Webhooks are ON."
	hookStatus.TextColor3 = Color3.fromRGB(120, 220, 170)
	addStatus("Webhook saved")
end)
connect(hookTest.MouseButton1Click, function()
	if not nhWebhook then
		hookStatus.Text = "Save a webhook link first."
		hookStatus.TextColor3 = palette.orange
		addStatus("No webhook to test")
		return
	end
	hookStatus.Text = "Sending test message..."
	hookStatus.TextColor3 = palette.muted
	task.spawn(function()
		local ok, reason = nhSendTest()
		hookStatus.Text = ok and "Test sent. Check the Discord channel." or ("Test failed: " .. tostring(reason))
		hookStatus.TextColor3 = ok and Color3.fromRGB(120, 220, 170) or palette.orange
		addStatus(ok and "Webhook test sent" or "Webhook test failed")
	end)
end)
-- About page
sectionTitle(about, "About Neon Hub", "A compact local visual interface.")
aboutCard = card(about, 150, Color3.fromRGB(24,22,47))
gradient(aboutCard, {Color3.fromRGB(35,25,68), Color3.fromRGB(18,37,57)}, 20)
aboutTitle = label(aboutCard, "NEON HUB 3.6", 22, palette.text, Enum.Font.GothamBlack)
aboutTitle.Position = UDim2.fromOffset(18,18)
aboutTitle.Size = UDim2.new(1,-36,0,30)
aboutBody = label(aboutCard, "Premium glass-inspired interface\nClient-side visual effects & local waypoint navigation\nBulk waypoint sharing across accounts", 11, Color3.fromRGB(190,195,220))
aboutBody.Position = UDim2.fromOffset(19,58)
aboutBody.Size = UDim2.new(1,-38,0,70)
aboutBody.TextYAlignment = Enum.TextYAlignment.Top
warning = card(about, 70)
warningText = label(warning, "This menu operates locally on your client character.", 10, palette.orange)
warningText.Position = UDim2.fromOffset(14,10)
warningText.Size = UDim2.new(1,-28,1,-20)
warningText.TextWrapped = true

aboutFeatures = card(about, 126)
aboutFeaturesTitle = label(aboutFeatures, "WHAT'S INSIDE", 10, palette.muted, Enum.Font.GothamBold)
aboutFeaturesTitle.Position = UDim2.fromOffset(16, 10)
aboutFeaturesTitle.Size = UDim2.new(1, -32, 0, 16)
aboutFeaturesBody = label(aboutFeatures, "•  Local aura and neon trail\n•  Six lighting and post-processing shaders\n•  Waypoint routes: run, teleport and share\n•  Interface preferences and hotkeys", 10, Color3.fromRGB(190,195,220))
aboutFeaturesBody.Position = UDim2.fromOffset(16, 30)
aboutFeaturesBody.Size = UDim2.new(1, -32, 1, -40)
aboutFeaturesBody.TextYAlignment = Enum.TextYAlignment.Top
aboutFeaturesBody.TextWrapped = true

hotkeyCard = card(about, 92)
hotkeyTitle = label(hotkeyCard, "HOTKEYS", 10, palette.muted, Enum.Font.GothamBold)
hotkeyTitle.Position = UDim2.fromOffset(16, 10)
hotkeyTitle.Size = UDim2.new(1, -32, 0, 16)
hotkeyBody = label(hotkeyCard, "RIGHT SHIFT   —   hide / show window\n×   —   close and restore original lighting", 10, Color3.fromRGB(190,195,220))
hotkeyBody.Position = UDim2.fromOffset(16, 30)
hotkeyBody.Size = UDim2.new(1, -32, 1, -40)
hotkeyBody.TextYAlignment = Enum.TextYAlignment.Top

buildLine = label(about, "BUILD 3.6   •   CLIENT-SIDE ONLY", 9, palette.muted, Enum.Font.GothamBold)
buildLine.Size = UDim2.new(1, 0, 0, 18)
-- Footer status line
footer = Instance.new("Frame")
footer.Size = UDim2.new(1,-28,0,22)
footer.Position = UDim2.new(0,14,1,-29)
footer.BackgroundTransparency = 1
footer.Parent = shell
footerDot = Instance.new("Frame")
footerDot.Size = UDim2.fromOffset(6,6)
footerDot.Position = UDim2.fromOffset(2,8)
footerDot.BackgroundColor3 = palette.green
footerDot.BorderSizePixel = 0
footerDot.Parent = footer
corner(footerDot, 8)
statusText = label(footer, "Ready  •  Local visual mode", 9, palette.muted, Enum.Font.GothamMedium)
statusText.Position = UDim2.fromOffset(14,0)
statusText.Size = UDim2.new(1,-20,1,0)
-- Confirmation dialog
confirmOverlay = Instance.new("Frame")
confirmOverlay.Name = "ConfirmOverlay"
confirmOverlay.Size = UDim2.fromScale(1, 1)
confirmOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
confirmOverlay.BackgroundTransparency = 0.5
confirmOverlay.BorderSizePixel = 0
confirmOverlay.Visible = false
confirmOverlay.ZIndex = 50
confirmOverlay.Parent = shell

confirmCard = Instance.new("Frame")
confirmCard.Size = UDim2.fromOffset(380, 180)
confirmCard.Position = UDim2.new(0.5, -190, 0.5, -90)
confirmCard.BackgroundColor3 = palette.panel
confirmCard.BorderSizePixel = 0
confirmCard.ZIndex = 51
confirmCard.Parent = confirmOverlay
corner(confirmCard, 16)
stroke(confirmCard, palette.purple, 0.28, 1.2)

confirmTitle = label(confirmCard, "ARE YOU SURE?", 15, palette.text, Enum.Font.GothamBold)
confirmTitle.Position = UDim2.fromOffset(20, 16)
confirmTitle.Size = UDim2.new(1, -40, 0, 24)
confirmTitle.ZIndex = 52

confirmMessage = label(confirmCard, "", 10, palette.muted, Enum.Font.Gotham)
confirmMessage.Position = UDim2.fromOffset(20, 48)
confirmMessage.Size = UDim2.new(1, -40, 0, 64)
confirmMessage.TextYAlignment = Enum.TextYAlignment.Top
confirmMessage.TextWrapped = true
confirmMessage.ZIndex = 52

confirmCancel = button(confirmCard, "CANCEL", UDim2.fromOffset(120, 34), UDim2.new(1, -272, 1, -54), false)
confirmCancel.ZIndex = 52
confirmOk = button(confirmCard, "CONFIRM", UDim2.fromOffset(120, 34), UDim2.new(1, -140, 1, -54), true)
confirmOk.ZIndex = 52

confirmAction = nil
local function hideConfirm()
confirmOverlay.Visible = false
confirmAction = nil
end
local function showConfirm(titleText, messageText, action)
confirmTitle.Text = titleText
confirmMessage.Text = messageText
confirmAction = action
confirmOverlay.Visible = true
end
connect(confirmCancel.MouseButton1Click, hideConfirm)
connect(confirmOk.MouseButton1Click, function()
local action = confirmAction
hideConfirm()
if action then action() end
end)
-- Waypoints Logic
waypoints = {} -- {pos = Vector3, marker = Part}
activeMode = nil -- nil | "run" | "tp"
loopWaypoints = true
navThread = nil
wpFolder = workspace:FindFirstChild("NeonHub_Waypoints")
if wpFolder then wpFolder:Destroy() end
wpFolder = Instance.new("Folder")
wpFolder.Name = "NeonHub_Waypoints"
wpFolder.Parent = workspace
local function teleportToPos(pos)
local char = player.Character
local root = char and char:FindFirstChild("HumanoidRootPart")
if root then
root.CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0))
return true
end
return false
end
local function createMarker(index, pos)
local part = Instance.new("Part")
part.Name = "Waypoint_" .. index
part.Size = Vector3.new(2.2, 0.3, 2.2)
part.Position = pos - Vector3.new(0, 2.8, 0)
part.Anchored = true
part.CanCollide = false
part.Material = Enum.Material.Neon
part.Color = palette.cyan
part.Transparency = 0.25
part.Shape = Enum.PartType.Cylinder
part.Orientation = Vector3.new(0, 0, 90)
part.Parent = wpFolder
local bb = Instance.new("BillboardGui")
bb.Size = UDim2.fromOffset(80, 30)
bb.StudsOffset = Vector3.new(0, 2.5, 0)
bb.AlwaysOnTop = true
bb.Parent = part
local txt = label(bb, "POINT #" .. index, 11, palette.text, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
txt.Size = UDim2.fromScale(1, 1)
txt.BackgroundColor3 = palette.bg
txt.BackgroundTransparency = 0.25
corner(txt, 6)
stroke(txt, palette.purple, 0.2, 1)
return part
end
local function stopWaypointNav()
activeMode = nil
if navThread then
pcall(function() task.cancel(navThread) end)
navThread = nil
end
runWpBtn.Text = "RUN ROUTE"
runWpBtn.BackgroundColor3 = palette.panel3
tpWpBtn.Text = "TELEPORT ROUTE"
tpWpBtn.BackgroundColor3 = palette.panel3
local char = player.Character
local hum = char and char:FindFirstChildOfClass("Humanoid")
local root = char and char:FindFirstChild("HumanoidRootPart")
if hum and root then
hum:MoveTo(root.Position)
end
end
local function refreshWaypointUI()
for _, child in ipairs(wpListContainer:GetChildren()) do
if child:IsA("Frame") then child:Destroy() end
end
wpListHeader.Text = "SAVED WAYPOINTS (" .. #waypoints .. ")"
for i, wp in ipairs(waypoints) do
if wp.marker then
wp.marker.Name = "Waypoint_" .. i
local bb = wp.marker:FindFirstChildOfClass("BillboardGui")
if bb and bb:FindFirstChildOfClass("TextLabel") then
bb:FindFirstChildOfClass("TextLabel").Text = "POINT #" .. i
end
end
local row = Instance.new("Frame")
row.Size = UDim2.new(1, 0, 0, 44)
row.BackgroundColor3 = palette.panel2
row.BorderSizePixel = 0
row.Parent = wpListContainer
corner(row, 10)
stroke(row, Color3.fromRGB(95, 101, 153), 0.75, 1)
local badge = label(row, "#" .. i, 11, palette.cyan, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
badge.Size = UDim2.fromOffset(36, 28)
badge.Position = UDim2.fromOffset(8, 8)
badge.BackgroundTransparency = 0
badge.BackgroundColor3 = Color3.fromRGB(32, 36, 66)
corner(badge, 7)
local coordsStr = string.format("X: %.1f   Y: %.1f   Z: %.1f", wp.pos.X, wp.pos.Y, wp.pos.Z)
local coordLbl = label(row, coordsStr, 11, palette.text, Enum.Font.GothamSemibold)
coordLbl.Position = UDim2.fromOffset(54, 0)
coordLbl.Size = UDim2.new(1, -155, 1, 0)
-- Instant single-point teleport button
local singleTpBtn = button(row, "TP", UDim2.fromOffset(42, 28), UDim2.new(1, -86, 0.5, -14), false)
singleTpBtn.TextColor3 = palette.cyan
singleTpBtn.TextSize = 11
connect(singleTpBtn.MouseButton1Click, function()
if teleportToPos(wp.pos) then
addStatus("Teleported to Point #" .. i)
else
addStatus("Character not found!")
end
end)
-- Delete waypoint button
local delBtn = button(row, "×", UDim2.fromOffset(30, 28), UDim2.new(1, -38, 0.5, -14), false)
delBtn.TextColor3 = palette.red
delBtn.TextSize = 16
connect(delBtn.MouseButton1Click, function()
if activeMode then stopWaypointNav() end
if wp.marker then wp.marker:Destroy() end
table.remove(waypoints, i)
refreshWaypointUI()
addStatus("Removed waypoint #" .. i)
end)
end
if #waypoints == 0 then
local empty = Instance.new("Frame")
empty.Size = UDim2.new(1, 0, 0, 78)
empty.BackgroundColor3 = palette.panel
empty.BorderSizePixel = 0
empty.Parent = wpListContainer
corner(empty, 10)
stroke(empty, Color3.fromRGB(78, 83, 128), 0.78, 1)
local emptyTitle = label(empty, "No saved points yet", 12, palette.text, Enum.Font.GothamSemibold, Enum.TextXAlignment.Center)
emptyTitle.Position = UDim2.fromOffset(12, 18)
emptyTitle.Size = UDim2.new(1, -24, 0, 20)
local emptyHint = label(empty, "Press  +  ADD CURRENT POINT  to save your position.", 9, palette.muted, Enum.Font.Gotham, Enum.TextXAlignment.Center)
emptyHint.Position = UDim2.fromOffset(12, 42)
emptyHint.Size = UDim2.new(1, -24, 0, 16)
end
end
refreshWaypointUI()
local function clearAllWaypoints()
stopWaypointNav()
for _, wp in ipairs(waypoints) do
if wp.marker then wp.marker:Destroy() end
end
table.clear(waypoints)
refreshWaypointUI()
addStatus("All waypoints cleared")
end
startTime = os.time()
shareOverlay = Instance.new("Frame")
shareOverlay.Name = "ShareOverlay"
shareOverlay.Size = UDim2.fromScale(1, 1)
shareOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
shareOverlay.BackgroundTransparency = 0.55
shareOverlay.BorderSizePixel = 0
shareOverlay.Visible = false
shareOverlay.ZIndex = 60
shareOverlay.Parent = shell
shareCard = Instance.new("Frame")
shareCard.Size = UDim2.fromOffset(460, 250)
shareCard.Position = UDim2.new(0.5, -230, 0.5, -125)
shareCard.BackgroundColor3 = palette.panel
shareCard.BorderSizePixel = 0
shareCard.ZIndex = 61
shareCard.Parent = shareOverlay
corner(shareCard, 16)
stroke(shareCard, palette.purple, 0.28, 1.2)
shareTitle = label(shareCard, "SHARE WAYPOINTS", 15, palette.text, Enum.Font.GothamBold)
shareTitle.Position = UDim2.fromOffset(18, 14)
shareTitle.Size = UDim2.new(1, -36, 0, 24)
shareTitle.ZIndex = 62
shareHint = label(shareCard, "", 9, palette.muted, Enum.Font.Gotham)
shareHint.Position = UDim2.fromOffset(18, 38)
shareHint.Size = UDim2.new(1, -36, 0, 14)
shareHint.TextWrapped = true
shareHint.ZIndex = 62
shareBox = Instance.new("TextBox")
shareBox.Size = UDim2.new(1, -36, 0, 104)
shareBox.Position = UDim2.fromOffset(18, 58)
shareBox.BackgroundColor3 = palette.panel2
shareBox.BorderSizePixel = 0
shareBox.Text = ""
shareBox.PlaceholderText = "Paste a waypoint code here..."
shareBox.PlaceholderColor3 = palette.muted
shareBox.TextColor3 = palette.text
shareBox.Font = Enum.Font.Gotham
shareBox.TextSize = 11
shareBox.TextXAlignment = Enum.TextXAlignment.Left
shareBox.TextYAlignment = Enum.TextYAlignment.Top
shareBox.TextWrapped = true
shareBox.ClearTextOnFocus = false
shareBox.MultiLine = true
shareBox.ZIndex = 62
shareBox.Parent = shareCard
corner(shareBox, 10)
stroke(shareBox, Color3.fromRGB(94, 99, 145), 0.5, 1)
shareClose = button(shareCard, "CLOSE", UDim2.fromOffset(132, 36), UDim2.fromOffset(310, 198), false)
shareClose.ZIndex = 62
sharePrimary = button(shareCard, "COPY CODE", UDim2.fromOffset(132, 36), UDim2.fromOffset(164, 198), true)
sharePrimary.ZIndex = 62
shareSend = button(shareCard, "SEND", UDim2.fromOffset(132, 36), UDim2.fromOffset(18, 198), false)
shareSend.ZIndex = 62
shareSend.Visible = false
local function encodeWaypoints()
if #waypoints == 0 then return nil end
local chunks = {}
for _, wp in ipairs(waypoints) do
chunks[#chunks + 1] = string.format("%.2f,%.2f,%.2f", wp.pos.X, wp.pos.Y, wp.pos.Z)
end
return "NHW1|" .. table.concat(chunks, ";")
end
local function isValidCoord(n)
return type(n) == "number" and n == n and math.abs(n) <= 1000000
end
local function decodeWaypoints(text)
local coords = {}
local skipped = 0
if type(text) ~= "string" then return coords, skipped end
text = string.gsub(text, "%s+", "")
if string.sub(text, 1, 5) ~= "NHW1|" then return coords, skipped end
local body = string.sub(text, 6)
for part in string.gmatch(body, "([^;]+)") do
local nums = {}
for token in string.gmatch(part, "([^,]+)") do
nums[#nums + 1] = tonumber(token)
end
if #nums == 3 and isValidCoord(nums[1]) and isValidCoord(nums[2]) and isValidCoord(nums[3]) then
if #coords < 200 then
coords[#coords + 1] = Vector3.new(nums[1], nums[2], nums[3])
else
skipped += 1
end
else
skipped += 1
end
end
return coords, skipped
end
local function importWaypointCoords(coords)
local added, duplicates = 0, 0
for _, pos in ipairs(coords) do
local duplicate = false
for _, wp in ipairs(waypoints) do
if (wp.pos - pos).Magnitude <= 1 then
duplicate = true
break
end
end
if duplicate then
duplicates += 1
else
local idx = #waypoints + 1
local marker = createMarker(idx, pos)
table.insert(waypoints, {pos = pos, marker = marker})
added += 1
end
end
if added > 0 then refreshWaypointUI() end
return added, duplicates
end
shareMode = "export"
local function closeShare()
shareOverlay.Visible = false
end
local function openShare(mode)
if mode == "export" then
local code = encodeWaypoints()
if not code then
addStatus("No waypoints to share")
return
end
shareMode = "export"
shareTitle.Text = "EXPORT WAYPOINTS"
shareHint.Text = "Copy this code and send it. Import it on another account to load the same points."
shareBox.Text = code
sharePrimary.Text = "COPY CODE"
shareSend.Visible = nhWebhook ~= nil
else
shareMode = "import"
shareTitle.Text = "IMPORT WAYPOINTS"
shareHint.Text = "Paste a shared code below. Valid points are added, duplicates are skipped."
shareBox.Text = ""
sharePrimary.Text = "IMPORT CODE"
shareSend.Visible = false
end
shareOverlay.Visible = true
end
connect(shareClose.MouseButton1Click, closeShare)
connect(sharePrimary.MouseButton1Click, function()
if shareMode == "export" then
if shareBox.Text == "" then
addStatus("No waypoints to share")
return
end
local copied = false
if setclipboard then
copied = pcall(setclipboard, shareBox.Text)
end
if copied then
addStatus("Route code copied to clipboard")
else
addStatus("Select the code and press Ctrl+C to copy")
end
else
local coords, skipped = decodeWaypoints(shareBox.Text)
if #coords == 0 then
addStatus("No valid points found in this code")
return
end
local added, duplicates = importWaypointCoords(coords)
addStatus("Imported " .. added .. " waypoints" .. (duplicates > 0 and (" / duplicates " .. duplicates) or "") .. (skipped > 0 and (" / skipped " .. skipped) or ""))
closeShare()
end
end)
connect(shareSend.MouseButton1Click, function()
	if shareBox.Text == "" then
		addStatus("Nothing to send")
		return
	end
	local code = shareBox.Text
	local playerName = player.Name
	addStatus("Sending route to Discord...")
	task.spawn(function()
		local sent, reason = nhPost({
			username = "NEON HUB",
			content = "**Route shared by " .. playerName .. "**\n```\n" .. string.sub(code, 1, 1800) .. "\n```",
		})
		addStatus(sent and "Route sent to Discord" or ("Discord: " .. tostring(reason)))
	end)
end)
connect(exportWpBtn.MouseButton1Click, function() openShare("export") end)
connect(importWpBtn.MouseButton1Click, function() openShare("import") end)
connect(addWpBtn.MouseButton1Click, function()
local char = player.Character
local root = char and char:FindFirstChild("HumanoidRootPart")
if not root then
addStatus("Character not found!")
return
end
local pos = root.Position
local idx = #waypoints + 1
local marker = createMarker(idx, pos)
table.insert(waypoints, {pos = pos, marker = marker})
refreshWaypointUI()
addStatus("Added Waypoint #" .. idx)
end)
connect(clearWpBtn.MouseButton1Click, function()
showConfirm("CLEAR ALL WAYPOINTS?", "This removes every saved point and marker. This cannot be undone.", clearAllWaypoints)
end)
connect(loopWpBtn.MouseButton1Click, function()
loopWaypoints = not loopWaypoints
loopWpBtn.Text = loopWaypoints and "LOOP: ON" or "LOOP: OFF"
loopWpBtn.BackgroundColor3 = loopWaypoints and Color3.fromRGB(67, 49, 116) or palette.panel3
end)
local function startWaypointRun()
if #waypoints == 0 then
addStatus("Add at least 1 waypoint first!")
return
end
stopWaypointNav()
activeMode = "run"
runWpBtn.Text = "STOP RUN"
runWpBtn.BackgroundColor3 = Color3.fromRGB(165, 52, 78)
navThread = task.spawn(function()
local index = 1
while activeMode == "run" do
if #waypoints == 0 then break end
if index > #waypoints then
if loopWaypoints then
index = 1
else
break
end
end
local target = waypoints[index]
if not target then break end
addStatus("Running to Point #" .. index .. " / " .. #waypoints)
while activeMode == "run" do
local char = player.Character
local hum = char and char:FindFirstChildOfClass("Humanoid")
local root = char and char:FindFirstChild("HumanoidRootPart")
if not hum or not root or hum.Health <= 0 then
task.wait(0.2)
continue
end
local dist = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(target.pos.X, 0, target.pos.Z)).Magnitude
if dist <= 3.5 then
break
end
hum:MoveTo(target.pos)
task.wait(0.15)
end
index += 1
task.wait(0.05)
end
if activeMode == "run" then
stopWaypointNav()
addStatus("Finished running route")
end
end)
end
local function startWaypointTeleport()
if #waypoints == 0 then
addStatus("Add at least 1 waypoint first!")
return
end
stopWaypointNav()
activeMode = "tp"
tpWpBtn.Text = "STOP TP"
tpWpBtn.BackgroundColor3 = Color3.fromRGB(165, 52, 78)
navThread = task.spawn(function()
local index = 1
while activeMode == "tp" do
if #waypoints == 0 then break end
if index > #waypoints then
if loopWaypoints then
index = 1
else
break
end
end
local target = waypoints[index]
if not target then break end
if teleportToPos(target.pos) then
addStatus("Teleported to Point #" .. index .. " / " .. #waypoints)
end
index += 1
task.wait(0.8)
end
if activeMode == "tp" then
stopWaypointNav()
addStatus("Finished teleport route")
end
end)
end
connect(runWpBtn.MouseButton1Click, function()
if activeMode == "run" then
stopWaypointNav()
addStatus("Route run stopped")
else
startWaypointRun()
end
end)
connect(tpWpBtn.MouseButton1Click, function()
if activeMode == "tp" then
stopWaypointNav()
addStatus("Route teleport stopped")
else
startWaypointTeleport()
end
end)
-- Local effect logic
originalLighting = {
Brightness = Lighting.Brightness,
ClockTime = Lighting.ClockTime,
Ambient = Lighting.Ambient,
OutdoorAmbient = Lighting.OutdoorAmbient,
FogEnd = Lighting.FogEnd,
ExposureCompensation = Lighting.ExposureCompensation
}
auraOn, trailOn = false, false
effectObjects = {}
shaderEffects = {}
shaderButtons = {}
local function setShader(name, enabled, className, configure)
local current = shaderEffects[name]
if current then
pcall(function() current:Destroy() end)
shaderEffects[name] = nil
end
if enabled then
local effect = Instance.new(className)
effect.Name = "NeonHub_" .. name
configure(effect)
effect.Parent = Lighting
shaderEffects[name] = effect
end
local btn = shaderButtons[name]
if btn then
btn.Text = enabled and "ON" or "OFF"
btn.BackgroundColor3 = enabled and Color3.fromRGB(67,49,116) or palette.panel3
end
addStatus(name .. (enabled and " enabled" or " disabled"))
end
local function clearShaders()
for name, effect in pairs(shaderEffects) do
pcall(function() if effect and effect.Parent then effect:Destroy() end end)
shaderEffects[name] = nil
local btn = shaderButtons[name]
if btn then
btn.Text = "OFF"
btn.BackgroundColor3 = palette.panel3
end
end
end
local function toggleShader(name, buttonObject, className, configure)
shaderButtons[name] = buttonObject
connect(buttonObject.MouseButton1Click, function()
setShader(name, shaderEffects[name] == nil, className, configure)
end)
end
toggleShader("Bloom", bloomToggle, "BloomEffect", function(e)
e.Intensity = 0.35
e.Size = 28
e.Threshold = 1.1
end)
toggleShader("SunRays", raysToggle, "SunRaysEffect", function(e)
e.Intensity = 0.08
e.Spread = 0.75
end)
toggleShader("ColorGrade", colorToggle, "ColorCorrectionEffect", function(e)
e.Brightness = 0.02
e.Contrast = 0.12
e.Saturation = 0.18
e.TintColor = Color3.fromRGB(220, 220, 255)
end)
toggleShader("DepthOfField", depthToggle, "DepthOfFieldEffect", function(e)
e.FarIntensity = 0.12
e.FocusDistance = 35
e.InFocusRadius = 45
e.NearIntensity = 0.05
end)
toggleShader("SoftBlur", blurToggle, "BlurEffect", function(e)
e.Size = 2
end)
toggleShader("Atmosphere", atmosphereToggle, "Atmosphere", function(e)
e.Density = 0.18
e.Offset = 0.1
e.Color = Color3.fromRGB(175, 190, 225)
e.Decay = Color3.fromRGB(95, 100, 145)
e.Glare = 0.12
e.Haze = 1.2
end)
local function removeEffects()
for _, obj in ipairs(effectObjects) do
pcall(function() if obj and obj.Parent then obj:Destroy() end end)
end
table.clear(effectObjects)
end
local function applyEffects()
removeEffects()
local character = player.Character
local root = character and character:FindFirstChild("HumanoidRootPart")
if not character or not root then
addStatus("Waiting for character...")
return
end
if auraOn then
local h = Instance.new("Highlight")
h.Name = "NeonHub_LocalHighlight"
h.Adornee = character
h.FillColor = palette.purple
h.OutlineColor = palette.cyan
h.FillTransparency = 0.78
h.OutlineTransparency = 0.08
h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
h.Parent = character
table.insert(effectObjects, h)
end
if trailOn then
local a0 = Instance.new("Attachment")
a0.Position = Vector3.new(0,1.45,0)
a0.Parent = root
table.insert(effectObjects,a0)
local a1 = Instance.new("Attachment")
a1.Position = Vector3.new(0,-1.45,0)
a1.Parent = root
table.insert(effectObjects,a1)
local tr = Instance.new("Trail")
tr.Attachment0 = a0
tr.Attachment1 = a1
tr.Lifetime = 0.55
tr.LightEmission = 0.9
tr.FaceCamera = true
tr.Color = ColorSequence.new({
ColorSequenceKeypoint.new(0,palette.cyan),
ColorSequenceKeypoint.new(0.5,palette.purple),
ColorSequenceKeypoint.new(1,palette.pink)
})
tr.Transparency = NumberSequence.new({
NumberSequenceKeypoint.new(0,0.1),
NumberSequenceKeypoint.new(1,1)
})
tr.Parent = root
table.insert(effectObjects,tr)
end
addStatus("Visual effects refreshed")
end
local function syncToggle(btn, enabled, textOn, textOff)
btn.Text = enabled and textOn or textOff
btn.BackgroundColor3 = enabled and Color3.fromRGB(67,49,116) or palette.panel3
end
local function toggleAura()
auraOn = not auraOn
syncToggle(auraToggle,auraOn,"ENABLED","ENABLE")
syncToggle(quickAura,auraOn,"AURA: ON","TOGGLE AURA")
applyEffects()
end
local function toggleTrail()
trailOn = not trailOn
syncToggle(trailToggle,trailOn,"ENABLED","ENABLE")
syncToggle(quickTrail,trailOn,"TRAIL: ON","TOGGLE TRAIL")
applyEffects()
end
connect(auraToggle.MouseButton1Click,toggleAura)
connect(quickAura.MouseButton1Click,toggleAura)
connect(trailToggle.MouseButton1Click,toggleTrail)
connect(quickTrail.MouseButton1Click,toggleTrail)
local function applyPreset(kind)
if kind == "cyber" then
Lighting.Brightness = 2.1
Lighting.ClockTime = 0.1
Lighting.Ambient = Color3.fromRGB(83,65,150)
Lighting.OutdoorAmbient = Color3.fromRGB(36,49,96)
Lighting.FogEnd = 100000
addStatus("Atmosphere preset: Cyber Night")
elseif kind == "golden" then
Lighting.Brightness = 2.25
Lighting.ClockTime = 17.4
Lighting.Ambient = Color3.fromRGB(150,105,95)
Lighting.OutdoorAmbient = Color3.fromRGB(130,92,78)
Lighting.FogEnd = 100000
addStatus("Atmosphere preset: Golden Hour")
else
Lighting.Brightness = 2.5
Lighting.ClockTime = 13
Lighting.Ambient = Color3.fromRGB(150,158,174)
Lighting.OutdoorAmbient = Color3.fromRGB(130,145,164)
Lighting.FogEnd = 100000
addStatus("Atmosphere preset: Soft Day")
end
end
local function restoreLighting()
clearShaders()
for prop, value in pairs(originalLighting) do
pcall(function() Lighting[prop] = value end)
end
addStatus("Original lighting and shaders restored")
end
connect(cyber.MouseButton1Click,function() applyPreset("cyber") end)
connect(golden.MouseButton1Click,function() applyPreset("golden") end)
connect(soft.MouseButton1Click,function() applyPreset("soft") end)
connect(restore.MouseButton1Click,restoreLighting)
local function resetAll()
auraOn, trailOn = false, false
syncToggle(auraToggle,false,"ENABLED","ENABLE")
syncToggle(quickAura,false,"AURA: ON","TOGGLE AURA")
syncToggle(trailToggle,false,"ENABLED","ENABLE")
syncToggle(quickTrail,false,"TRAIL: ON","TOGGLE TRAIL")
removeEffects()
restoreLighting()
clearAllWaypoints()
addStatus("All local visuals and waypoints reset")
end
connect(resetBtn.MouseButton1Click, function()
showConfirm("RESET EVERYTHING?", "Turns off aura and trail, clears all waypoints and restores the original lighting.", resetAll)
end)
connect(player.CharacterAdded,function()
task.wait(1)
if auraOn or trailOn then applyEffects() end
end)
fpsAccum, fpsFrames = 0, 0
connect(RunService.RenderStepped, function(dt)
fpsAccum += dt
fpsFrames += 1
if fpsAccum < 0.5 then return end
local fps = math.floor(fpsFrames / fpsAccum + 0.5)
fpsAccum, fpsFrames = 0, 0
if fpsLabel and fpsLabel.Parent then
fpsLabel.Text = tostring(fps) .. " FPS"
end
local shaderCount = 0
for _ in pairs(shaderEffects) do shaderCount += 1 end
local activeEffects = shaderCount + (auraOn and 1 or 0) + (trailOn and 1 or 0)
if statEffects then statEffects.value.Text = string.format("%02d", activeEffects) end
if statWaypoints then statWaypoints.value.Text = string.format("%02d", #waypoints) end
if statSession then
local elapsed = math.max(0, math.floor(os.time() - startTime))
local hours = math.floor(elapsed / 3600)
local mins = math.floor(elapsed / 60) % 60
local secs = elapsed % 60
if hours > 0 then
statSession.value.Text = string.format("%d:%02d:%02d", hours, mins, secs)
else
statSession.value.Text = string.format("%02d:%02d", mins, secs)
end
end
end)
-- Window dragging
dragging = false
local dragInput, dragStart, startPos
connect(header.InputBegan,function(input)
if input.UserInputType == Enum.UserInputType.MouseButton1 then
dragging = true
dragStart = input.Position
startPos = shell.Position
end
end)
connect(UserInputService.InputChanged,function(input)
if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
local delta = input.Position - dragStart
shell.Position = UDim2.new(startPos.X.Scale,startPos.X.Offset+delta.X,startPos.Y.Scale,startPos.Y.Offset+delta.Y)
end
end)
connect(UserInputService.InputEnded,function(input)
if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)
local hidden = false
local function setHidden(value)
hidden = value
shell.Visible = not hidden
end
connect(minimize.MouseButton1Click,function() setHidden(true) end)
connect(UserInputService.InputBegan,function(input,processed)
if processed then return end
if input.KeyCode == Enum.KeyCode.RightShift then
setHidden(not hidden)
end
end)
destroyed = false
local function destroyHub()
if destroyed then return end
destroyed = true
resetAll()
if wpFolder then wpFolder:Destroy() end
cleanupConnections()
gui:Destroy()
end
connect(close.MouseButton1Click,destroyHub)
connect(gui.Destroying,function()
if not destroyed then
destroyed = true
resetAll()
if wpFolder then wpFolder:Destroy() end
cleanupConnections()
end
end)
selectPage("Dashboard")
addStatus("All systems ready  •  RightShift hides / shows")
print("[NeonHub] UI created")
nhLogLaunch()
end, function(e)
	local text = tostring(e)
	local okTrace, trace = pcall(function()
		return debug.traceback("", 2)
	end)
	if okTrace and type(trace) == "string" then
		text = text .. "\n" .. trace
	end
	nhLogError(text)
	return text
end)

if not __nhOk then
	warn("[NeonHub] " .. tostring(__nhErr))
end