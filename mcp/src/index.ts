#!/usr/bin/env node
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";
import { RobloxBridge } from "./bridge.js";

const bridge = new RobloxBridge();
const server = new McpServer({
  name: "infinitey-mcp",
  version: "1.0.0",
});

function formatResult(data: unknown) {
  return {
    content: [
      {
        type: "text" as const,
        text: typeof data === "string" ? data : JSON.stringify(data, null, 2),
      },
    ],
  };
}

function formatError(err: unknown) {
  const message = err instanceof Error ? err.message : String(err);
  return {
    isError: true,
    content: [{ type: "text" as const, text: message }],
  };
}

server.registerTool(
  "get_bridge_status",
  {
    description:
      "Check whether the Infinitey MCP bridge is listening and whether a Roblox client is currently connected.",
    inputSchema: {},
  },
  async () => formatResult(bridge.getStatus())
);

server.registerTool(
  "execute_luau",
  {
    description:
      "Execute Luau code inside the connected Roblox client and return its return value(s) and captured print output.",
    inputSchema: {
      code: z.string().describe("The Luau source code to compile and execute."),
      timeoutMs: z
        .number()
        .int()
        .min(1000)
        .max(60000)
        .optional()
        .describe("Execution timeout in milliseconds (default 15000)."),
    },
  },
  async ({ code, timeoutMs }) => {
    try {
      const result = await bridge.sendCommand("execute", { code }, timeoutMs ?? 15000);
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "get_instances",
  {
    description:
      "Inspect the Roblox DataModel hierarchy starting from a given instance path (e.g. 'game.Workspace', 'game.Players', 'game.ReplicatedStorage').",
    inputSchema: {
      path: z
        .string()
        .default("game")
        .describe("Dot-separated instance path starting at 'game' (default: 'game')."),
      depth: z
        .number()
        .int()
        .min(1)
        .max(6)
        .default(2)
        .describe("How many levels of children to expand (1-6, default: 2)."),
      maxChildren: z
        .number()
        .int()
        .min(1)
        .max(500)
        .default(100)
        .describe("Maximum children to include per node (default: 100)."),
    },
  },
  async ({ path, depth, maxChildren }) => {
    try {
      const result = await bridge.sendCommand("get_instances", {
        path,
        depth,
        maxChildren,
      });
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "get_instance_properties",
  {
    description:
      "Read common properties and attributes of a specific Roblox Instance at the given path.",
    inputSchema: {
      path: z
        .string()
        .describe("Dot-separated path to the target instance (e.g. 'game.Workspace.Baseplate')."),
    },
  },
  async ({ path }) => {
    try {
      const result = await bridge.sendCommand("get_properties", { path });
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "decompile_script",
  {
    description:
      "Decompile a LocalScript or ModuleScript in the connected Roblox client using the executor's decompiler.",
    inputSchema: {
      path: z
        .string()
        .describe("Dot-separated path to the script instance to decompile."),
    },
  },
  async ({ path }) => {
    try {
      const result = await bridge.sendCommand("decompile", { path }, 30000);
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "get_console_logs",
  {
    description:
      "Retrieve recent console/LogService messages captured by the Roblox bridge.",
    inputSchema: {
      limit: z
        .number()
        .int()
        .min(1)
        .max(500)
        .default(50)
        .describe("Maximum number of recent logs to return."),
      clear: z
        .boolean()
        .default(false)
        .describe("Whether to clear the buffered logs after reading."),
    },
  },
  async ({ limit, clear }) => formatResult(bridge.getConsoleLogs(limit, clear))
);

server.registerTool(
  "get_remote_logs",
  {
    description:
      "Retrieve recent RemoteEvent/RemoteFunction calls captured by the bridge's remote spy hook.",
    inputSchema: {
      limit: z
        .number()
        .int()
        .min(1)
        .max(500)
        .default(50)
        .describe("Maximum number of recent remote calls to return."),
      clear: z
        .boolean()
        .default(false)
        .describe("Whether to clear the buffered remote logs after reading."),
    },
  },
  async ({ limit, clear }) => formatResult(bridge.getRemoteLogs(limit, clear))
);

server.registerTool(
  "toggle_remote_spy",
  {
    description:
      "Enable or disable the lightweight RemoteEvent/RemoteFunction spy hook inside the connected Roblox client.",
    inputSchema: {
      enabled: z.boolean().describe("True to enable remote spy capture, false to disable."),
    },
  },
  async ({ enabled }) => {
    try {
      const result = await bridge.sendCommand("toggle_remote_spy", { enabled });
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "search_instances",
  {
    description:
      "Search the Roblox DataModel by instance name and/or ClassName (e.g. find RemoteEvents, ModuleScripts, leaderstats, or objects matching 'Coin' or 'Shop').",
    inputSchema: {
      query: z
        .string()
        .default("")
        .describe("Case-insensitive substring to match against instance names (empty matches all)."),
      className: z
        .string()
        .optional()
        .describe("Optional Roblox ClassName filter via IsA() (e.g. 'RemoteEvent', 'ModuleScript', 'NumberValue')."),
      rootPath: z
        .string()
        .default("game")
        .describe("Root path to search under (default: 'game' scans main game services)."),
      limit: z
        .number()
        .int()
        .min(1)
        .max(200)
        .default(50)
        .describe("Maximum results to return (default: 50)."),
    },
  },
  async ({ query, className, rootPath, limit }) => {
    try {
      const result = await bridge.sendCommand("search_instances", {
        query,
        className,
        rootPath,
        limit,
      });
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "get_remotes",
  {
    description:
      "List RemoteEvent, RemoteFunction, UnreliableRemoteEvent, and BindableEvent/Function instances in the game.",
    inputSchema: {
      rootPath: z
        .string()
        .default("game")
        .describe("Root path to scan (default: 'game')."),
      limit: z
        .number()
        .int()
        .min(1)
        .max(300)
        .default(100)
        .describe("Maximum remotes to return (default: 100)."),
    },
  },
  async ({ rootPath, limit }) => {
    try {
      const result = await bridge.sendCommand("get_remotes", { rootPath, limit });
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "search_scripts",
  {
    description:
      "Decompile and search LocalScript/ModuleScript sources for a keyword (function name, variable, or string) and return matching paths and line snippets.",
    inputSchema: {
      query: z
        .string()
        .min(1)
        .describe("Case-insensitive text to search for inside decompiled scripts."),
      rootPath: z
        .string()
        .default("game")
        .describe("Root path to scan (default: 'game')."),
      maxScripts: z
        .number()
        .int()
        .min(1)
        .max(150)
        .default(40)
        .describe("Maximum scripts to decompile during this search (default: 40)."),
      maxMatches: z
        .number()
        .int()
        .min(1)
        .max(50)
        .default(20)
        .describe("Maximum matching scripts to return (default: 20)."),
    },
  },
  async ({ query, rootPath, maxScripts, maxMatches }) => {
    try {
      const result = await bridge.sendCommand(
        "search_scripts",
        { query, rootPath, maxScripts, maxMatches },
        45000
      );
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "inspect_module",
  {
    description:
      "Safely require() a ModuleScript in the connected Roblox client and inspect its exported table keys and values.",
    inputSchema: {
      path: z
        .string()
        .describe("Dot-separated path to the target ModuleScript."),
    },
  },
  async ({ path }) => {
    try {
      const result = await bridge.sendCommand("inspect_module", { path });
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "save_custom_script",
  {
    description:
      "Save a generated Luau script to the executor's workspace folder (infinitey_scripts/<filename>.lua) for reuse.",
    inputSchema: {
      filename: z
        .string()
        .min(1)
        .describe("Filename for the script (e.g. 'auto_farm.lua')."),
      code: z.string().describe("Luau source code to save."),
    },
  },
  async ({ filename, code }) => {
    try {
      const result = await bridge.sendCommand("save_custom_script", {
        filename,
        code,
      });
      return formatResult(result);
    } catch (err) {
      return formatError(err);
    }
  }
);

server.registerTool(
  "list_infinitey_tools",
  {
    description:
      "List all built-in Infinitey scripts/tools (Infinite Yield, Dex, Dex++, SimpleSpy V3, F3X, Console, Loggers, SaveInstance, etc.) and their repo paths.",
    inputSchema: {},
  },
  async () =>
    formatResult([
      { name: "Infinitey Hub UI", path: "infinitey_hub.lua", category: "UI" },
      { name: "Infinite Yield", path: "iyfd.lua", category: "Admin & FE" },
      { name: "Dex Explorer", path: "dex.lua", category: "Explorer & Spy" },
      { name: "Dex++", path: "dexplusplus.lua", category: "Explorer & Spy" },
      { name: "SimpleSpy V3", path: "SimpleSpyV3/main.lua", category: "Explorer & Spy" },
      { name: "F3X Building Tools", path: "f3x.lua", category: "Admin & FE" },
      { name: "Console", path: "console.lua", category: "Logging & Debug" },
      { name: "In-Game Executor", path: "executor.lua", category: "Logging & Debug" },
      { name: "Animation Logger", path: "animationlogger.lua", category: "Logging & Debug" },
      { name: "Audio Logger", path: "audiologger.lua", category: "Logging & Debug" },
      { name: "Server Scanner", path: "serverscanner.lua", category: "Utility & MCP" },
      { name: "Universal SaveInstance", path: "UniversalSynSaveInstance.lua", category: "Utility & MCP" },
      { name: "Advanced Decompiler V3", path: "AdvancedDecompilerV3/init.lua", category: "Explorer & Spy" },
      { name: "Konstant Decompiler", path: "konstant.lua", category: "Explorer & Spy" },
      { name: "Wall Walker", path: "wallwalker.lua", category: "Admin & FE" },
      { name: "VR Script", path: "vr.lua", category: "Admin & FE" },
      { name: "MCP Bridge", path: "mcp_bridge.lua", category: "Utility & MCP" },
    ])
);

async function main() {
  await bridge.start();
  const transport = new StdioServerTransport();
  await server.connect(transport);

  const shutdown = async () => {
    await bridge.stop();
    process.exit(0);
  };

  process.on("SIGINT", () => void shutdown());
  process.on("SIGTERM", () => void shutdown());
}

main().catch((err) => {
  console.error("[infinitey-mcp] Fatal error:", err);
  process.exit(1);
});
