# Bolognesa: shared instructions

A Phoenix web application for learning and home use. Bolognesa's decisions and conventions govern the project. Superpowers and other tools can help with the process, but they must store their artifacts within this repository's structure and respect the user's instructions.

## Session continuity

- At the start, read the [README](README.md), relevant GitHub issues and milestones, and applicable conventions. Inspect Git and preserve others' changes.
- Choose a bounded task with acceptance criteria; read the relevant [decisions](docs/decisions/README.md) and conventions. Check the code before assuming a feature exists.
- After significant work, run `sh scripts/dev/local.sh test` and the relevant checks; fix failures and record actual verification, blockers, and the next step in the relevant issue or pull request. Do not claim deployment or device compatibility without evidence.
- In the same pull request as a change users or operators would notice, add a line under `[Unreleased]` in [CHANGELOG.md](CHANGELOG.md), following the [documentation convention](docs/conventions/documentation.md). CI fails `feat`, `fix`, and `perf` pull requests without one, unless they carry the `no-changelog` label. Use that label only for changes nobody would notice, and say why in the pull request.
- If work remains incomplete, record the files or branch, pending steps, failed command, and reproducible symptoms in the relevant issue or pull request. Do not store credentials or private media inventories.
- Mark a milestone complete only when its acceptance criteria in GitHub are met. Avoid empty plans or speculative implementations.

## Local development

- For development that needs a running application, use the native setup described in [CONTRIBUTING](CONTRIBUTING.md#native-development). Run `sh scripts/dev/local.sh setup` once per worktree and `sh scripts/dev/local.sh server` when needed. Each worktree uses its own development and test databases and port. Do not start Docker automatically.
- When investigating the running application, use the configured `bolognesa_tidewave` MCP server when available for runtime, log, database, and source information. Its tools require the port reported by `sh scripts/dev/local.sh info`. Confirm it points to this development instance before relying on its results. A new worktree needs `setup` before its MCP proxy can load; reconnect or start a new session after setup if necessary. If MCP tools are unavailable, continue with other project tools and report the limitation.
- Run project checks with `sh scripts/dev/local.sh test`. Preserve existing Docker volumes and do not enable Tidewave in production.

## Documentation organization

Consult [docs/README.md](docs/README.md) and follow the [documentation convention](docs/conventions/documentation.md). Keep public content in English and free of private details. Track work and release scope in GitHub issues and milestones. When temporary work is finished, remove its notes or summarize lasting information in a convention or decision. Do not create directories for individual tools (except `docs/agents/`, see [Agent skills](#agent-skills)) or duplicate instructions in agent-specific files.

## Conventions by area

| Area | Reference |
| --- | --- |
| Elixir modules, public APIs, and Mix | [Elixir](docs/conventions/elixir.md) |
| Domain, application, persistence, integrations, and authorization | [Backend](docs/conventions/backend.md) |
| LiveViews, reducers, forms, and view state | [Frontend](docs/conventions/frontend.md) |
| Phoenix 1.8, HEEx, Ecto, Tailwind, hooks, and interaction | [Phoenix and UI](docs/conventions/phoenix.md) |
| Functional changes, tests, and refactors | [Testing](docs/conventions/testing.md) |
| Logs, errors, and background jobs | [Observability](docs/conventions/observability.md) |
| Project documentation | [Documentation](docs/conventions/documentation.md) |

Read all applicable conventions before modifying an area.

## Agent skills

### Issue tracker

GitHub issues for `avillen/bolognesa`, via `gh`. See `docs/agents/issue-tracker.md`.

### Triage labels

`needs-triage`, `question` (needs-info), `ready-for-agent`, `ready-for-human`, and `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context; decisions live in `docs/decisions/`. See `docs/agents/domain.md`.

## Operations

Before deploying, read `make help` and the [shared deployment guide](deploy/compose/README.md). Configure the installation with `.env.deploy` and use `make deploy-release` for a published commit on `main`. Record the actual CI run, image digest, backup, and verification; preserve the project, data, and internal paths when updating.
