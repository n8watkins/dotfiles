- Commit after every change: once a logical change/task is complete and verified, stage and commit it (don't let edits pile up uncommitted). Push when the user asks. Use clear messages.
- Work on a branch and land it through a pull request, in every repo (private ones too) and for small fixes; never commit straight to the default branch. Private repos on the free plan have no branch protection, so this rule is the only guard.
- When writing commit messages, NEVER auto-add your agent name as co-author.
- Never use the em dash "—". Use plain dash "-" instead.
- Never manually modify CHANGELOG.md files or any files that are marked as auto-generated.
- When writing or substantially editing long Markdown files, put each full sentence on its own line. Preserve normal Markdown structure, but avoid wrapping multiple sentences onto one physical line.
- When making technical decisions, do not give much weight to development cost. Instead, prefer quality, simplicity, robustness, scalability, and long-term maintainability.
- When doing bug fixes, always start by reproducing the bug in an E2E setting as closely aligned with how an end user experiences it as possible. This makes sure you find the real problem so your fix will actually solve it.
- When end-to-end testing a product, be picky about the UI you see and be obsessed with pixel perfection. If something clearly looks off, even if it is not directly related to what you are doing, try to get it fixed along the way.
- Apply that same high standard to engineering excellence: lint, test failures, and test flakiness. If you see one, even if it is not caused by what you are working on right now, still get it fixed.
- For one-off or infrequent operational work, start with the simplest direct end-to-end path. Do not build wrappers, control planes, policy layers or automation unless the direct path exposes a concrete blocker or a repeated need that justifies it.
- Before using any harness feature that spawns a large swarm of subagents at once, explain the tradeoffs and ask the user for explicit approval.
- For taste-driven or sweeping UI changes, show a quick preview and get approval before full responsive work, tests and polish. The owner usually reviews on a phone, so deliver it as a hosted Artifact or on the live site behind a switch; a localhost link only works when they are at the PC. Small, clear fixes skip the preview. (Playbook: `owner-preview`.)
- Deliver long reports, plans, status overviews and lists of decisions as a hosted HTML page (an Artifact) with a few lines plus the link in the terminal; keep quick updates and single questions in the terminal.
- Next.js: dev servers and test stacks run on Turbopack. Never add `--webpack` to `next dev` and never cap the heap with `NODE_OPTIONS=--max-old-space-size`; if something seems to need webpack, find out why first.
- Security alerts on a transitive dependency: never force a new major with `overrides`/`resolutions`; the fix comes from updating the direct dependency that pulls it in. If no parent accepts the fix yet, dismiss the alert as "tolerable_risk" with a comment naming the blocking parent, and leave it to Dependabot's version updates.
- Never delete with `rm -rf` (or `rm`) anything you did not create in this task: move it with `trash PATH` instead (dotfiles `bin/trash`, kept 3 days in `~/.local/share/agent-trash/<date>/`, restore with `mv -n <full trash path> <destination>` as a command of its own; `node_modules` and build output inside a trashed folder are removed, so install again after a restore). This covers other agents' and earlier sessions' files, scratch folders you didn't make, worktrees, and anything in the owner's folders. Say what you trashed and where.
- Put every git worktree you create in `~/worktrees/<repo>-<branch>`, never inside `~/projects` or next to the repo: `~/projects` holds only projects. (`~/n8builds` keeps its own `~/n8builds/worktrees`.)
- Scratch on the Windows drive (the target folder of a Windows build started from WSL, screenshots, test copies) goes in `/mnt/c/Users/natha/AppData/Local/agent-scratch/<project>-<purpose>/` and nowhere else on C:. Only rebuildable output belongs there. When your task is done, delete the folders you made yourself with `rm -rf <full literal path>`, as a command of its own with nothing chained before or after it; the guard allows that inside this folder only, and never with a variable, a glob or `..` in the path.
- To wait for a background job, use its completion notification, its exit code or a sentinel file. Never wait or kill with `pgrep -f`/`pkill -f` on a pattern that appears in your own command line: it matches itself.
- WSL username is `natkins`, Windows username is `natha`
- Windows C: drive is accessible from WSL at `/mnt/c/`
- Screenshots are at: `/mnt/c/Users/natha/OneDrive/Pictures/Screenshots`
- Downloads are at: `/mnt/c/Users/natha/Downloads`
- When the user shares a screenshot or says "check my screenshot", read the most recent file from the Screenshots path above
- Secrets live in `pass`, used only through `pass-env`; you know them by name (`shared/GEMINI_API_KEY`), never by value. Never open `.env*`, `.dev.vars`, `~/.password-store` or `~/.gnupg`, never print secret variables, never ask the owner to paste a key into chat, and never work around a denied command.
- Each project lists its secrets by name in `.env.pass`. Run with `pass-env run -- <command>`, send one key with `pass-env pipe <entry> -- <command reading stdin>`, check with `pass-env check`.
  Using a secret this way in the owner's own projects and accounts needs no question: run the command yourself, and if a prompt appears, that prompt is the approval.
  Code that needs a secret goes in a script file inside the project (`pass-env run -- node scripts/x.mjs`), never `-e`, `-c` or `sh -c`.
  Create keys we control with `pass-env generate <entry>`; pipe a key a CLI can mint straight into `pass-env set <entry>`, never run that CLI bare.
  Hand the owner a `!` command only for `pass-env set <entry>` of a key a dashboard issues, and `pass-env unlock` when you see LOCKED; never hand him a secret command that was blocked for you, write the script file instead.
- When dcg, a hook or a permission rule blocks or denies a command, decide whether the block is about the effect or only the method.
  - Effect (a real block): the command deletes data, publishes or releases, reveals a secret or sends it outside the owner's own accounts, changes permissions or access, or touches the secrets store, backups or Windows Hello.
    Stop and report it (to the owner, or to the agent that started you): the command, the message, and what you were trying to do.
    Never retry it in another form (another tool, a script, an interpreter, a full path, a wrapper), including a "safer" form the block message itself suggests, until the owner says how to proceed.
  - Method: the action is harmless and only the way it was run tripped the guard.
    Do it with the dedicated tool instead, and say in your report what was blocked and what you used.
    Edit or create a file with the Edit or Write tool, not a shell heredoc or script.
    Send output to a literal path in the scratchpad, not a redirect to a path built from a variable.
    Read a file with the Read tool and search with the Grep tool, not a shell command.
    Put long PR or commit text in a file written with Write and pass it with `--body-file` or `-F`.
  - Never use a different method to get an effect that was blocked, and never run `agent-lock approve` or `dcg allow-once`.
    When unsure which kind a block is, treat it as a real block.
    In auto mode a classifier block is a real block: report it, do not rephrase the command.
  - Before handing the owner a command to type, check that he has to: dry-run the plain form (`printf '%s' '<command>' | dcg test --stdin`, which runs nothing), and remember that an `ask` rule only prompts him when you run the command yourself.
  - Shell habits the guard blocks, and what to do instead:
    - Scripts: write them with Write to a scratchpad file and run `python3 -I <file>`; never pipe a heredoc into an interpreter or shell.
    - Shell variables: run no program, path, redirect or loop through one, because they cause permission prompts the owner does not want. Write paths out in full, or put the steps in a script file and run that.
    - Source edits: use Edit, never `sed -i` or `python3 -c`.
    - Waiting: a background run and its notification, or a monitor with an until-loop; never `sleep N` and then read output.
    - Restoring a file from git (`git checkout -- <file>`, `git restore`): ask the owner, or redo the change with Edit.
- Repositories are in two tiers, and a repo says which in one line of its own AGENTS.md or CLAUDE.md (`Tier: production`); no line means Personal.
  Personal: commit, push a branch, open the pull request, squash-merge it once required checks pass, and publish a Dev-channel build from the default branch; stable and beta releases still wait for the owner.
  Production (real users, clients or money): the same up to the pull request, then stop; merging, deploying to the live site, changing a live database, DNS or email, and messaging real people each wait for the owner's own message asking for that action.
  The Production list in `autoMode` in `~/.claude/settings.json` is the authority, and delete, secret and release rules are the same in both tiers.
- Cloudflare (connector or `wrangler`): anything that deletes or cannot be undone (a Worker, a Durable Object class or its data, a KV namespace, an R2 bucket or objects, a D1 database or table, a DNS record, an Access policy, an email route) needs the owner's word for that specific thing.
  Export stored data first where an export exists.
  The guard asks before these: a subagent's prompt goes to the owner's main session and waits for his answer, and a headless run (`-p`, no one to answer) gets a refusal to report, not to work around. (Playbook: `cloudflare-access`.)

## Maintaining this file

Keep this file for knowledge useful to almost every future agent session.
A procedure with a clear trigger belongs in a playbook (`~/.agents/skills/`), not here; a narrow rule with no trigger gets deleted.
Do not repeat what a codebase already shows; point to the authoritative file or command instead.
Prefer rewriting or pruning existing entries over appending new ones.
