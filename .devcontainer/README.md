# Dev Container lifecycle scripts

The scripts in this directory manage development-tool setup inside the
project's Dev Container. They do not authenticate agent clients, provision
remote infrastructure, or manage the project's named volumes.

## Execution map

| Script | Invocation | Responsibility |
| --- | --- | --- |
| `post-create.sh` | Automatic `postCreateCommand` after creation or recreation | Prepare private-state mount points, install pinned support tools and current agent CLIs, and configure OpenSpec skill delivery |
| `check-agent-updates.sh` | Automatic `postStartCommand` on each normal start | Check the selected npm agent packages for updates and provide a non-blocking advisory |
| `update-agent-tools.sh` | Manual operator command | Apply targeted Codex, Claude Code, and Antigravity updates and print the resulting versions |
| `agent-tools.sh` | Sourced library; do not call directly | Keep the shared npm package list, Antigravity installer, and version-reporting functions in one place |

## Use cases

### Create or recreate the Dev Container

The Dev Container tooling calls `post-create.sh` automatically. It installs
Codex and Claude Code from their current npm `latest` dist-tags and installs
Antigravity with Google's official native installer. OpenSpec and
markdownlint-cli2 use the versions pinned in the script.

The script also prepares the private state paths backed by the Compose named
volumes:

- `/home/vscode/.codex`
- `/home/vscode/.claude`
- `/home/vscode/.gemini`

Do not use `docker compose down -v` during routine recreation because that
deletes these named volumes.

### Start an existing container

The Dev Container tooling calls `check-agent-updates.sh` automatically. No
output means the selected npm agent clients are current. When updates exist,
the advisory shows npm's version table and the manual updater command. A
registry or network failure produces a warning but does not prevent startup.

The advisory covers Codex and Claude Code because they are npm packages.
Antigravity is refreshed only through the manual updater.

### Apply agent CLI updates

Run the updater from the repository root inside the Dev Container:

```bash
bash .devcontainer/update-agent-tools.sh
```

The command performs targeted global npm updates for Codex and Claude Code,
reruns the official Antigravity installer, and prints all three versions. It is
safe to rerun and does not update pinned OpenSpec or markdownlint-cli2.

Restart an already-running client after a successful update. Authentication
remains interactive and is never performed by these scripts.

### Diagnose or extend the lifecycle

Use `agent-tools.sh` as the single source for the selected npm packages and
Antigravity installation behavior. The other scripts source it so install,
check, and update operations cannot silently drift to different package lists.

After modifying any lifecycle script, run:

```bash
scripts/validate.sh
```

When installer behavior, mounts, or lifecycle hooks change, also recreate the
Dev Container without deleting volumes and repeat the runtime persistence and
version checks.
