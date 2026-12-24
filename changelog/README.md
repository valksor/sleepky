# Changelog fragments

Each feature adds one file here in the push that lands it, including a fix, a security fix, and a tooling change. One file per change means two changes never edit the same file, so the changelog never conflicts.

## Write

Name: `changelog/YYYY-MM-DD-<slug>.md`. The date is the day the fragment is written. The slug names the change in a few lowercase words.

```markdown
---
type: feature
---

The panel says why the keyboard turned on.
```

`type` is one of:

| Type          | Use for                                   |
| ------------- | ----------------------------------------- |
| `feature`     | Something new a user can do               |
| `improvement` | Something existing works better or faster |
| `fix`         | A bug fixed                               |
| `security`    | A vulnerability or permission fix         |
| `chore`       | Tooling, CI, dependencies, and refactors  |

The body is one to three plain sentences that say what changed for the person using it, not how. No headings, no lists, no file names. Write one paragraph without a mention, an issue reference, a link, or HTML. The release notes publish the text as written, and GitHub would notify, link, or render each of them, so the check rejects them. If the change grows before you push again, update its fragment. A later change gets a fragment of its own.

A `security` fragment says what is fixed. It never says what was exposed, what an attacker could do with it, or how the attack worked. When the fix cannot be described that way, name only the area: "Security fix in the permission check." No check can tell one wording from the other, so the review reads every `security` fragment for it.

## Check

`make changelog` runs the check, and CI runs it on every push to `master` and every pull request. It fails on a fragment with a wrong name or format, on a secret or a link in a fragment or in `CHANGELOG.md` (outside the generated commit-link prefix), and on a push to `master` or a pull request that changes the repository and adds no fragment. In CI on `master` it checks the commits of the push. On a pull request and locally it checks the commits that are not on `origin/master` yet.

If a push to `master` fails the check, add the fragment in a new commit and push again. The next release ships with its notes.

Run `make changelog` after you commit and before you push. The check reads only files that Git tracks, and no hook runs it for you. CI finds a secret only after the push, when it is public. It also misses a secret that a later commit of the same push removed. If a secret was pushed, replace it first, then remove it from the file.

What the check enforces:

- At least one fragment per push or pull request. Whether each change has its own fragment is checked in review.
- A new fragment. Editing an old one is not enough, because the release notes list only the fragments a release adds.
- A push that removes a fragment must add one. A rename does that, which is how a wrong file name is repaired.
- Text that is safe to publish, in a fragment and in `CHANGELOG.md`: no mention, issue reference, link, or HTML. The only link a `CHANGELOG.md` entry may carry is the commit-link prefix the release workflow puts at its start.
- No secret in a fragment and in `CHANGELOG.md`: a token or key, a web token, a private key, a password in a URL, an assigned secret, or a home-directory path. The finding names the file, the line and the kind, never the value.
- A line of prose that reads like an assignment, as in `the token: <a value of twelve characters without a space>`, is refused the same way. Write the sentence in other words, for example `an API key passed with --api-key`.

What a push may do without a new fragment:

- Create `master` before the first release. Only the files are checked then.
- Repair fragments only: edit one, or edit this README.
- Carry only commits by Dependabot. A commit a person adds to a Dependabot branch, such as a lockfile fix, is not exempt and needs a `chore` fragment.

What the check leaves to review:

- Changes that exist only in a merge commit.
- A released fragment that is renamed is listed again, because the rename counts as a new fragment.
- On a pull request the check runs the pull request's own copy of the workflow and of the scripts, so its author can change or remove them. The merge review is the gate there.
- A local run is only as good as its `origin/master`. When that is stale, the range is wider and an earlier fragment can satisfy it. CI is authoritative.
- Anyone who can push to `master` can change the check, and the Dependabot identity can be copied with `git commit --author`. The check is a convenience, not a trust boundary.
- The wording of a `security` fragment. The check cannot tell what is fixed from what was exposed.
- A secret of a kind the rule does not list, and a private detail that is not a home path. The list is short on purpose, so read the entry once more before you push.

## Read

The file names sort by date, so `ls changelog/2*` lists the changes oldest first and `ls -r changelog/2* | head -20` gives the newest twenty. Read the fragments whose slugs relate to the work at hand before starting a change.

## Release notes

The release workflow starts the release notes with the fragments a release adds, grouped by type, before the install notes. The first release takes all fragments. A fragment is one bullet there, ordered by its file name inside its type. Each bullet starts with the commit link of the commit that added its fragment. When that commit is not the maintainer's, the bullet names the author after the link: a GitHub noreply email gives a linked login, a safe display name is plain text, and an unsafe name leaves the commit link without a thanks. The maintainer's own commits get the commit link alone. The check validates the shape of this prefix, not who authored a commit. The same section becomes the release's part of `CHANGELOG.md` in the repository, above the releases before it. The workflow writes that file when it bumps the version, so do not edit it by hand.
