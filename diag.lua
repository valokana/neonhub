-- NEON HUB - ДИАГНОСТИКА
-- Запусти этот файл вместо хаба. Он ничего не ломает и не запускает хаб.
-- Он показывает на экране (красная плашка) и в консоли, до какого шага дошёл.

local function say(msg)
	print("[DIAG] " .. tostring(msg))
end

local step = "0: старт"
say(step)

-- Красная плашка: доказательство, что скрипт вообще выполняется,
-- даже если консоль ничего не показывает.
local Players = game:GetService("Players")
local plr = Players.LocalPlayer

local okGui, marker = pcall(function()
	local pg = plr and plr:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return nil
	end
	local sg = Instance.new("ScreenGui")
	sg.Name = "NH_DIAG"
	sg.DisplayOrder = 1000000
	sg.IgnoreGuiInset = true
	sg.ResetOnSpawn = false
	sg.Parent = pg

	local f = Instance.new("TextLabel")
	f.Name = "Line"
	f.Size = UDim2.fromOffset(560, 60)
	f.Position = UDim2.fromOffset(40, 40)
	f.BackgroundColor3 = Color3.fromRGB(190, 30, 55)
	f.BackgroundTransparency = 0.05
	f.BorderSizePixel = 0
	f.TextColor3 = Color3.fromRGB(255, 255, 255)
	f.TextScaled = true
	f.TextXAlignment = Enum.TextXAlignment.Left
	f.Text = "DIAG: скрипт запустился"
	f.Parent = sg
	return sg
end)

local function show(msg)
	step = msg
	say(msg)
	if okGui and marker then
		local line = marker:FindFirstChild("Line")
		if line then
			line.Text = "DIAG " .. msg
		end
	end
end

if not okGui then
	show("GUI НЕ создался: " .. tostring(marker))
else
	show("1: GUI создан")
end

show("2: loadstring = " .. tostring(loadstring))
show("3: game.HttpGet = " .. tostring(game.HttpGet))
show("4: request = " .. tostring(request) .. " | http_request = " .. tostring(http_request))

local URLS = {
	"https://raw.githubusercontent.com/valokana/neonhub/main/neonhub.lua",
	"https://cdn.jsdelivr.net/gh/valokana/neonhub@main/neonhub.lua",
}

local body = nil
for i, url in ipairs(URLS) do
	local ok, result = pcall(function()
		return game:HttpGet(url, true)
	end)
	if ok and type(result) == "string" and #result > 0 then
		show(("5.{0}: скачано {1} байт"):format(i, #result))
		if #result >= 10240 then
			body = result
			show(("5.{0}: это код, беру его"):format(i))
			break
		else
			show(("5.{0}: слишком мало: {1}"):format(i, result:sub(1, 60)))
		end
	else
		show(("5.{0}: ошибка: {1}"):format(i, tostring(result)))
	end
end

if not body then
	show("ИТОГ: скачать не удалось")
	return
end

local chunk, err = loadstring(body, "NeonHub")
if not chunk then
	show("ИТОГ: loadstring не смог: " .. tostring(err))
	return
end

show("6: код скомпилировался, запускаю хаб")
local okRun, runErr = pcall(chunk)
if not okRun then
	show("ИТОГ: хаб упал: " .. tostring(runErr))
else
	show("ИТОГ: хаб выполнился без ошибок")
	if okGui and marker then
		task.delay(3, function()
			marker:Destroy()
		end)
	end
end
