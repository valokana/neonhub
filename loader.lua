--[[
  NEON HUB 3.3 - one-line loader
  Paste this whole file into your executor and press Run.
  It downloads the latest hub from GitHub and starts it.
]]

local REPO = "valokana/neonhub"
local BRANCH = "main"

-- Canonical name first, then the old uploaded name (with a space) so the link
-- keeps working while the repository file is being renamed.
local FILES = { "neonhub.lua", "NEON%20HUB.lua" }

local SOURCES = {
	{ name = "raw.githubusercontent.com", base = ("https://raw.githubusercontent.com/%s/%s/"):format(REPO, BRANCH) },
	{ name = "cdn.jsdelivr.net", base = ("https://cdn.jsdelivr.net/gh/%s@%s/"):format(REPO, BRANCH) },
}

-- Anything smaller than this is an HTML error page, not the hub.
local MIN_SIZE = 10240

local function httpGet(url)
	local attempts = {
		function()
			return game:HttpGet(url, true) -- second argument: bypass executor cache
		end,
		function()
			return game:HttpGet(url)
		end,
	}

	if type(request) == "function" then
		attempts[#attempts + 1] = function()
			local res = request({ Url = url, Method = "GET" })
			return res and res.Body
		end
	end

	if type(http_request) == "function" then
		attempts[#attempts + 1] = function()
			local res = http_request({ Url = url, Method = "GET" })
			return res and res.Body
		end
	end

	if type(http) == "table" and type(http.Get) == "function" then
		attempts[#attempts + 1] = function()
			return http.Get(url)
		end
	end

	for _, attempt in ipairs(attempts) do
		local ok, body = pcall(attempt)
		if ok and type(body) == "string" and #body > 0 then
			return body
		end
	end

	return nil
end

-- Optional: config.lua next to the hub in the same repository. It must
-- return a table, e.g. { webhook = "...", counter = { namespace = "..." } }.
local CONFIG_NAME = "config.lua"

local function loadConfig()
	for _, source in ipairs(SOURCES) do
		local body = httpGet(source.base .. CONFIG_NAME)
		if type(body) == "string" and #body > 0 and #body < 20000 then
			local configChunk = loadstring(body, "NeonHubConfig")
			if configChunk then
				local ok, result = pcall(configChunk)
				if ok and type(result) == "table" then
					return result
				end
			end
		end
	end
	return nil
end

local tried = {}
local sourceName, code

for _, source in ipairs(SOURCES) do
	for _, file in ipairs(FILES) do
		local url = source.base .. file
		tried[#tried + 1] = url

		local body = httpGet(url)
		if body and #body >= MIN_SIZE then
			sourceName, code = source.name, body
			break
		end
	end
	if code then
		break
	end
end

if not code then
	warn("[NeonHub] Could not download the hub. Tried:")
	for _, url in ipairs(tried) do
		warn("  " .. url)
	end
	warn("[NeonHub] Open one of those links in a browser. A 404 there means the repository is private, renamed, or the file is missing.")
	return
end

local config = loadConfig()
if config then
	NEONHUB_CONFIG = config
end

local chunk, compileError = loadstring(code, "NeonHub")
if not chunk then
	warn("[NeonHub] Downloaded from " .. sourceName .. ", but the code does not compile: " .. tostring(compileError))
	return
end

print(("[NeonHub] loaded from %s (%d KB)"):format(sourceName, math.floor(#code / 1024)))

local ok, runError = pcall(chunk)
if not ok then
	warn("[NeonHub] crashed while starting: " .. tostring(runError))
end
