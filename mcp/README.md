# Infinitey MCP Server

A Model Context Protocol (MCP) server and live Roblox bridge for **Infinitey**, allowing AI assistants to inspect the live Roblox `DataModel`, execute Luau code, decompile scripts, and read console or remote spy logs.

## Architecture

- **`mcp/`**: Node.js / TypeScript MCP server (`stdio` transport) that also hosts a local bridge on `127.0.0.1:38451` (supporting both WebSocket and HTTP long-polling).
- **`mcp_bridge.lua`**: Luau client script to run in your Roblox executor. It connects to the local bridge automatically via `WebSocket.connect` (with automatic fallback to `request` HTTP polling).
- **`.mcp.json`**: Standard MCP client configuration pointing to `mcp/dist/index.js`.

## Setup

```bash
cd mcp
npm install
npm run build
```

## Usage

1. Configure your MCP client:
   - **OpenCode**: `opencode.json` is already included at the repo root (configured with `INFINITEY_MCP_HOST=0.0.0.0` so both laptop and same-Wi-Fi phone clients can connect).
   - **Other MCP clients**: use `.mcp.json` or point to `node d:/Projects/infiyeiled/mcp/dist/index.js`.
2. In your Roblox executor, execute `mcp_bridge.lua`.
   - **Same laptop**: runs with defaults (`127.0.0.1:38451`).
   - **Phone on the same Wi-Fi**: set your laptop's LAN IP before running `mcp_bridge.lua`:
     ```lua
     getgenv().InfiniteyMCPConfig = { host = "192.168.x.x", port = 38451 }
     ```
     Ensure `INFINITEY_MCP_HOST=0.0.0.0` is set on the MCP server and Windows Firewall allows TCP port `38451`.
   - **Optional auth token**: set `INFINITEY_MCP_TOKEN` on the MCP server and `token = "..."` in `getgenv().InfiniteyMCPConfig` on the client.
   - To stop the Luau bridge cleanly, call `getgenv().InfiniteyMCPStop()`.

## Available MCP Tools

| Tool | Description |
| --- | --- |
| `get_bridge_status` | Check bridge listening state and connected Roblox client info. |
| `execute_luau` | Compile and execute Luau code in the connected client, returning outputs and return values. |
| `get_instances` | Inspect the Roblox `DataModel` hierarchy from a given path and depth. |
| `get_instance_properties` | Read common properties and attributes of an instance. |
| `decompile_script` | Decompile a `LocalScript` or `ModuleScript` using the executor's `decompile()`. |
| `get_console_logs` | Read buffered `LogService.MessageOut` logs. |
| `get_remote_logs` | Read buffered `RemoteEvent` / `RemoteFunction` calls. |
| `toggle_remote_spy` | Enable or disable the lightweight `__namecall` remote spy hook. |
