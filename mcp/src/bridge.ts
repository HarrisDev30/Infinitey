import http from "node:http";
import crypto from "node:crypto";
import { WebSocketServer, WebSocket } from "ws";

export interface ClientInfo {
  clientId: string;
  mode: "ws" | "http";
  placeId?: number | string;
  jobId?: string;
  playerName?: string;
  executor?: string;
  connectedAt: string;
  lastSeenAt: string;
}

export interface LogEntry {
  level: string;
  message: string;
  timestamp: string;
}

export interface RemoteEntry {
  remoteName: string;
  remoteType: string;
  path: string;
  args: unknown;
  timestamp: string;
}

interface PendingCommand {
  resolve: (value: unknown) => void;
  reject: (reason: Error) => void;
  timer: NodeJS.Timeout;
}

interface QueuedCommand {
  type: "command";
  id: string;
  action: string;
  params: Record<string, unknown>;
}

const MAX_LOG_BUFFER = 500;
const HTTP_STALE_MS = 30_000;

export class RobloxBridge {
  private readonly port: number;
  private readonly host: string;
  private readonly token: string;
  private httpServer: http.Server | null = null;
  private wss: WebSocketServer | null = null;

  private activeWs: WebSocket | null = null;
  private clientInfo: ClientInfo | null = null;

  private pending = new Map<string, PendingCommand>();
  private httpCommandQueue: QueuedCommand[] = [];
  private httpPollWaiter: ((commands: QueuedCommand[]) => void) | null = null;

  private consoleLogs: LogEntry[] = [];
  private remoteLogs: RemoteEntry[] = [];

  constructor(
    port = Number(process.env.INFINITEY_MCP_PORT) || 38451,
    host = process.env.INFINITEY_MCP_HOST || "127.0.0.1",
    token = process.env.INFINITEY_MCP_TOKEN || ""
  ) {
    this.port = port;
    this.host = host;
    this.token = token;
  }

  async start(): Promise<void> {
    if (this.httpServer) return;

    this.httpServer = http.createServer((req, res) => {
      void this.handleHttp(req, res);
    });

    this.wss = new WebSocketServer({ server: this.httpServer });
    this.wss.on("connection", (ws, req) => this.handleWsConnection(ws, req));

    await new Promise<void>((resolve, reject) => {
      const server = this.httpServer!;
      server.once("error", reject);
      server.listen(this.port, this.host, () => {
        server.off("error", reject);
        console.error(
          `[infinitey-mcp] Bridge listening on http://${this.host}:${this.port} (WS + HTTP)`
        );
        resolve();
      });
    });
  }

  async stop(): Promise<void> {
    for (const [id, entry] of this.pending.entries()) {
      clearTimeout(entry.timer);
      entry.reject(new Error("Bridge shutting down"));
      this.pending.delete(id);
    }

    if (this.activeWs) {
      this.activeWs.close();
      this.activeWs = null;
    }

    if (this.wss) {
      await new Promise<void>((resolve) => this.wss!.close(() => resolve()));
      this.wss = null;
    }

    if (this.httpServer) {
      await new Promise<void>((resolve) => this.httpServer!.close(() => resolve()));
      this.httpServer = null;
    }
  }

  getStatus(): {
    listening: boolean;
    host: string;
    port: number;
    connected: boolean;
    client: ClientInfo | null;
    consoleLogCount: number;
    remoteLogCount: number;
  } {
    const connected = this.isConnected();
    return {
      listening: Boolean(this.httpServer),
      host: this.host,
      port: this.port,
      connected,
      client: connected ? this.clientInfo : null,
      consoleLogCount: this.consoleLogs.length,
      remoteLogCount: this.remoteLogs.length,
    };
  }

  getConsoleLogs(limit = 50, clear = false): LogEntry[] {
    const slice = this.consoleLogs.slice(-Math.max(1, limit));
    if (clear) this.consoleLogs = [];
    return slice;
  }

  getRemoteLogs(limit = 50, clear = false): RemoteEntry[] {
    const slice = this.remoteLogs.slice(-Math.max(1, limit));
    if (clear) this.remoteLogs = [];
    return slice;
  }

  async sendCommand(
    action: string,
    params: Record<string, unknown> = {},
    timeoutMs = 15_000
  ): Promise<unknown> {
    if (!this.isConnected() || !this.clientInfo) {
      throw new Error(
        `No Roblox client is connected to the Infinitey MCP bridge on ${this.host}:${this.port}. ` +
          `Execute mcp_bridge.lua in your Roblox executor first.`
      );
    }

    const id = crypto.randomUUID();
    const payload: QueuedCommand = {
      type: "command",
      id,
      action,
      params,
    };

    const resultPromise = new Promise<unknown>((resolve, reject) => {
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error(`Timed out waiting for Roblox client response (${action})`));
      }, timeoutMs);

      this.pending.set(id, { resolve, reject, timer });
    });

    if (this.clientInfo.mode === "ws" && this.activeWs?.readyState === WebSocket.OPEN) {
      this.activeWs.send(JSON.stringify(payload));
    } else {
      this.httpCommandQueue.push(payload);
      if (this.httpPollWaiter) {
        const waiter = this.httpPollWaiter;
        this.httpPollWaiter = null;
        waiter(this.drainHttpQueue());
      }
    }

    return resultPromise;
  }

  private isConnected(): boolean {
    if (!this.clientInfo) return false;
    if (this.clientInfo.mode === "ws") {
      return this.activeWs !== null && this.activeWs.readyState === WebSocket.OPEN;
    }
    const age = Date.now() - Date.parse(this.clientInfo.lastSeenAt);
    return age < HTTP_STALE_MS;
  }

  private handleWsConnection(ws: WebSocket, req: http.IncomingMessage): void {
    if (this.token) {
      const reqUrl = new URL(req.url ?? "/", `http://127.0.0.1:${this.port}`);
      const provided =
        req.headers["x-infinitey-token"] ?? reqUrl.searchParams.get("token") ?? "";
      if (provided !== this.token) {
        ws.close(1008, "Unauthorized");
        return;
      }
    }

    if (this.activeWs && this.activeWs.readyState === WebSocket.OPEN) {
      this.activeWs.close(1000, "Replaced by new client connection");
    }

    this.activeWs = ws;
    const now = new Date().toISOString();
    this.clientInfo = {
      clientId: crypto.randomUUID(),
      mode: "ws",
      connectedAt: now,
      lastSeenAt: now,
    };

    ws.on("message", (raw) => {
      try {
        const msg = JSON.parse(raw.toString()) as Record<string, unknown>;
        this.handleClientMessage(msg, "ws");
      } catch (err) {
        console.error("[infinitey-mcp] Invalid WS message:", err);
      }
    });

    ws.on("close", () => {
      if (this.activeWs === ws) {
        this.activeWs = null;
        this.clientInfo = null;
      }
    });
  }

  private handleClientMessage(msg: Record<string, unknown>, mode: "ws" | "http"): void {
    const now = new Date().toISOString();
    if (this.clientInfo) {
      this.clientInfo.lastSeenAt = now;
    }

    switch (msg.type) {
      case "register": {
        this.clientInfo = {
          clientId: String(msg.clientId ?? crypto.randomUUID()),
          mode,
          placeId: msg.placeId as number | string | undefined,
          jobId: msg.jobId ? String(msg.jobId) : undefined,
          playerName: msg.playerName ? String(msg.playerName) : undefined,
          executor: msg.executor ? String(msg.executor) : undefined,
          connectedAt: this.clientInfo?.connectedAt ?? now,
          lastSeenAt: now,
        };
        break;
      }
      case "response": {
        const id = String(msg.id ?? "");
        const entry = this.pending.get(id);
        if (!entry) break;
        clearTimeout(entry.timer);
        this.pending.delete(id);
        if (msg.ok) {
          entry.resolve(msg.result);
        } else {
          entry.reject(new Error(String(msg.error ?? "Unknown Roblox error")));
        }
        break;
      }
      case "log": {
        this.pushConsoleLog({
          level: String(msg.level ?? "info"),
          message: String(msg.message ?? ""),
          timestamp: String(msg.timestamp ?? now),
        });
        break;
      }
      case "remote": {
        this.pushRemoteLog({
          remoteName: String(msg.remoteName ?? "Unknown"),
          remoteType: String(msg.remoteType ?? "RemoteEvent"),
          path: String(msg.path ?? ""),
          args: msg.args ?? [],
          timestamp: String(msg.timestamp ?? now),
        });
        break;
      }
      case "events": {
        if (Array.isArray(msg.logs)) {
          for (const item of msg.logs) {
            if (item && typeof item === "object") {
              const log = item as Record<string, unknown>;
              this.pushConsoleLog({
                level: String(log.level ?? "info"),
                message: String(log.message ?? ""),
                timestamp: String(log.timestamp ?? now),
              });
            }
          }
        }
        if (Array.isArray(msg.remotes)) {
          for (const item of msg.remotes) {
            if (item && typeof item === "object") {
              const rem = item as Record<string, unknown>;
              this.pushRemoteLog({
                remoteName: String(rem.remoteName ?? "Unknown"),
                remoteType: String(rem.remoteType ?? "RemoteEvent"),
                path: String(rem.path ?? ""),
                args: rem.args ?? [],
                timestamp: String(rem.timestamp ?? now),
              });
            }
          }
        }
        break;
      }
    }
  }

  private pushConsoleLog(entry: LogEntry): void {
    this.consoleLogs.push(entry);
    if (this.consoleLogs.length > MAX_LOG_BUFFER) {
      this.consoleLogs.splice(0, this.consoleLogs.length - MAX_LOG_BUFFER);
    }
  }

  private pushRemoteLog(entry: RemoteEntry): void {
    this.remoteLogs.push(entry);
    if (this.remoteLogs.length > MAX_LOG_BUFFER) {
      this.remoteLogs.splice(0, this.remoteLogs.length - MAX_LOG_BUFFER);
    }
  }

  private drainHttpQueue(): QueuedCommand[] {
    const items = this.httpCommandQueue;
    this.httpCommandQueue = [];
    return items;
  }

  private async handleHttp(
    req: http.IncomingMessage,
    res: http.ServerResponse
  ): Promise<void> {
    const url = new URL(req.url ?? "/", `http://127.0.0.1:${this.port}`);

    if (this.token && url.pathname !== "/health") {
      const provided =
        req.headers["x-infinitey-token"] ?? url.searchParams.get("token") ?? "";
      if (provided !== this.token) {
        this.sendJson(res, 401, { error: "Unauthorized" });
        return;
      }
    }

    if (req.method === "GET" && url.pathname === "/health") {
      this.sendJson(res, 200, this.getStatus());
      return;
    }

    if (req.method === "POST" && url.pathname === "/register") {
      const body = await this.readJsonBody(req);
      this.handleClientMessage({ ...body, type: "register" }, "http");
      this.sendJson(res, 200, { ok: true, clientId: this.clientInfo?.clientId });
      return;
    }

    if (req.method === "POST" && url.pathname === "/response") {
      const body = await this.readJsonBody(req);
      this.handleClientMessage({ ...body, type: "response" }, "http");
      this.sendJson(res, 200, { ok: true });
      return;
    }

    if (req.method === "POST" && url.pathname === "/events") {
      const body = await this.readJsonBody(req);
      this.handleClientMessage({ ...body, type: "events" }, "http");
      this.sendJson(res, 200, { ok: true });
      return;
    }

    if (req.method === "GET" && url.pathname === "/poll") {
      if (this.clientInfo && this.clientInfo.mode === "http") {
        this.clientInfo.lastSeenAt = new Date().toISOString();
      }
      if (this.httpCommandQueue.length > 0) {
        this.sendJson(res, 200, { commands: this.drainHttpQueue() });
        return;
      }

      const timeoutMs = Math.min(
        20_000,
        Math.max(0, Number(url.searchParams.get("timeout")) || 10_000)
      );

      if (timeoutMs === 0) {
        this.sendJson(res, 200, { commands: [] });
        return;
      }

      const commands = await new Promise<QueuedCommand[]>((resolve) => {
        const timer = setTimeout(() => {
          if (this.httpPollWaiter === finish) {
            this.httpPollWaiter = null;
          }
          resolve([]);
        }, timeoutMs);

        const finish = (cmds: QueuedCommand[]) => {
          clearTimeout(timer);
          resolve(cmds);
        };

        this.httpPollWaiter = finish;
      });

      this.sendJson(res, 200, { commands });
      return;
    }

    this.sendJson(res, 404, { error: "Not found" });
  }

  private readJsonBody(req: http.IncomingMessage): Promise<Record<string, unknown>> {
    return new Promise((resolve, reject) => {
      let data = "";
      req.on("data", (chunk) => {
        data += chunk;
        if (data.length > 2 * 1024 * 1024) {
          reject(new Error("Request body too large"));
          req.destroy();
        }
      });
      req.on("end", () => {
        if (!data) {
          resolve({});
          return;
        }
        try {
          resolve(JSON.parse(data) as Record<string, unknown>);
        } catch {
          resolve({});
        }
      });
      req.on("error", reject);
    });
  }

  private sendJson(res: http.ServerResponse, status: number, body: unknown): void {
    res.writeHead(status, { "Content-Type": "application/json" });
    res.end(JSON.stringify(body));
  }
}
