-- NEON HUB - DIAGNOSTIC FOR TWO ACCOUNTS (temporary, nothing is installed)
-- Run this on TWO accounts at the same time.
-- It shows whether both clients share one executor workspace, whether PATCH
-- works and returns a body, and whether the avatar thumbnail API answers.
-- Only the TEST POST button sends anything to Discord, and only if a saved
-- webhook already exists in neonhub_webhook.txt.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local plr = Players.LocalPlayer

local function say(msg)
	print("[DIAG2] " .. tostring(msg))
end

-- Xeno and some other executors expose these as globals of the executor
-- environment but do NOT mirror them into _G, so _G[name] is a false negative.
-- Read the names directly instead.
local function yes(value)
	return value and "yes" or "no"
end

local function isFn(value)
	return type(value) == "function"
end

local function listFiles()
	if type(listfiles) ~= "function" then
		return nil
	end
	local ok, res = pcall(listfiles, "")
	if ok and type(res) == "table" then
		return res
	end
	ok, res = pcall(listfiles, ".")
	if ok and type(res) == "table" then
		return res
	end
	ok, res = pcall(listfiles)
	if ok and type(res) == "table" then
		return res
	end
	return nil
end

local function rawRequest(opts)
	if type(request) == "function" then
		return request(opts)
	end
	if type(http_request) == "function" then
		return http_request(opts)
	end
	if type(syn) == "table" and type(syn.request) == "function" then
		return syn.request(opts)
	end
	if opts.Method == "POST" and type(http) == "table" and type(http.post) == "function" then
		return http.post(opts.Url, opts.Body, opts.Headers)
	end
	return nil
end

local function statusOf(res)
	if type(res) ~= "table" then
		return "nil"
	end
	return tostring(res.StatusCode or res.Status or res.status or "?")
end

local function bodyOf(res)
	if type(res) ~= "table" then
		return nil
	end
	local body = res.Body or res.body or res.ResponseBody
	if type(body) ~= "string" then
		return nil
	end
	return body
end

local account = {
	name = (plr and plr.Name) or "unknown",
	userId = (plr and plr.UserId) or 0,
	time = os.time(),
}

local accountLine = account.name .. " (" .. tostring(account.userId) .. ")"

local executor = "unknown"
if type(identifyexecutor) == "function" then
	local ok, name = pcall(identifyexecutor)
	if ok and type(name) == "string" then
		executor = name
	end
end

-- Fixed lines: network checks are done once at start.
local fixedLines = {}
local function fixed(text)
	fixedLines[#fixedLines + 1] = tostring(text)
	say(text)
end

fixed("account: " .. accountLine)
fixed("executor: " .. executor)
fixed("time: " .. os.date("!%Y-%m-%d %H:%M:%S") .. " UTC")

local caps = {}
caps[#caps + 1] = "writefile=" .. yes(isFn(writefile))
caps[#caps + 1] = "readfile=" .. yes(isFn(readfile))
caps[#caps + 1] = "isfile=" .. yes(isFn(isfile))
caps[#caps + 1] = "listfiles=" .. yes(isFn(listfiles))
caps[#caps + 1] = "makefolder=" .. yes(isFn(makefolder))
caps[#caps + 1] = "delfile=" .. yes(isFn(delfile))
caps[#caps + 1] = "request=" .. yes(isFn(request))
caps[#caps + 1] = "http_request=" .. yes(isFn(http_request))
local synReq = type(syn) == "table" and isFn(syn.request)
local httpPost = type(http) == "table" and isFn(http.post)
fixed("api: " .. table.concat(caps, " ") .. " syn.request=" .. yes(synReq) .. " http.post=" .. yes(httpPost))

-- PATCH support.
do
	local canPatch = isFn(request) or isFn(http_request) or synReq
	if not canPatch then
		fixed("PATCH: no request-style function (only http.post?)")
	else
		local ok, res = pcall(function()
			return rawRequest({
				Url = "https://httpbin.org/anything",
				Method = "PATCH",
				Headers = { ["Content-Type"] = "application/json" },
				Body = '{"x":1}',
			})
		end)
		if not ok then
			fixed("PATCH: error: " .. tostring(res))
		else
			local body = bodyOf(res)
			local method = body and string.match(body, '"method"%s*:%s*"([^"]+)"') or nil
			fixed("PATCH: status=" .. statusOf(res) .. " body=" .. (body and ("yes/" .. #body) or "NO") .. " echoedMethod=" .. tostring(method))
		end
	end
end

-- Avatar thumbnail support.
do
	local ok, res = pcall(function()
		return game:HttpGet("https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=" .. tostring(account.userId) .. "&size=150x150&format=Png&isCircular=true")
	end)
	local url = nil
	if ok and type(res) == "string" then
		url = string.match(res, '"imageUrl"%s*:%s*"([^"]+)"')
	end
	fixed("avatar: " .. (url and ("ok " .. string.sub(url, 1, 60)) or ("no imageUrl: " .. tostring(ok and string.sub(res, 1, 80) or res))))
end

-- Saved webhook, used only by the TEST POST button.
local savedHook = nil
do
	if type(readfile) == "function" then
		local ok, data = pcall(readfile, "neonhub_webhook.txt")
		if ok and type(data) == "string" then
			local first = string.match(data, "^[^\r\n]+")
			if first and string.match(first, "^https?://") then
				savedHook = first
			end
		end
	end
	fixed("saved webhook: " .. (savedHook and "yes" or "no"))
end

local resultLines = {}
local function result(text)
	resultLines[#resultLines + 1] = tostring(text)
	say(text)
end

local function testPost()
	resultLines = {}
	local ok, res = pcall(function()
		local url = savedHook
		if string.find(url, "?") then
			url = url .. "&wait=true"
		else
			url = url .. "?wait=true"
		end
		local body = '{"content":"diag ' .. account.name .. " " .. tostring(account.userId) .. " " .. tostring(account.time) .. '"}'
		return rawRequest({
			Url = url,
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = body,
		})
	end)
	if not ok then
		result("TEST: error: " .. tostring(res))
		return
	end
	local body = bodyOf(res)
	local id = body and string.match(body, '"id"%s*:%s*"(%d+)"') or nil
	result("TEST: status=" .. statusOf(res) .. " id=" .. tostring(id))
	if body then
		result("TEST body: " .. string.sub(body, 1, 220))
	end
end

-- Local (refreshed) lines.
local function localLines()
	local out = {}

	if type(writefile) == "function" then
		local fname = "nhdiag_" .. tostring(account.userId) .. ".json"
		local payload = '{"name":"' .. account.name .. '","userId":' .. tostring(account.userId) .. ',"time":' .. tostring(account.time) .. '}'
		local okWrite = pcall(writefile, fname, payload)
		out[#out + 1] = "write " .. fname .. ": " .. (okWrite and "ok" or "FAIL")
	else
		out[#out + 1] = "write: no writefile"
	end

	local files = listFiles()
	if not files then
		out[#out + 1] = "listfiles: unavailable"
		return out
	end

	local mine = {}
	for _, raw in ipairs(files) do
		local name = string.match(tostring(raw), "[^/\\]+$") or tostring(raw)
		if string.match(name, "^nhdiag_%d+%.json$") then
			local content = "?"
			if type(readfile) == "function" then
				local ok, data = pcall(readfile, name)
				if ok and type(data) == "string" then
					content = data
				end
			end
			mine[#mine + 1] = name .. " -> " .. string.sub(content, 1, 150)
		end
	end

	if #mine == 0 then
		out[#out + 1] = "WORKSPACE: 0 files -> run diag2 on BOTH accounts"
	elseif #mine == 1 then
		out[#out + 1] = "WORKSPACE: 1 file -> second client not running diag2, or folder not shared"
	else
		out[#out + 1] = "WORKSPACE: " .. #mine .. " files -> SHARED OK"
	end
	out[#out + 1] = "listfiles: " .. #mine .. " diag file(s) ->"
	for _, line in ipairs(mine) do
		out[#out + 1] = "  " .. line
	end
	return out
end

-- GUI.
local gui = Instance.new("ScreenGui")
gui.Name = "NH_DIAG2"
gui.ResetOnSpawn = false
gui.DisplayOrder = 999999
gui.IgnoreGuiInset = true

local parent = plr and plr:FindFirstChildOfClass("PlayerGui")
if not parent then
	parent = game:GetService("CoreGui")
end
gui.Parent = parent

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(580, 470)
frame.Position = UDim2.fromOffset(24, 24)
frame.BackgroundColor3 = Color3.fromRGB(14, 16, 24)
frame.BackgroundTransparency = 0.03
frame.BorderSizePixel = 0
frame.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = frame

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(0, 220, 255)
stroke.Transparency = 0.5
stroke.Thickness = 1
stroke.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -90, 0, 38)
title.Position = UDim2.fromOffset(16, 6)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 16
title.TextColor3 = Color3.fromRGB(0, 220, 255)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "DIAG2 - " .. accountLine
title.Parent = frame

local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(56, 28)
close.Position = UDim2.new(1, -68, 0, 8)
close.BackgroundColor3 = Color3.fromRGB(190, 40, 60)
close.BorderSizePixel = 0
close.Font = Enum.Font.GothamBold
close.TextSize = 13
close.TextColor3 = Color3.fromRGB(255, 255, 255)
close.Text = "CLOSE"
close.Parent = frame
local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 6)
closeCorner.Parent = close
close.MouseButton1Click:Connect(function()
	gui:Destroy()
end)

local test = Instance.new("TextButton")
test.Size = UDim2.fromOffset(180, 30)
test.Position = UDim2.new(1, -196, 1, -40)
test.BackgroundColor3 = Color3.fromRGB(0, 170, 210)
test.BorderSizePixel = 0
test.Font = Enum.Font.GothamBold
test.TextSize = 13
test.TextColor3 = Color3.fromRGB(5, 12, 18)
test.Text = "TEST POST"
test.Visible = savedHook ~= nil
test.Parent = frame
local testCorner = Instance.new("UICorner")
testCorner.CornerRadius = UDim.new(0, 6)
testCorner.Parent = test
test.MouseButton1Click:Connect(function()
	testPost()
	render()
end)

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -24, 1, -92)
scroll.Position = UDim2.fromOffset(12, 46)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = frame

local text = Instance.new("TextLabel")
text.Size = UDim2.new(1, -8, 0, 0)
text.AutomaticSize = Enum.AutomaticSize.Y
text.BackgroundTransparency = 1
text.Font = Enum.Font.Code
text.TextSize = 13
text.TextColor3 = Color3.fromRGB(225, 230, 245)
text.TextXAlignment = Enum.TextXAlignment.Left
text.TextYAlignment = Enum.TextYAlignment.Top
text.TextWrapped = true
text.Text = ""
text.Parent = scroll

local currentLocal = {}

local function render()
	local all = {}
	for _, line in ipairs(fixedLines) do
		all[#all + 1] = line
	end
	if #resultLines > 0 then
		all[#all + 1] = ""
		all[#all + 1] = "-- test result --"
		for _, line in ipairs(resultLines) do
			all[#all + 1] = line
		end
	end
	all[#all + 1] = ""
	all[#all + 1] = "-- workspace (refreshes every 3s) --"
	for _, line in ipairs(currentLocal) do
		all[#all + 1] = line
	end
	text.Text = table.concat(all, "\n")
end

currentLocal = localLines()
render()

task.spawn(function()
	while gui.Parent do
		currentLocal = localLines()
		render()
		task.wait(3)
	end
end)

say("panel ready; run this on the second account too")
