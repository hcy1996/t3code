// @effect-diagnostics nodeBuiltinImport:off -- Opens macOS Terminal via osascript to run the personal update script.
import * as NodeChildProcess from "node:child_process";
import * as NodeFS from "node:fs";
import * as NodeOS from "node:os";
import * as NodePath from "node:path";
import * as Effect from "effect/Effect";
import * as Schema from "effect/Schema";

import * as IpcChannels from "../channels.ts";
import { makeIpcMethod } from "../DesktopIpc.ts";

const REPO_DIRECTORY = ["Desktop", "code", "vibe-coding", "cus", "t3code-personal"] as const;

// Terminal receives a shell command, so the repo path is single-quoted and any embedded quote is
// closed-reopened as '\''. That composed command then sits inside an AppleScript string literal,
// so backslashes and double quotes are escaped once more.
function shellQuote(value: string): string {
  return `'${value.replaceAll("'", "'\\''")}'`;
}

function appleScriptQuote(value: string): string {
  return value.replaceAll("\\", "\\\\").replaceAll('"', '\\"');
}

export const runPersonalUpdate = makeIpcMethod({
  channel: IpcChannels.RUN_PERSONAL_UPDATE_CHANNEL,
  payload: Schema.Undefined,
  result: Schema.Boolean,
  handler: Effect.fn("desktop.ipc.personalUpdate.run")(function () {
    return Effect.sync(() => {
      const repo = NodePath.join(NodeOS.homedir(), ...REPO_DIRECTORY);
      const script = NodePath.join(repo, "update-personal.sh");
      if (!NodeFS.existsSync(script)) return false;
      const command = `cd ${shellQuote(repo)} && ./update-personal.sh`;
      const appleScript = [
        'tell application "Terminal"',
        "activate",
        `do script "${appleScriptQuote(command)}"`,
        "end tell",
      ].join("\n");
      NodeChildProcess.spawn("osascript", ["-e", appleScript], {
        detached: true,
        stdio: "ignore",
      }).unref();
      return true;
    });
  }),
});
