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
