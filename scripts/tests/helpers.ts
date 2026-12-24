import { execFile } from "node:child_process";
import { mkdtemp, realpath } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";

/** A new empty directory. The caller removes it. */
export const tmp = async (prefix: string): Promise<string> => realpath(await mkdtemp(join(tmpdir(), prefix)));

/** Git without the configuration of this computer, as the committer `t`. */
export const git = (cwd: string, ...args: string[]): Promise<string> =>
  new Promise((resolve, reject) => {
    execFile(
      "git",
      ["-c", "user.email=t@example.com", "-c", "user.name=t", "-c", "commit.gpgsign=false", ...args],
      { cwd, encoding: "utf8", env: { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" } },
      (error, stdout, stderr) => (null === error ? resolve(stdout) : reject(new Error(`git ${args.join(" ")}: ${stderr}`))),
    );
  });
