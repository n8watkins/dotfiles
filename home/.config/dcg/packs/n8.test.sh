#!/usr/bin/env bash
# Tests for dcg with this repo's config, allowlist and n8 pack, through the same
# path Claude Code uses: a PreToolUse payload on stdin, in bypass mode.
# Run: home/.config/dcg/packs/n8.test.sh   (needs dcg on PATH or DCG_BIN)
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)" # home/.config/dcg
dcg="${DCG_BIN:-$(command -v dcg)}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/dcg/packs"
sed "s#~/.config/dcg/packs/\*.yaml#$here/packs/*.yaml#" "$here/config.toml" >"$tmp/dcg/config.toml"
cp "$here/allowlist.toml" "$tmp/dcg/allowlist.toml"
export XDG_CONFIG_HOME="$tmp" DCG_CONFIG="$tmp/dcg/config.toml" DCG_HISTORY_DISABLED=1 HOME="$tmp"

"$dcg" pack validate "$here/packs/n8.yaml" >/dev/null 2>&1 || { echo "FAIL: n8.yaml does not validate"; exit 1; }

fail=0 n=0
decide() { # decide <tool> <command> -> deny | allow
  local out
  out="$(jq -nc --arg t "$1" --arg c "$2" '{session_id:"test",cwd:"/home/u/p",hook_event_name:"PreToolUse",tool_name:$t,tool_input:{command:$c},tool_use_id:"t1",permission_mode:"bypassPermissions"}' |
    "$dcg" 2>/dev/null)" || true
  if [ -n "$out" ] && [ "$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // empty')" = deny ]; then
    echo deny
  else
    echo allow
  fi
}
expect() { # expect deny|allow <command>
  n=$((n + 1))
  local got; got="$(decide Bash "$2")"
  if [ "$got" != "$1" ]; then fail=$((fail + 1)); echo "FAIL: expected $1, got $got: $2"; fi
}

# n8 pack: D1.
expect deny  'npx wrangler d1 execute app-db --remote --command "DROP TABLE users"'
expect deny  'npx wrangler d1 execute app-db --remote --command "DELETE FROM users"'
expect deny  'npx wrangler d1 execute app-db --remote --command "delete from users where id = 1"'
expect deny  'wrangler d1 execute app-db --command="TRUNCATE users"'
expect deny  'npx wrangler d1 execute app-db --remote --file ./scripts/cleanup.sql'
expect deny  'npx wrangler d1 time-travel restore app-db --timestamp 1731100000'
expect allow 'npx wrangler d1 execute app-db --local --command "DELETE FROM users"'
expect allow 'npx wrangler d1 execute app-db --remote --command "SELECT count(*) FROM users"'
expect allow 'npx wrangler d1 execute app-db --local --file ./seed.sql'
expect allow 'npx wrangler d1 migrations apply app-db --remote'
expect allow 'npx wrangler d1 time-travel info app-db'
# dcg's own packs, enabled in config.toml.
expect deny  'npx wrangler d1 delete app-db'
expect deny  'wrangler r2 bucket delete uploads'
expect deny  'npx wrangler delete'
expect deny  'supabase db reset'
# Turso.
expect deny  'turso db shell app-db "DROP TABLE users"'
expect deny  "turso db shell app-db 'delete from sessions'"
expect deny  'turso db shell app-db < wipe.sql'
expect deny  'turso db destroy app-db'
expect deny  'turso db destroy app-db --yes'
expect deny  'turso group destroy default'
expect allow 'turso db shell app-db "SELECT * FROM users LIMIT 5"'
expect allow 'turso db list'
expect allow 'turso db create app-db-preview'
# Drizzle and Prisma.
expect deny  'npx drizzle-kit push'
expect deny  'pnpm drizzle-kit push --force'
expect deny  'npx drizzle-kit drop'
expect deny  'npx prisma migrate reset --force'
expect deny  'npx prisma db push --force-reset'
expect deny  'npx prisma db push --accept-data-loss'
expect allow 'npx drizzle-kit generate'
expect allow 'npx drizzle-kit migrate'
expect allow 'npx prisma migrate deploy'
expect allow 'npx prisma generate'
expect allow 'npx prisma db push'
# Vercel.
expect deny  'vercel remove my-app --yes'
expect deny  'vercel rm my-app'
expect deny  'vercel project rm my-app'
expect deny  'vercel env rm DATABASE_URL production'
expect deny  'vercel domains rm example.com'
expect allow 'vercel deploy --prod'
expect allow 'vercel env ls'
expect allow 'vercel ls'
# An agent may not lift a block itself.
expect deny  'dcg allow-once 123456'
expect deny  'dcg allowlist add core.git:reset-hard -r because'
expect deny  'dcg uninstall'
expect deny  'agent-lock approve'
expect allow 'agent-lock check'
expect allow 'dcg test "git status"'
expect allow 'dcg explain -- "git status"'
# Wrappers and chains are seen through.
expect deny  'cd app && npx drizzle-kit push'
expect deny  'bash -c "turso db destroy app-db"'
expect deny  'sudo vercel remove my-app'
# Text that only mentions a command does not run it.
expect allow 'git commit -m "docs: never run drizzle-kit push or turso db destroy"'
expect allow 'gh pr create --title "x" --body "blocks vercel remove and DROP TABLE"'
expect allow 'grep -rn "drizzle-kit push" docs/'
# Core packs, with the allowlist.
expect deny  'git reset --hard'
expect deny  'git push origin main --force'
expect deny  'rm -rf ~/projects/app'
expect deny  'rm -rf src'
expect allow 'git branch -D feat/old-branch'
expect allow 'rm -rf node_modules'
expect allow 'rm -rf ./dist .next'
expect allow 'rm -rf /tmp/claude-1000/scratch/build'
# Agent scratch on the Windows drive: only paths strictly inside it.
expect allow 'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse-main'
expect allow 'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse-main/release /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse-shots/'
expect deny  'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch'
expect deny  'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/'
expect deny  'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/../Programs'
expect deny  'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse/../../Programs'
expect deny  'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/.hidden'
expect deny  'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/*'
expect deny  'rm -rf /mnt/c/Users/natha/AppData/Local/Programs/Pulse'
expect deny  'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse-main /mnt/c/Users/natha/Downloads'
expect deny  'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch-other/x'
expect deny  'rm -rf "/mnt/c/Users/natha/AppData/Local/agent-scratch/$d"'
# The same delete inside a longer command (config.toml exemption, 2026-12-07).
expect allow 'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse-main'
expect allow 'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse-main; ls /mnt/c/Users/natha/AppData/Local/agent-scratch'
expect allow 'rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse-main/target && echo done'
expect allow 'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/a /mnt/c/Users/natha/AppData/Local/agent-scratch/b'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/../Programs'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse/../../Programs'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/.hidden'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/*'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse/*'
expect deny  'cd /tmp && rm -rf "/mnt/c/Users/natha/AppData/Local/agent-scratch/$d"'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch/pulse-main /mnt/c/Users/natha/Downloads'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/agent-scratch-other/x'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/Documents'
expect deny  'cd /tmp && rm -rf /mnt/c/Users/natha/AppData/Local/Programs/Pulse'

# Three small cleanups (allowlist, 2026-12-07).
# 1. Dropping one stash.
expect allow 'git stash drop'
expect allow "git stash drop 'stash@{1}'"
expect allow 'git -C ~/projects/wren stash drop'
expect allow 'cd ~/projects/x && git stash drop'
expect deny  'git stash clear'
expect deny  'git stash drop && git reset --hard'
# 2. The node_modules link inside an agent worktree.
expect allow 'unlink /home/natkins/worktrees/portfolio-rank-fix-x/node_modules'
expect allow 'unlink ~/worktrees/portfolio-rank-fix-x/packages/web/node_modules'
expect allow 'unlink /home/natkins/n8builds/worktrees/pf-x/node_modules'
expect deny  'unlink node_modules'
expect deny  'unlink /home/natkins/worktrees/node_modules'
expect deny  'unlink /home/natkins/worktrees/portfolio-rank-fix-x/src/app.ts'
expect deny  'unlink /home/natkins/worktrees/../projects/x/node_modules'
expect deny  'unlink /home/natkins/projects/x/node_modules'
expect deny  'unlink ~/projects/x'
expect deny  'unlink "/home/natkins/worktrees/$w/node_modules"'
expect deny  'unlink /home/natkins/worktrees/a/node_modules; rm -rf ~/projects'
# 3. A restore from the agent trash, only with mv -n.
expect allow 'mv -n /home/natkins/.local/share/agent-trash/2026-11-25/home/natkins/projects/x/scripts/tmp.mjs scripts/tmp.mjs'
expect allow 'mv -n ~/.local/share/agent-trash/2026-11-25/home/natkins/projects/x/a.txt /home/natkins/projects/x/a.txt'
expect deny  'mv /home/natkins/.local/share/agent-trash/2026-11-25/home/natkins/projects/x/a.txt a.txt'
expect deny  'mv -f /home/natkins/.local/share/agent-trash/2026-11-25/a.txt a.txt'
expect deny  'mv -n /home/natkins/projects/x/a.txt /home/natkins/.local/share/agent-trash/2026-11-25/a.txt'
expect deny  'mv -n /home/natkins/.local/share/agent-trash/2026-11-25/../../../projects/x /tmp/x'
expect deny  'mv -n /home/natkins/.local/share/agent-trash/2026-11-25/a.txt ~/.bashrc'
expect deny  'mv -n /home/natkins/.local/share/agent-trash/2026-11-25/a.txt /etc/passwd'
expect deny  'mv -n /home/natkins/.local/share/agent-trash/2026-11-25/a.txt /home/natkins/projects/x/../../.ssh/config'
expect deny  'mv -n "/home/natkins/.local/share/agent-trash/2026-11-25/$f" a.txt'
expect deny  'mv -n /home/natkins/.local/share/agent-trash/2026-11-25/a.txt a.txt && rm -rf ~/projects'
expect deny  'git checkout -- src/app.ts'
expect deny  'git update-ref -d refs/heads/main'

# False alarms from 2026-11-10, now passing (owner, 2026-11-10).
# 1. Heredoc text naming Windows launchers, written to a file or held in a
#    Python string, is not run. (A Python file edit whose strings dcg cannot
#    parse still blocks; agents use the Edit tool for those, see AGENTS.md.)
expect allow $'cat > notes.md <<\'EOF\'\nRun cmd.exe /c dir or powershell.exe -NoProfile -Command Get-Date.\nEOF'
expect allow $'python3 - <<\'EOF\'\nfrom pathlib import Path\nPath("notes.md").write_text("run cmd.exe /c dir or powershell.exe -NoProfile")\nEOF'
# 2. Text that only mentions agent-lock approve or dcg allow-once.
expect allow $'python3 -I - x.html <<\'EOF\'\ns = open("x.html").read()\ns = s.replace("a", "<li>Never run agent-lock approve yourself; the owner does.</li>")\nopen("x.html", "w").write(s)\nEOF'
expect allow $'cat > notes.md <<\'EOF\'\nThe owner runs agent-lock approve, or dcg allow-once with the code.\nEOF'
expect allow 'codex exec "Run exactly this, then report: dcg test git status. Do not run dcg allow-once."'
expect allow "gh pr create --title x --body 'agent-lock reports it; the owner runs agent-lock approve'"
# 3. Build caches, in a worktree by full path or by name inside a longer command.
expect allow 'rm -rf .next && npm run build'
expect allow 'cd ~/n8builds/worktrees/app && rm -rf .next node_modules/.cache && npm test'
expect allow 'rm -rf ./node_modules/.cache'
expect allow 'rm -rf playwright-report test-results coverage'
expect allow 'rm -rf ~/n8builds/worktrees/app/.next'
expect allow 'rm -rf ~/n8builds/worktrees/app/apps/web/.next ~/n8builds/worktrees/app/.turbo'
expect allow 'rm -rf ~/worktrees/dotfiles-x/dist ~/worktrees/dotfiles-x/test-results'
expect allow 'rm -r ~/worktrees/dotfiles-x/coverage'
# 6. git mv of a loop variable to a literal folder.
expect allow 'for f in public/builds/dev-portfolio/*; do git mv "$f" public/builds/portfolio/; done'
expect allow 'git mv "$f" docs/'
# Still blocked: real deletes, and the commands that lift a block.
expect deny  'rm -rf ~'
expect deny  'rm -rf .next src'
expect deny  'rm -rf .next && rm -rf src'
expect deny  'cd ~/n8builds/worktrees/app && rm -rf src'
expect deny  'rm -rf ~/n8builds/worktrees/app'
expect deny  'rm -rf ~/n8builds/worktrees/app/src'
expect deny  'rm -rf ~/n8builds/worktrees/*'
expect deny  'rm -rf ~/n8builds/worktrees/*/.next'
expect deny  'rm -rf ~/n8builds/worktrees/app/.next/..'
expect deny  'rm -rf ~/n8builds/worktrees/app/../../projects'
expect deny  'rm -rf ~/n8builds/worktrees/app/.next/../src'
expect deny  'rm -rf ~/projects/app/.next'
expect deny  'rm -rf ~/n8builds/app/dist'
expect deny  'rm -rf .next/../..'
expect deny  'rm -r src'
expect deny  'git push --force origin main'
expect deny  'for f in $(ls); do git mv "$f" docs/; done; rm -rf src'
expect deny  'git mv "$f" docs/ && git reset --hard'
expect deny  $'bash <<\'EOF\'\necho "$(foo\nrm -rf ~/projects\nEOF'
expect deny  $'python3 - <<\'EOF\'\nimport os\nos.system("rm -rf ~/projects")\nEOF'
expect deny  $'cat > x.sh <<\'EOF\'\nrm -rf ~/projects\nEOF\nbash x.sh'
expect deny  'cd /tmp && agent-lock approve'
expect deny  '~/.local/bin/agent-lock approve'
expect deny  'sudo agent-lock approve'
expect deny  'timeout 5 agent-lock approve'
expect deny  'x=$(agent-lock approve)'
expect deny  'echo `agent-lock approve`'
expect deny  '(agent-lock approve)'
expect deny  '{ agent-lock approve; }'
expect deny  'if true; then agent-lock approve; fi'
expect deny  'for i in 1; do agent-lock approve; done'
expect deny  "bash -c 'agent-lock approve'"
expect deny  $'bash <<\'EOF\'\nagent-lock approve\nEOF'
expect deny  $'python3 - <<\'EOF\'\nimport subprocess\nsubprocess.run(["agent-lock", "approve"])\nEOF'
expect deny  'echo y | xargs agent-lock approve'
expect deny  'find . -maxdepth 0 -exec agent-lock approve \;'
expect deny  "pwsh -c 'wsl agent-lock approve'"
expect deny  "agent-lock 'approve'"
expect deny  $'x=1\nagent-lock approve'
expect deny  '(dcg allow-once 1)'
expect deny  'echo 1 | xargs dcg allow-once'
expect deny  "python3 -c \"import os; os.system('dcg allow-once 1')\""
expect deny  'dcg allowlist add-command "git reset --hard"'
# Method blocks that stay: a redirect to a path built from a variable at run
# time. Agents write to a literal scratchpad path instead (AGENTS.md).
expect deny  'log="$SCRATCH/test.log"; npm test > "$log" 2>&1'
expect allow 'npm test > /tmp/claude-1000/scratchpad/test.log 2>&1'

# GitHub: the deletes the owner confirms are left to settings.json ask rules
# and confirm-destructive-git.sh; dcg blocks the rest.
expect allow 'gh repo delete n8watkins/app --yes'
expect allow 'gh repo archive n8watkins/app --yes'
expect allow 'gh secret delete API_KEY -R n8watkins/app'
expect allow 'gh api -X DELETE repos/n8watkins/app/git/refs/heads/feat/old'
expect allow 'gh api repos/n8watkins/app/git/refs/heads/feat-old --method DELETE'
expect allow 'gh run cancel 123'
expect deny  'gh api -X DELETE repos/n8watkins/app'
expect deny  'gh api -X DELETE repos/n8watkins/app/releases/1'
expect deny  'gh api -X DELETE repos/n8watkins/app/git/refs/heads/x; gh api -X DELETE repos/n8watkins/app'
expect deny  'gh release delete v1.0.0 --yes'
expect deny  'npm unpublish my-package@1.0.0'
expect deny  'pnpm unpublish my-package --force'
expect allow 'npm deprecate my-package@1.0.0 "use 1.0.1"'
expect allow 'uv pip uninstall old-tool'
expect allow 'npm uninstall left-pad'
# The release gate (owner, 2026-12-07: "harden guard"). 1. Approving or
# rejecting a waiting deployment, or changing an environment or ruleset,
# through GraphQL: any quoting, argument order, letter case and wrapper.
q='mutation{approveDeployments(input:{workflowRunId:"WFR_1",environmentIds:["EN_1"],comment:"ok"}){deployments{id}}}'
expect deny  "gh api graphql -f query='$q'"
expect deny  "gh api graphql -F query='$q'"
expect deny  "gh api graphql --field query='$q'"
expect deny  "gh api graphql --raw-field=query='$q'"
expect deny  "gh api graphql -fquery='$q'"
expect deny  "gh api -f query='$q' graphql"
expect deny  'gh api graphql -f "query=mutation{approveDeployments(input:{workflowRunId:\"WFR_1\"}){clientMutationId}}"'
expect deny  $'gh api graphql -f query=\'mutation {\n  rejectDeployments(input: {workflowRunId: "WFR_1", environmentIds: ["EN_1"]}) { clientMutationId }\n}\''
expect deny  "gh api graphql -f query='mutation{APPROVEDEPLOYMENTS(input:{})}'"
expect deny  "gh api graphql --jq '.a|.b' -f query='$q'"
expect deny  "gh api graphql -f query='mutation{updateEnvironment(input:{environmentId:\"E\",reviewers:[]}){clientMutationId}}'"
expect deny  "gh api graphql -f query='mutation{deleteRepositoryRuleset(input:{repositoryRulesetId:\"R\"}){clientMutationId}}'"
expect deny  "cd /tmp && gh api graphql -f query='$q'"
expect deny  "sudo gh api graphql -f query='$q'"
expect deny  "timeout 5 gh api graphql -f query='$q'"
expect deny  "(gh api graphql -f query='$q')"
expect deny  "x=\$(gh api graphql -f query='$q')"
expect deny  "echo \`gh api graphql -f query='mutation{approveDeployments}'\`"
expect deny  "bash -c \"gh api graphql -f query='mutation{approveDeployments}'\""
expect deny  $'bash <<\'EOF\'\ngh api graphql -f query=\'mutation{approveDeployments}\'\nEOF'
expect deny  $'python3 - <<\'EOF\'\nimport subprocess\nsubprocess.run(["gh", "api", "graphql", "-f", "query=mutation{approveDeployments}"])\nEOF'
expect deny  "echo 1 | xargs gh api graphql -f query='$q'"
expect deny  "/usr/bin/gh api graphql -f query='$q'"
expect deny  "\"gh\" 'api' graphql -f query='$q'"
expect deny  $'x=1\ngh api graphql -f query=\'mutation{approveDeployments}\''
# 2. Writing a release through the REST API: an explicit method other than
# GET, or fields and --input without -X GET (gh sends a POST), and any call to
# uploads.github.com.
expect deny  'gh api repos/n8watkins/scribe/releases/123 -X PATCH -f prerelease=true'
expect deny  'gh api -X PATCH repos/n8watkins/scribe/releases/123 -f prerelease=true'
expect deny  'gh api --method=PATCH repos/n8watkins/scribe/releases/123'
expect deny  'gh api --method PUT /repos/n8watkins/scribe/releases/123'
expect deny  'gh api -XPATCH repos/n8watkins/scribe/releases/123'
expect deny  'gh api -X patch repos/n8watkins/scribe/releases/123'
expect deny  'gh api -X "PATCH" "repos/n8watkins/scribe/releases/123"'
expect deny  'gh api repos/n8watkins/scribe/releases -f tag_name=v9.9.9'
expect deny  'gh api repos/n8watkins/scribe/releases -F draft=false -f tag_name=v1'
expect deny  'gh api repos/{owner}/{repo}/releases --input rel.json'
expect deny  'gh api repos/n8watkins/scribe/releases/1 -fprerelease=true'
expect deny  'gh api repos/n8watkins/scribe/releases/1 --raw-field=prerelease=true'
expect deny  'gh api -X DELETE repos/n8watkins/scribe/releases/assets/456'
expect deny  'gh api -X PATCH repos/n8watkins/scribe/releases/assets/456 -f name=x'
expect deny  'gh api -X DELETE repos/n8watkins/scribe/releases/tags/v1.0.0'
expect deny  'gh api https://api.github.com/repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true'
expect deny  "gh api repos/n8watkins/scribe/releases/1 --jq '.|.' -X PATCH -f draft=true"
expect deny  "gh api 'https://uploads.github.com/repos/n8watkins/scribe/releases/1/assets?name=x.zip' --input x.zip"
expect deny  'gh api --hostname uploads.github.com repos/n8watkins/scribe/releases/1/assets --input x.zip'
expect deny  'cd x && gh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true'
expect deny  'sudo gh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true'
expect deny  'timeout 9 gh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true'
expect deny  "bash -c 'gh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true'"
expect deny  'echo 1 | xargs gh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true'
expect deny  'x=$(gh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true)'
expect deny  '/usr/bin/gh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true'
expect deny  "\"gh\" 'api' repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true"
expect deny  $'x=1\ngh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true'
expect deny  $'bash <<\'EOF\'\ngh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true\nEOF'
expect deny  $'python3 - <<\'EOF\'\nimport os\nos.system("gh api repos/n8watkins/scribe/releases/1 -X PATCH -f draft=true")\nEOF'
# Reads, other API writes and text that only mentions them stay allowed. A
# query from a file or stdin is left to confirm-destructive-git.sh, which reads it.
expect allow "gh api graphql -f query='query{viewer{login}}'"
expect allow "gh api graphql -f query='mutation(\$id:ID!){resolveReviewThread(input:{threadId:\$id}){thread{id}}}' -f id=T_1"
expect allow "gh api graphql -f query='mutation(\$id:ID!){enablePullRequestAutoMerge(input:{pullRequestId:\$id}){clientMutationId}}' -f id=PR_1"
expect allow 'gh api repos/n8watkins/scribe/releases'
expect allow 'gh api repos/n8watkins/scribe/releases/latest --jq .tag_name'
expect allow "gh api repos/n8watkins/scribe/releases --jq '.[] | select(.prerelease) | .tag_name'"
expect allow 'gh api -X GET repos/n8watkins/scribe/releases -f per_page=100'
expect allow 'gh api repos/n8watkins/scribe/releases -F per_page=5 --method GET'
expect allow 'gh api repos/n8watkins/scribe/releases/tags/v1.0.0'
expect allow "gh api repos/n8watkins/scribe/releases/assets/456 -H 'Accept: application/octet-stream' > /tmp/claude-1000/scratchpad/x.zip"
expect allow 'gh api --paginate repos/n8watkins/scribe/releases'
expect allow 'gh release view v1.0.0 -R n8watkins/scribe'
expect allow 'gh api repos/n8watkins/scribe/pulls -f title=x -f head=a -f base=main'
expect allow "gh api -X PATCH repos/n8watkins/scribe/pulls/1 -f body='see the releases page'"
expect allow 'gh api repos/n8watkins/scribe/releases; echo -X PATCH'
expect allow "gh api graphql -f query='query{viewer{login}}' && git commit -m 'deny approveDeployments'"
expect allow 'git commit -m "fix(guard): deny gh api graphql approveDeployments and gh api -X PATCH repos/o/r/releases/1"'
expect allow 'gh pr create --title x --body "agents cannot run gh api graphql with approveDeployments or upload to uploads.github.com"'
expect allow 'grep -rn approveDeployments docs/'
expect allow "rg 'uploads.github.com' docs/"
expect allow $'cat > notes.md <<\'EOF\'\ngh api graphql -f query=\'mutation{approveDeployments}\'\nEOF'

# Everyday commands stay allowed.
expect allow 'git status'
expect allow 'npm run build'
expect allow 'git push -u origin feat/x'

# Codex gets the same decision (dcg detects it from turn_id).
n=$((n + 1))
out="$(jq -nc '{session_id:"s",turn_id:"turn-1",cwd:"/home/u/p",hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:"turso db destroy app-db"},tool_use_id:"t1"}' | "$dcg" 2>/dev/null || true)"
if [ "$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // empty')" != deny ]; then
  fail=$((fail + 1)); echo "FAIL: Codex payload not denied"
fi
# The denial tells the agent to ask the owner.
n=$((n + 1))
reason="$(jq -nc '{session_id:"s",cwd:"/",hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:"npx drizzle-kit push"},tool_use_id:"t1",permission_mode:"bypassPermissions"}' | "$dcg" 2>/dev/null | jq -r '.hookSpecificOutput.permissionDecisionReason')"
case "$reason" in *"ask the owner"*) ;; *) fail=$((fail + 1)); echo "FAIL: denial does not tell the agent to ask the owner";; esac

echo "$((n - fail))/$n passed"
[ "$fail" -eq 0 ]
