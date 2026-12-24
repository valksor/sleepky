import { spawnSync } from "node:child_process";
import { basename } from "node:path";
import { FOLDER, NAME, formatFindings, git, lines, released } from "./changelog-rules.mjs";

/**
 * `node scripts/check-changelog.mjs`, run by `make changelog` and by CI. Each change adds a fragment to the `changelog/`
 * folder (see its README). The check names a fragment with a wrong name or format, a secret or a link in a fragment or
 * in `CHANGELOG.md` outside the generated commit-link prefix, and commits that change the repository and add no
 * fragment: the commits of a push to `master` (the workflow sets CHANGELOG_SINCE to where the push started), or the
 * commits of the branch that are not on `origin/master` yet. The rules of the text are in `scripts/changelog-rules.mjs`.
 */

/** Dependabot's commits carry no fragment. The full identity is matched, so a commit that merely shares the name is not exempt. */
const DEPENDABOT = "dependabot[bot] <49699333+dependabot[bot]@users.noreply.github.com>";

/** The start GitHub reports for a push that creates the branch: a commit name of zeros only. */
const CREATED = /^(?:0{40}|0{64})$/u;

/**
 * Where the checked commits start: the workflow's CHANGELOG_SINCE, or the tip of master on the remote. The push that
 * creates master has no start, so nothing is returned for it. That holds only before the first release: a master that
 * is deleted and created again must not get past the check.
 */
const base = (repo) => {
  const since = process.env.CHANGELOG_SINCE;
  if (!since) {
    const known = spawnSync("git", ["rev-parse", "--verify", "--quiet", "origin/master^{commit}"], { cwd: repo });
    if (0 !== known.status) {
      throw new Error(
        "origin/master is not available here, so there is nothing to compare the commits with. Fetch master, or set CHANGELOG_SINCE to the commit the push started from.",
      );
    }
    return { name: "origin/master", revision: "origin/master" };
  }
  if (CREATED.test(since) && !released(repo)) return undefined;
  // Only a full commit name goes on to the other git calls, so a value that starts with `-` is never read as an option.
  // There is no fallback on purpose: on master the fallback range is empty and would pass a push without a fragment.
  const unusable = () =>
    `CHANGELOG_SINCE (${since}) is not a commit before HEAD. The workflow sets it to where a push to master started; it is not something a fragment can fix.`;
  let revision;
  try {
    revision = git(repo, ["rev-parse", "--verify", "--end-of-options", `${since}^{commit}`]).trim();
  } catch {
    throw new Error(unusable());
  }
  // A commit that shares no ancestor with HEAD, or none that is an ancestor of it, is not where a push to master started.
  const before = spawnSync("git", ["merge-base", revision, "HEAD"], { cwd: repo, encoding: "utf8" });
  if (!/^[0-9a-f]{40}(?:[0-9a-f]{24})?$/u.test(revision) || 0 !== before.status || revision !== before.stdout.trim()) {
    throw new Error(unusable());
  }
  return { name: revision.slice(0, 10), revision };
};

/**
 * The commits since the base that change the repository and add no fragment, as findings. Dependabot's commits are
 * left out.
 */
const rangeFindings = (repo, { name, revision }) => {
  const commits = lines(git(repo, ["log", "--no-merges", "--format=%H%x09%an <%ae>%x09%s", `${revision}..HEAD`])).map((line) => {
    const [sha, author, subject] = line.split("\t");
    return { sha, author, subject };
  });
  const ours = commits.filter((commit) => DEPENDABOT !== commit.author);
  if (0 === ours.length) return [];

  const folder = (filter) =>
    lines(git(repo, ["diff", "--name-only", "--no-renames", filter, `${revision}...HEAD`, "--", `${FOLDER}/`])).map((path) =>
      basename(path),
    );
  const everywhere = () => lines(git(repo, ["diff", "--name-only", "--no-renames", `${revision}...HEAD`]));

  // With --no-renames a rename shows as a removal and an addition, which is how a wrong file name is repaired.
  if (0 < folder("--diff-filter=A").filter((path) => NAME.test(path)).length) return [];
  // This rule relies on the format check above: only because every file under changelog/ is a well-formed fragment can
  // a change there count. A push that removes a fragment must add one, and so must a change outside changelog/ that
  // edits an old fragment.
  const removed = 0 < folder("--diff-filter=D").length;
  if (!removed && everywhere().every((path) => path.startsWith(`${FOLDER}/`)) && 0 < folder("--diff-filter=AM").length) {
    return [];
  }

  const edited = 0 < folder("--diff-filter=M").filter((path) => NAME.test(path)).length;
  const list = ours.map((commit) => `${commit.sha.slice(0, 10)} "${commit.subject}"`).join(", ");
  const why = removed
    ? " They remove a fragment without adding one."
    : edited
      ? " They edit a fragment but add none, and the release notes list only fragments a release adds."
      : "";
  return [
    `since ${name}, ${ours.length} commit(s) add no changelog fragment: ${list}.${why} Add changelog/YYYY-MM-DD-<slug>.md; the format is in changelog/README.md.`,
  ];
};

// Only a direct run checks: the rules themselves live in scripts/changelog-rules.mjs, which other scripts import.
if (import.meta.main) {
  let findings = [];
  try {
    const repo = git(process.cwd(), ["rev-parse", "--show-toplevel"]).trim();
    const since = base(repo);
    findings = [...formatFindings(repo), ...(since ? rangeFindings(repo, since) : [])];
  } catch (error) {
    findings = [error.message];
  }
  for (const finding of findings) console.error(finding);
  if (0 < findings.length) {
    console.error(`The changelog check reported ${findings.length} finding(s).`);
    process.exitCode = 1;
  }
}
