-- Infinitey MCP Bridge (Luau Client)
-- Connects a live Roblox client/executor to the local Infinitey MCP server (WS + HTTP fallback).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local LogService = game:GetService("LogService")

local getgenvFn = (type(getgenv) == "function" and getgenv) or function() return _G end
local env = getgenvFn()

if type(env.InfiniteyMCPStop) == "function" then
	pcall(env.InfiniteyMCPStop)
end

local config = env.InfiniteyMCPConfig or {}
local HOST = config.host or "127.0.0.1"
local PORT = tonumber(config.port) or 38451
local TOKEN = config.token or ""
local QUERY_SUFFIX = TOKEN ~= "" and ("?token=" .. HttpService:UrlEncode(TOKEN)) or ""
local HTTP_BASE = string.format("http://%s:%d", HOST, PORT)
local WS_URL = string.format("ws://%s:%d%s", HOST, PORT, QUERY_SUFFIX)

local running = true
local clientId = HttpService:GenerateGUID(false)
local wsConnection = nil
local logConnection = nil
local remoteSpyEnabled = false
local remoteHookInstalled = false
local eventQueue = { logs = {}, remotes = {} }

local function getExecutorName()
	if type(identifyexecutor) == "function" then
		local ok, name, ver = pcall(identifyexecutor)
		if ok and name then
			return ver and (tostring(name) .. " " .. tostring(ver)) or tostring(name)
		end
	end
	if type(getexecutorname) == "function" then
		local ok, name = pcall(getexecutorname)
		if ok and name then
			return tostring(name)
		end
	end
	return "Unknown"
end

local function getHttpRequestFn()
	if type(request) == "function" then return request end
	if type(http_request) == "function" then return http_request end
	if type(http) == "table" and type(http.request) == "function" then return http.request end
	if type(syn) == "table" and type(syn.request) == "function" then return syn.request end
	return nil
end

local function getWsConnectFn()
	if type(WebSocket) == "table" and type(WebSocket.connect) == "function" then
		return WebSocket.connect
	end
	if type(syn) == "table" and type(syn.websocket) == "table" and type(syn.websocket.connect) == "function" then
		return syn.websocket.connect
	end
	return nil
end

local function safeEncode(tbl)
	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(tbl)
	end)
	if ok then
		return encoded
	end
	return HttpService:JSONEncode({ error = "JSONEncode failed: " .. tostring(encoded) })
end

local function serializeValue(val, depth)
	depth = depth or 0
	if depth > 3 then
		return tostring(val)
	end
	local t = typeof(val)
	if t == "nil" or t == "boolean" or t == "number" or t == "string" then
		return val
	elseif t == "Instance" then
		return string.format("<%s: %s>", val.ClassName, val:GetFullName())
	elseif t == "Vector3" then
		return { x = val.X, y = val.Y, z = val.Z }
	elseif t == "Vector2" then
		return { x = val.X, y = val.Y }
	elseif t == "Color3" then
		return { r = val.R, g = val.G, b = val.B }
	elseif t == "CFrame" then
		return tostring(val)
	elseif t == "table" then
		local out = {}
		local count = 0
		for k, v in pairs(val) do
			count += 1
			if count > 50 then
				out["..."] = "truncated"
				break
			end
			out[tostring(k)] = serializeValue(v, depth + 1)
		end
		return out
	end
	return tostring(val)
end

local function resolvePath(pathStr)
	if not pathStr or pathStr == "" or pathStr == "game" then
		return game
	end
	local current = game
	local parts = string.split(pathStr, ".")
	local startIdx = (parts[1] == "game") and 2 or 1
	for i = startIdx, #parts do
		local segment = parts[i]
		if segment ~= "" then
			local nextInst = current:FindFirstChild(segment)
			if not nextInst and current == game then
				local ok, svc = pcall(function()
					return game:GetService(segment)
				end)
				if ok then
					nextInst = svc
				end
			end
			if not nextInst then
				return nil, string.format("Instance not found at segment '%s' in '%s'", segment, pathStr)
			end
			current = nextInst
		end
	end
	return current
end

local function buildInstanceTree(inst, depth, maxChildren)
	local node = {
		name = inst.Name,
		className = inst.ClassName,
		path = inst == game and "game" or ("game." .. inst:GetFullName()),
	}
	if depth <= 0 then
		return node
	end
	local children = inst:GetChildren()
	if #children > 0 then
		node.children = {}
		local limit = math.min(#children, maxChildren)
		for i = 1, limit do
			table.insert(node.children, buildInstanceTree(children[i], depth - 1, maxChildren))
		end
		if #children > maxChildren then
			node.truncatedChildren = #children - maxChildren
		end
	end
	return node
end

local COMMON_PROPS = {
	"Name", "ClassName", "Parent", "Archivable",
	"Position", "Size", "CFrame", "Orientation",
	"Anchored", "CanCollide", "Transparency", "Color", "Material",
	"Text", "TextColor3", "Visible", "Enabled", "Active",
	"Value", "Health", "MaxHealth", "WalkSpeed", "JumpPower",
}

local function installRemoteSpyHook()
	if remoteHookInstalled then return true end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		return false, "hookmetamethod / getnamecallmethod not supported by this executor"
	end

	local oldNamecall
	oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
		local method = getnamecallmethod()
		if remoteSpyEnabled and (method == "FireServer" or method == "InvokeServer") then
			if typeof(self) == "Instance" and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction")) then
				local args = { ... }
				local serializedArgs = {}
				for i = 1, math.min(#args, 10) do
					serializedArgs[i] = serializeValue(args[i], 0)
				end
				table.insert(eventQueue.remotes, {
					remoteName = self.Name,
					remoteType = self.ClassName,
					path = "game." .. self:GetFullName(),
					args = serializedArgs,
					timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
				})
			end
		end
		return oldNamecall(self, ...)
	end)

	remoteHookInstalled = true
	return true
end

local function handleCommand(cmd)
	local id = cmd.id
	local action = cmd.action
	local params = cmd.params or {}

	local ok, result = pcall(function()
		if action == "execute" then
			local fn, compileErr = loadstring(tostring(params.code or ""))
			if not fn then
				error("Compile error: " .. tostring(compileErr))
			end

			local captured = {}
			local oldPrint = print
			local oldWarn = warn
			local execEnv = getfenv(fn)
			local wrappedEnv = setmetatable({
				print = function(...)
					local parts = {}
					for i = 1, select("#", ...) do
						parts[i] = tostring(select(i, ...))
					end
					table.insert(captured, table.concat(parts, "\t"))
					oldPrint(...)
				end,
				warn = function(...)
					local parts = {}
					for i = 1, select("#", ...) do
						parts[i] = tostring(select(i, ...))
					end
					table.insert(captured, "[WARN] " .. table.concat(parts, "\t"))
					oldWarn(...)
				end,
			}, { __index = execEnv, __newindex = execEnv })
			setfenv(fn, wrappedEnv)

			local returns = { fn() }
			local serializedReturns = {}
			for i = 1, #returns do
				serializedReturns[i] = serializeValue(returns[i], 0)
			end
			return {
				output = captured,
				returns = serializedReturns,
			}

		elseif action == "get_instances" then
			local inst, err = resolvePath(params.path or "game")
			if not inst then error(err) end
			local depth = math.clamp(tonumber(params.depth) or 2, 1, 6)
			local maxChildren = math.clamp(tonumber(params.maxChildren) or 100, 1, 500)
			return buildInstanceTree(inst, depth, maxChildren)

		elseif action == "get_properties" then
			local inst, err = resolvePath(params.path)
			if not inst then error(err) end
			local props = {}
			for _, propName in ipairs(COMMON_PROPS) do
				local propOk, val = pcall(function()
					return inst[propName]
				end)
				if propOk and val ~= nil then
					props[propName] = serializeValue(val, 0)
				end
			end
			local attrOk, attrs = pcall(function()
				return inst:GetAttributes()
			end)
			return {
				path = "game." .. inst:GetFullName(),
				properties = props,
				attributes = attrOk and serializeValue(attrs, 0) or {},
			}

		elseif action == "decompile" then
			local inst, err = resolvePath(params.path)
			if not inst then error(err) end
			if not inst:IsA("LuaSourceContainer") then
				error("Target instance is not a script (" .. inst.ClassName .. ")")
			end
			if type(decompile) ~= "function" then
				error("decompile() is not available in this executor")
			end
			return {
				path = "game." .. inst:GetFullName(),
				className = inst.ClassName,
				source = decompile(inst),
			}

		elseif action == "toggle_remote_spy" then
			local enabled = params.enabled == true
			if enabled then
				local hookOk, hookErr = installRemoteSpyHook()
				if not hookOk then
					error(hookErr)
				end
			end
			remoteSpyEnabled = enabled
			return { remoteSpyEnabled = remoteSpyEnabled }

		elseif action == "search_instances" then
			local query = string.lower(tostring(params.query or ""))
			local classFilter = params.className and tostring(params.className) or nil
			local limit = math.clamp(tonumber(params.limit) or 50, 1, 200)
			local rootPath = params.rootPath or "game"
			local roots = {}
			if rootPath == "game" or rootPath == "" then
				for _, svcName in ipairs({ "ReplicatedStorage", "Workspace", "Players", "StarterGui", "StarterPack", "StarterPlayer", "ReplicatedFirst" }) do
					local sOk, svc = pcall(function() return game:GetService(svcName) end)
					if sOk and svc then table.insert(roots, svc) end
				end
			else
				local inst, err = resolvePath(rootPath)
				if not inst then error(err) end
				table.insert(roots, inst)
			end

			local results = {}
			for _, root in ipairs(roots) do
				for _, desc in ipairs(root:GetDescendants()) do
					local nameMatch = (query == "") or (string.find(string.lower(desc.Name), query, 1, true) ~= nil)
					local classMatch = (not classFilter) or desc:IsA(classFilter)
					if nameMatch and classMatch then
						table.insert(results, {
							name = desc.Name,
							className = desc.ClassName,
							path = "game." .. desc:GetFullName(),
						})
						if #results >= limit then
							return { results = results, truncated = true }
						end
					end
				end
			end
			return { results = results, truncated = false }

		elseif action == "get_remotes" then
			local rootPath = params.rootPath or "game"
			local limit = math.clamp(tonumber(params.limit) or 100, 1, 300)
			local roots = {}
			if rootPath == "game" or rootPath == "" then
				for _, svcName in ipairs({ "ReplicatedStorage", "Workspace", "Players", "StarterGui" }) do
					local sOk, svc = pcall(function() return game:GetService(svcName) end)
					if sOk and svc then table.insert(roots, svc) end
				end
			else
				local inst, err = resolvePath(rootPath)
				if not inst then error(err) end
				table.insert(roots, inst)
			end

			local remotes = {}
			for _, root in ipairs(roots) do
				for _, desc in ipairs(root:GetDescendants()) do
					if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") or desc:IsA("UnreliableRemoteEvent") or desc:IsA("BindableEvent") or desc:IsA("BindableFunction") then
						table.insert(remotes, {
							name = desc.Name,
							className = desc.ClassName,
							path = "game." .. desc:GetFullName(),
						})
						if #remotes >= limit then
							return { remotes = remotes, truncated = true }
						end
					end
				end
			end
			return { remotes = remotes, truncated = false }

		elseif action == "search_scripts" then
			if type(decompile) ~= "function" then
				error("decompile() is not available in this executor")
			end
			local query = string.lower(tostring(params.query or ""))
			if query == "" then error("query is required") end
			local maxScripts = math.clamp(tonumber(params.maxScripts) or 40, 1, 150)
			local maxMatches = math.clamp(tonumber(params.maxMatches) or 20, 1, 50)
			local rootPath = params.rootPath or "game"

			local roots = {}
			if rootPath == "game" or rootPath == "" then
				for _, svcName in ipairs({ "ReplicatedStorage", "Players", "StarterGui", "StarterPlayer", "ReplicatedFirst", "Workspace" }) do
					local sOk, svc = pcall(function() return game:GetService(svcName) end)
					if sOk and svc then table.insert(roots, svc) end
				end
			else
				local inst, err = resolvePath(rootPath)
				if not inst then error(err) end
				table.insert(roots, inst)
			end

			local scanned = 0
			local matches = {}
			for _, root in ipairs(roots) do
				for _, desc in ipairs(root:GetDescendants()) do
					if desc:IsA("LocalScript") or desc:IsA("ModuleScript") then
						scanned += 1
						local dOk, src = pcall(decompile, desc)
						if dOk and type(src) == "string" then
							local lines = string.split(src, "\n")
							local hits = {}
							for lineNum, lineText in ipairs(lines) do
								if string.find(string.lower(lineText), query, 1, true) then
									table.insert(hits, { line = lineNum, text = string.sub(lineText, 1, 180) })
									if #hits >= 5 then break end
								end
							end
							if #hits > 0 then
								table.insert(matches, {
									path = "game." .. desc:GetFullName(),
									className = desc.ClassName,
									hits = hits,
								})
								if #matches >= maxMatches then
									return { scanned = scanned, matches = matches, truncated = true }
								end
							end
						end
						if scanned >= maxScripts then
							return { scanned = scanned, matches = matches, truncated = true }
						end
					end
				end
			end
			return { scanned = scanned, matches = matches, truncated = false }

		elseif action == "inspect_module" then
			local inst, err = resolvePath(params.path)
			if not inst then error(err) end
			if not inst:IsA("ModuleScript") then
				error("Target instance is not a ModuleScript (" .. inst.ClassName .. ")")
			end
			local reqOk, mod = pcall(require, inst)
			if not reqOk then
				error("require() failed: " .. tostring(mod))
			end
			return {
				path = "game." .. inst:GetFullName(),
				valueType = typeof(mod),
				value = serializeValue(mod, 0),
			}

		elseif action == "save_custom_script" then
			if type(writefile) ~= "function" then
				error("writefile() is not available in this executor")
			end
			local rawName = tostring(params.filename or "custom_script.lua")
			local safeName = string.gsub(rawName, "[^%w_%-%.]", "_")
			if not string.match(safeName, "%.luau?$") then
				safeName = safeName .. ".lua"
			end
			if type(makefolder) == "function" then
				pcall(makefolder, "infinitey_scripts")
			end
			local targetPath = "infinitey_scripts/" .. safeName
			writefile(targetPath, tostring(params.code or ""))
			return { savedPath = targetPath }

		else
			error("Unknown action: " .. tostring(action))
		end
	end)

	return {
		type = "response",
		id = id,
		ok = ok,
		result = ok and result or nil,
		error = (not ok) and tostring(result) or nil,
	}
end

local function buildRegisterPayload()
	local lp = Players.LocalPlayer
	return {
		type = "register",
		clientId = clientId,
		placeId = game.PlaceId,
		jobId = game.JobId,
		playerName = lp and lp.Name or "Unknown",
		executor = getExecutorName(),
	}
end

logConnection = LogService.MessageOut:Connect(function(message, messageType)
	local level = "info"
	if messageType == Enum.MessageType.MessageWarning then
		level = "warn"
	elseif messageType == Enum.MessageType.MessageError then
		level = "error"
	end
	table.insert(eventQueue.logs, {
		level = level,
		message = message,
		timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	})
end)

env.InfiniteyMCPStop = function()
	running = false
	remoteSpyEnabled = false
	if logConnection then
		pcall(function() logConnection:Disconnect() end)
		logConnection = nil
	end
	if wsConnection then
		pcall(function() wsConnection:Close() end)
		wsConnection = nil
	end
end

local function runWebSocketLoop(connectFn)
	local ok, ws = pcall(connectFn, WS_URL)
	if not ok or not ws then
		return false
	end

	wsConnection = ws
	ws:Send(safeEncode(buildRegisterPayload()))

	ws.OnMessage:Connect(function(raw)
		local decOk, msg = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if decOk and type(msg) == "table" and msg.type == "command" then
			task.spawn(function()
				local resp = handleCommand(msg)
				pcall(function()
					ws:Send(safeEncode(resp))
				end)
			end)
		end
	end)

	ws.OnClose:Connect(function()
		if wsConnection == ws then
			wsConnection = nil
		end
		if running then
			task.delay(3, function()
				if running and not wsConnection then
					if runWebSocketLoop(connectFn) then
						print("[Infinitey MCP] Reconnected via WebSocket to " .. WS_URL)
					end
				end
			end)
		end
	end)

	task.spawn(function()
		while running and wsConnection == ws do
			if #eventQueue.logs > 0 or #eventQueue.remotes > 0 then
				local batch = {
					type = "events",
					logs = eventQueue.logs,
					remotes = eventQueue.remotes,
				}
				eventQueue.logs = {}
				eventQueue.remotes = {}
				pcall(function()
					ws:Send(safeEncode(batch))
				end)
			end
			task.wait(0.5)
		end
	end)

	return true
end

local function runHttpLoop(reqFn)
	local function buildHeaders(isJson)
		local headers = {}
		if isJson then
			headers["Content-Type"] = "application/json"
		end
		if TOKEN ~= "" then
			headers["x-infinitey-token"] = TOKEN
		end
		return headers
	end

	local function postJson(path, body)
		return pcall(reqFn, {
			Url = HTTP_BASE .. path,
			Method = "POST",
			Headers = buildHeaders(true),
			Body = safeEncode(body),
		})
	end

	postJson("/register", buildRegisterPayload())

	task.spawn(function()
		while running do
			if #eventQueue.logs > 0 or #eventQueue.remotes > 0 then
				local batch = {
					logs = eventQueue.logs,
					remotes = eventQueue.remotes,
				}
				eventQueue.logs = {}
				eventQueue.remotes = {}
				postJson("/events", batch)
			end
			task.wait(0.5)
		end
	end)

	task.spawn(function()
		while running do
			local ok, res = pcall(reqFn, {
				Url = HTTP_BASE .. "/poll?timeout=10000&clientId=" .. clientId,
				Method = "GET",
				Headers = buildHeaders(false),
			})
			if ok and res and res.Body then
				local decOk, data = pcall(function()
					return HttpService:JSONDecode(res.Body)
				end)
				if decOk and type(data) == "table" and type(data.commands) == "table" then
					for _, cmd in ipairs(data.commands) do
						task.spawn(function()
							local resp = handleCommand(cmd)
							postJson("/response", resp)
						end)
					end
				end
			else
				task.wait(2)
			end
		end
	end)
end

local wsConnect = getWsConnectFn()
if wsConnect and runWebSocketLoop(wsConnect) then
	print("[Infinitey MCP] Connected via WebSocket to " .. WS_URL)
else
	local reqFn = getHttpRequestFn()
	if reqFn then
		runHttpLoop(reqFn)
		print("[Infinitey MCP] Connected via HTTP polling to " .. HTTP_BASE)
	else
		warn("[Infinitey MCP] Executor supports neither WebSocket.connect nor request().")
	end
end
