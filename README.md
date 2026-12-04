# Limitless

> A Home Manager module for a ready-to-use OpenCode 2 workspace.

Limitless packages the stock [OpenCode `2.4.4` release](https://github.com/anomalyco/opencode/releases/tag/v2.4.4)
without CLI patches. It supplies coding agents, artifact and source-research tools,
and optional direct MCP connections. OpenCode owns service discovery, OAuth
credentials, Code Mode, and native notification delivery. Home Manager owns
packages and non-secret configuration, with optional Linux service supervision.

## Use it

```nix
{
  inputs.limitless.url = "github:your-org/limitless";

  outputs = { home-manager, limitless, ... }: {
    homeConfigurations.me = home-manager.lib.homeManagerConfiguration {
      modules = [
        limitless.homeModules.default
        { programs.limitless.enable = true; }
      ];
    };
  };
}
```

Run `opencode`, or its `oc` shell alias, from a project. It discovers or starts
its native background service. Connect model providers through `/connect`.

Limitless disables OpenCode's built-in browser plugin (`opencode.browser`) and
T3 Code's preview browser tools. Enable [browse](#browse) for browser access.

## Included capabilities

- **Agents:** `limitless` for design and implementation, with Research for source
  discovery, Oracle for technical and design judgment, and Worker for delegated
  execution; and `review`, which owns design review and test-suite verification
  in one session and delivers an approved or failed verdict.
- **Clients:** an optional supervised [T3 Code](#t3-code) environment served by
  the native OpenCode service, plus opt-in [desktop apps](#desktop-clients) for
  OpenCode and T3 Code.
- **Skills:** `repository-setup` for parallel worktrees, `commit-and-pr` for
  convention-following commits and PR delivery through green CI, and `review-pr`
  for independent PR reviews in native OpenCode sessions.
- **Artifacts:** project-scoped folders under `.limitless/artifacts/`.
- **Source research:** optional guarded GitHub checkouts under `.limitless/repos/`.
- **Service integrations:** optional Atlassian, Notion, Slack, Google Drive and Docs, Sentry, Linear, and GitHub
  MCP presets with account-specific connection names and audited reads for Research.
- **Browser:** an optional [browse](#browse) connection to a paired local browser.
- **Anthropic subscription authentication:** a pinned Claude Pro/Max plugin.
- **Git hygiene:** `.limitless/` is globally ignored by default.

The `limitless` server plugin exposes `artifact_create` and `artifact_list` directly with `codemode = false`.
Enabling `github.enable` adds `github_clone`; disabling it removes that tool even
when repository access remains configured. MCP tools use
OpenCode's native Code Mode. Every Limitless tool resolves the invoking session's
`location.directory` as its project root.

## MCP connections

Each entry names one connection. Enable only the services you use:

```nix
programs.limitless.mcp.servers = {
  atlassian.preset = "atlassian";
  notion-work.preset = "notion";
  notion-personal.preset = "notion";
  sentry.preset = "sentry";
  linear.preset = "linear";
};
```

After applying Home Manager, run `/mcps`, select each connection, and sign in.
Connections are ready only when OpenCode reports them as connected. Notion work
and personal entries have separate OAuth identities even though their URLs match;
authorize the intended workspace for each. Renaming a connection creates a new
credential identity. Token refresh and OAuth state belong to OpenCode.

For a remote OpenCode host, if the browser cannot reach the OAuth loopback
callback after sign-in, paste the callback URL into OpenCode's waiting sign-in
prompt, not into chat. Authorize on each OpenCode server that uses the connection;
do not copy its OAuth state between hosts.

`settings` overlays the preset using native OpenCode V2 server fields. For example:

```nix
programs.limitless.mcp.servers.sentry = {
  preset = "sentry";
  settings.timeout.execution = 120000;
};
```

Set `settings.disabled = true` to retain a configured connection without connecting
it. Additional servers can use `programs.limitless.opencode.settings.mcp.servers`.
Use one configuration path per server name. Native-only servers receive the same
role-based permissions, with no automatic read exceptions for Research.

### Slack and Google Workspace authentication

Notion and Atlassian use OpenCode's default OAuth flow. Slack and Google need
a registered client. For example, in your host configuration:

```nix
programs.limitless.mcp.servers =
  let
    googleClient = {
      client_id = "{file:/run/agenix/google-mcp-client-id}";
      client_secret = "{file:/run/agenix/google-mcp-client-secret}";
    };
  in {
    slack-work = {
      preset = "slack";
      settings.oauth = {
        client_id = "{file:/run/agenix/slack-mcp-client-id}";
        client_secret = "{file:/run/agenix/slack-mcp-client-secret}";
        redirect_uri = "http://localhost:19876/callback";
      };
    };
    drive-work = { preset = "google-drive"; settings.oauth = googleClient; };
    docs-work = { preset = "google-docs"; settings.oauth = googleClient; };
  };
```

Use your actual Agenix paths. The OpenCode service user must be able to read
each decrypted file. `{file:...}` is resolved by OpenCode at runtime; never
read a credential into the Nix expression with `builtins.readFile`.

- **Slack:** Register an [internal Slack app](https://docs.slack.dev/ai/slack-mcp-server/developing/),
  enable **Slack Model Context Protocol (MCP) Server**, and configure the preset's
  **user** scopes (not bot scopes). [Slack does not support dynamic client registration](https://docs.slack.dev/ai/slack-mcp-server/#app-identity).
  To try the loopback example, use a dedicated app and enable
  [PKCE in OAuth & Permissions](https://docs.slack.dev/authentication/using-pkce/);
  Slack treats HTTP localhost as a desktop redirect only with this opt-in.
  It marks the app public and cannot be undone without Slack support. Register
  `http://localhost:19876/callback` exactly. The MCP authorization server
  advertises `client_secret_post`; keep the registered secret in Agenix.
  Confirm the grant and read a known conversation before relying on this setup.
  The preset requests channel and DM searches and history, not
  message sending. Your workspace may require app approval; Slack also requires
  [in-client consent for private DM search](https://docs.slack.dev/reference/scopes/search.read.im/).
  If Slack rejects that redirect or the token exchange, an [authorized user token
  from the MCP-enabled app](https://docs.slack.dev/ai/slack-mcp-server/developing/#mcp-call)
  can instead be supplied with `settings.oauth = false` and
  `settings.headers.Authorization = "Bearer {file:/run/agenix/slack-mcp-user-token}"`.
  OpenCode does not refresh a token supplied as a static header.
- **Google:** Follow [Google Workspace MCP setup](https://developers.google.com/workspace/guides/configure-mcp-servers)
  to enable the Drive and Docs APIs and both MCP services. Register a **Desktop app**
  OAuth client marked **Use this client for an AI-powered agent**. Reuse the
  client for both connections; authorize each by name. Drive requests
  `drive.readonly` to search and read and `drive.file` to create and manage
  app-authorized files. Docs requests `documents` to edit existing Google Docs
  where you have edit access. Neither requests Gmail or unrestricted Drive writes.
  Google can list tools before you're signed in: run `opencode mcp auth drive-work`
  and `opencode mcp auth docs-work`, then verify with a file you recognize.
  Sensitive actions can also require Google's interactive approval.

### GitHub authentication

The hosted GitHub server requires an explicitly configured registered OAuth client
or a PAT. Generic OAuth discovery alone is insufficient. For a registered client:

```nix
programs.limitless.mcp.servers.gh = {
  preset = "github";
  settings.oauth.client_id = "{env:GITHUB_MCP_CLIENT_ID}";
};
```

Include the native `oauth.client_secret` and callback settings when required by
your registered application. Alternatively, supply a PAT through the OpenCode
process environment:

```nix
programs.limitless.mcp.servers.gh = {
  preset = "github";
  settings = {
    oauth = false;
    headers.Authorization = "Bearer {env:GITHUB_MCP_TOKEN}";
  };
};
```

Keep token values out of Nix expressions and generated files. Ensure the credential
is available to the background service; exporting a variable in a new terminal
does not change an already-running service's environment. The preset enables
context, repository, issue, pull-request, and Actions toolsets. GitHub MCP
authentication is separate from Git clone/fetch/push credentials and the guarded
research clone configuration below. Limitless does not install `gh`.

Use `gh` or `github-mcp` as the connection name. The name `github` overlaps the
local `github_clone` tool. The module rejects overlapping tool namespaces and
account prefixes such as `notion` plus `notion_work`; use `notion-work` instead.

### Permissions and coverage

Tool access follows the agent's role:

| Agents | Access |
| --- | --- |
| `limitless` | Automatic approval for reads, writes, shell commands, and MCP tools by default. T3 access is limited to the thread's pull request links and watches and secret requests |
| `review` | The same local and MCP access as `limitless`, with only Research delegation allowed. Its instructions permit test-only changes and PR-scoped commits, pushes, verdict labels, a review comment, and draft status; production changes and description edits are excluded |
| `oracle` | Read/write MCP access; external mutations require explicit delegation of user-authorized actions. Shell and task-scoped edits; no T3 tools or subagents; deny questions, artifact creation, and session changes |
| `worker` | Read/write MCP access; external mutations require explicit delegation of user-authorized actions. Shell and edits for task execution; no T3 tools or subagents; deny questions, artifact creation, and session changes |
| `research` | Audited MCP reads and local source discovery; instructions require read-only work. No T3 tools or subagents; deny questions, artifact creation, and session changes |

Every agent except Research is a read/write agent. Research receives deny rules
for configured MCP namespaces with exact exceptions for audited read tools.
Other read tools such as web fetch and artifact listing inherit the global allow
rule.

The defaults do not prompt for sensitive-file reads or potentially destructive
shell commands. Shared instructions still require explicit user direction for
destructive work. Managed-checkout edits remain denied.

`readTools` replaces a preset's exact read-tool list for Research.
Add names only after checking their behavior and the authenticated catalog.
Wildcards are rejected. The optional `https://mcp.linear.app/mcp/readonly` endpoint
can further restrict a Linear connection at the server. Linear's read-tool list
is empty until verified names from an authenticated catalog are configured.

These rules control named-tool access. Shell commands can write files or call
services, and Code Mode's raw HTTP `fetch` can send write requests. Research
instructions forbid external mutations; Oracle and Worker require explicit
delegation of user-authorized writes. The primary agent owns implementation and
integration; the tool permissions do not provide a sandbox. Later project
configuration or agent definitions can override global permissions.
Project-local MCP additions need their own permission rules. A configured
server must be trusted to implement its advertised read operations correctly.

For T3's role-specific tool access and shared-service setup, see [T3 Code](#t3-code).

| Preset | Daily workflows | Coverage limits |
| --- | --- | --- |
| [Atlassian](https://support.atlassian.com/atlassian-ai-gateway/docs/supported-tools/) | Jira and Confluence search, reads, edits, comments, transitions | Organization policies and enabled tool groups determine access. Uses the v2 flat catalog. |
| [Notion](https://developers.notion.com/guides/mcp/mcp-supported-tools) | Pages, databases, comments, queries, uploads | Workers deployment and generic API administration are outside this preset. Tools can depend on plan. |
| [Slack](https://docs.slack.dev/ai/slack-mcp-server/) | Search and read channels, DMs, and group DMs as the signed-in user | No sending scope by default; Research has no Slack tools until names are verified after sign-in. |
| [Google Drive](https://developers.google.com/workspace/drive/api/reference/mcp) | Search, read, and create files and folders | Drive writes are limited to files authorized for the app. |
| [Google Docs](https://developers.google.com/workspace/docs/api/reference/mcp) | Read documents and edit their content | Create the file with Drive; use Docs to edit it. Sharing and organization policies still apply. |
| [Sentry](https://docs.sentry.io/product/sentry-mcp/) | Issues, events, traces, debugging | Release/symbol uploads and broad administration require dedicated tooling. Mixed-purpose catalog execution is unavailable to Research. |
| [Linear](https://linear.app/docs/mcp) | Issues, projects, comments | Exact read exceptions require authenticated discovery. |
| [GitHub](https://github.com/github/github-mcp-server) | Repositories, issues, PRs, reviews, Actions | Local Git and release uploads require separate tooling and authentication. |

Before relying on a new connection, verify account identity, a representative read,
an explicitly requested write, mutation denial in Research, and token
refresh. The repository checks generated configuration and policy behavior;
account entitlements and live upstream tool catalogs require this authenticated
verification.

## Browse

[browse](https://opencode.ai/product/browse) lets agents drive tabs in a
Chromium-family browser, with that profile's sign-ins, through the browse
extension. Limitless packages the pinned CLI and adds a `browse` MCP connection:

```nix
programs.limitless.mcp.browse.enable = true;
```

```text
OpenCode ── browse mcp ── relay (127.0.0.1:19988) ◀── extension ── browser tabs
```

OpenCode starts `browse mcp`, which starts the relay on demand. The relay drives
the browser only through the extension, which connects to it over the loopback
interface, so use a browser on the OpenCode host. Pair each browser profile once:

1. Install the [browse extension](https://chromewebstore.google.com/detail/mfnicocicmmlkpjnaffgihfjhdgjkdjg).
2. Run `browse pair`, then enter the printed code under the extension's
   **Options → advanced → Pairing code** and click **Connect**.
3. Confirm with `browse status`.

Skip the extension's install script and `browse install`: Nix owns the CLI and its
MCP entry, and self-updates are off. A running relay keeps its version, so run
`browse restart` after a Limitless update changes the browse version. The Chrome
Web Store updates the extension independently, so keep the Limitless pin current.
Research has no browse MCP tools.

## Configuration and layout

```text
opencode/                       # native profile: defaults, instructions, agents, and skills
plugins/
├── limitless/                  # core server plugin: tools and provider policy
└── anthropic-auth/             # third-party authentication plugin package and patches
clients/
├── t3/
│   ├── bridge/                 # standalone loopback proxy
│   ├── opencode-plugin/        # limitless.t3 server plugin: session policy and guidance
│   └── packaging/             # T3-specific integration, app packages, and checks
└── opencode-desktop/           # OpenCode Desktop packaging
nix/
├── modules/                    # Home Manager and nix-darwin composition
├── mcp-presets.nix             # first-party endpoints and audited read-tool names
├── packages/                   # stock OpenCode and browse, shared desktop launchers
├── lib/mk-opencode-plugin.nix  # shared hosted plugin builder
└── tests/                      # module and cross-subsystem checks
```

Native server settings go in `programs.limitless.opencode.settings`. Limitless
enforces the default agent, managed plugins, ordered permissions, generated MCP
policies, and the managed-checkout edit denial. Managed plugin directives disable
`opencode.browser` independently of agent and session permissions.
Set ordered rules through `opencode.permissions`, not `opencode.settings.permissions`.
Caller rules override the default edit allowance; managed-checkout edit and T3
namespace denials remain last. The profile installs `opencode.json`, `AGENTS.md`,
`agents/`, and `skills/` under `$XDG_CONFIG_HOME/opencode` (normally `~/.config/opencode`).
`opencode.extraAgentsFile` appends additional instructions.
`opencode.disableClaudeCode = true` wraps the executable with
`OPENCODE_DISABLE_CLAUDE_CODE=1`.

Native terminal settings go in `programs.limitless.opencode.cliSettings`. The
launcher supplies them through `OPENCODE_CLI_CONFIG_CONTENT`; declared values
override matching preferences in `~/.config/opencode/cli.json`. An explicitly
supplied `OPENCODE_CLI_CONFIG_CONTENT` replaces the generated override. Apply
Home Manager and relaunch the TUI after changing these Nix settings.

`skills.package` can supply your own skill directories; `skills.enable = false`
disables installation. The default package contains the skills from
`opencode/skills/`. `skills.extraDirectories` adds directories of `<name>/SKILL.md`
skills beside the package; a skill name defined twice fails the build. OpenCode's
built-in skills remain available.

## Agents and models

`limitless` is the primary user-facing agent and defaults to
`anthropic/claude-opus-5-5#xhigh`. Connect Anthropic through `/connect` to make
Opus available; OpenCode falls back to its default model when the agent's model
is unavailable. Existing sessions retain their selected model. Select a model in
OpenCode, or supply custom agent definitions through `programs.limitless.agents.package`.
Agent Markdown model fields take precedence over settings in the same configuration
directory, so `opencode.settings.agents.limitless.model` does not override the packaged default.

`review` is a second primary agent and uses `openai/gpt-6.2-astra#xhigh`.
Oracle uses `openai/gpt-6.2-astra#max`; Worker uses `openai/gpt-6.2-sol#max`; Research uses
`openai/gpt-6.2-sol#high`. Subagents keep the processing tier of their configured model.

OpenCode owns model availability, authentication, routing, pricing, and context
limits, which can vary with the catalog and account. Limitless does not override
the GPT-6.2 budgets.

Limitless owns delivery, integration, and final validation, and can delegate
implementation tasks to Worker.
Design is collaborative. Once approved, Limitless implements and validates the
changes, leaving them uncommitted by default. A pull request or **Direct**
(pushing, applying, or deploying without a PR) requires an explicit request.
Goals and explicit requirements stay with the user, while the
implementation approach can improve through engineering judgment and Oracle
consultation. For pull requests, Limitless explains meaningful departures in the
PR. The `commit-and-pr` skill commits by repository convention, runs local checks,
opens the PR, and watches CI and review comments, fixing failures until the PR is green.
Ask separately for a [PR review](#pull-request-review).

Research finds and synthesizes source evidence about existing behavior, documented
contracts, and recorded decisions, with precise references and explicit gaps.
Worker owns isolated, self-contained work that it can complete independently without
ongoing oversight; routine work stays with Limitless. It implements changes, validates
the result, and reports completed work, changed files or external actions, checks,
and remaining gaps. Its prompt describes its own role without naming other agents.
Oracle diagnoses difficult problems, resolves technical uncertainty, advises on
consequential architecture and maintainability, and reviews changes. Limitless can
investigate directly or consult Oracle when independent judgment is useful.
Limitless delegates through natural, outcome-focused requests, passing through explicit
requirements and leaving the approach to the helper. Any added restriction or required
step must be essential to the task, with a concrete reason for its necessity.
Oracle investigates directly and may recommend a separate investigation
to Limitless; none of its helpers starts subagents. For **Direct**, Oracle
reviews substantive completed changes unless the user skips review. Return to
that session to recheck fixes and open findings.

Oracle may make the changes needed for its assigned task, including source fixes.
The caller owns integration and final validation. Review changes tests only and
fails when a production correction is required.
The packaged global `opencode/AGENTS.md` tells agents to preserve others' changes
and unrelated work and coordinate when work overlaps. Research remains read-only.

The older `gpt-6-astra` and `gpt-6-astra-fast` models have explicit client budgets
of 872,000 context tokens and 288,000 input tokens. These overrides do not apply to
GPT-6.2. Reasoning variants and output limits come from the upstream catalog.

OpenAI models use native provider compaction for automatic and manual requests
by default. Configure `providers.openai.settings.compaction.type` through
`opencode.settings`; individual model settings can override the provider policy.

`providers.disabled` defaults to
`[ "google-vertex" "google-vertex-anthropic" ]` to avoid ambient Vertex selection.

### Pull request review

Ask for a PR review to use the packaged [`review-pr` skill](opencode/skills/review-pr/SKILL.md).
It starts a fresh `review` session on the host with the checkout, independent of
the authoring conversation. Git and GitHub CLI access are separate from OpenCode
provider credentials. Use a clean dedicated worktree or clone at the verified
GitHub head, with the current base available locally. Do not switch or reset the
author's checkout, rebase the PR, or run overlapping reviews of the same PR.

To start manually, run from that review checkout:

```sh
opencode run --agent review --title "Review $pr" \
  "Review $pr at head $head_sha and base $base_sha in this checkout."
```

Use the full GitHub URL for `pr`. The PR description supplies the intent and
accepted decisions, not the authoring transcript. Keep the checkout path and
the native session ID (`opencode session list --format json`). To recheck,
confirm the session is idle and still bound to that checkout, verify the new
head and base, then fast-forward the clean review checkout and send a recheck
prompt with `opencode run --session <id>`. If the session or checkout is
unavailable, or the branch was rewritten, start a fresh review using the
previous report as context. If the reviewer needs interactive input, open that
session in the TUI rather than auto-approving it.

One Astra xhigh session owns all three phases, the test changes, and the verdict.
Research supplies code, documentation, and citations for focused factual questions.
Review completes each phase's scoped assessment and outstanding research even after
finding a blocker, consolidates the findings, and records pass or fail. Only a pass
advances to the next phase; a failure proceeds to publication and the final report.

1. **Design.** Review judges whether the submitted implementation achieves its
   intent, fits the system, and has a clearly simpler shape that does the same job.
   Required production changes mean design failure, not permission to implement a
   repair. Optional improvements do not block approval. Missing material evidence
   blocks approval without establishing that the design is wrong.
2. **Testing.** Review audits the affected user paths, invariants, boundaries, and
   failure cases against existing coverage, then rewrites the smallest sufficient
   suite. It follows repository testing conventions, preserves distinct guarantees
   and useful integration coverage, removes redundancy, and fills consequential
   gaps. Removed tests' guarantees must remain covered or be deliberately retired
   by accepted intent.
3. **Verification.** Review assesses the final diff, runs the suite and required
   local checks, publishes useful test changes, and concludes with a verdict.

Review may change assertions, test-only helpers, isolated fixtures, and harnesses,
but not shipped behavior, production configuration or dependencies, production
exports, or testability hooks. An invalid test is corrected against the contract;
a valid regression that needs a production fix fails design, even when found
during verification. There is no production-fix stage or fixed round budget.

| Label | Meaning | What the review leaves |
| --- | --- | --- |
| `review:approved` | No production correction is required, the final test-only diff preserves relevant guarantees, nothing blocking is open, and required local checks pass | A ready-for-review PR with the evidence and reviewed commits in its review comment |
| `review:failed` | Production corrections or intent decisions are required, or verification is incomplete | A draft PR with the reason and open findings in its review comment. Useful test-only changes can be pushed, including valid failing regressions |

A review request authorizes test-only commits and non-forced pushes to the PR's
verified head branch, including useful tests on failure, plus the review comment,
verdict labels, and draft status. A findings-only request excludes test edits and
PR mutations. The author's description stays intact. The request does not authorize
production fixes, history rewrites, merging, or unrelated changes. The authoring
agent owns separately authorized production fixes and CI follow-up; Review does
not wait for remote CI.

An approval covers only the head and base recorded in the review comment.
Nothing removes the label when those revisions change, so verify both and check
required CI before merging.

These are instruction-level policies. The checkout is not a sandbox: OpenCode
can load project configuration, and tests and scripts run with the host's
access. Start reviews only for PRs whose configuration and code you trust.

### Native delegation

The primary agents use OpenCode's native `subagent` tool for their helpers. Follow-ups
pass the same `sessionID`. The configured depth limit is two; all packaged helpers
deny subagent calls:

```text
Limitless (Opus 5.5 xhigh)        Review (Astra 6.2 xhigh)
├── Research (Sol 6.2 high)       └── Research (Sol 6.2 high)
├── Oracle (Astra 6.2 max)
└── Worker (Sol 6.2 max)
```

Other subagent calls from Limitless ask for approval. Review denies delegation
to any agent except Research.

Independent changes can use separate Limitless sessions in native worktrees;
the `repository-setup` skill covers checkout setup and teardown.

OpenCode owns background-job completion and restart recovery. Inspect the child
session before repeating an interrupted launch or follow-up; recovery does not
guarantee exactly-once execution or effects.

## Anthropic subscription authentication

Run `/connect`, select Anthropic, and choose **Claude Pro/Max**. The plugin is pinned
to [`ex-machina-co/opencode-anthropic-auth`](https://github.com/ex-machina-co/opencode-anthropic-auth)
release `v2.0.0-next.3`, commit `e03f023c8ea1771a829cee51024b8675ffede24c`. API-key authentication retains
standard Anthropic request behavior.

> [!WARNING]
> Anthropic does not officially support using Claude Pro/Max through OpenCode.
> This compatibility path may violate its terms or put an account at risk.
> Disable it with `programs.limitless.plugins.anthropicAuth.enable = false`.

Connecting Max replaces the saved Anthropic API-key credential and vice versa.
Credentials from the earlier experimental Limitless plugin require signing in
again. OpenCode continues to display API prices for subscription models.
The upstream plugin targets SDK `2.0.4`; our package patches its bundled Claude Code
compatibility version to `2.1.321`. When Anthropic returns a structured newer-version requirement,
it adopts that exact minimum and permits one retry for the affected session,
agent, and model. Ordinary errors and rate limits do not trigger this recovery.

An optional override is available when an explicit version is required:

```nix
programs.limitless.plugins.anthropicAuth.claudeCodeVersion = "2.1.321";
```

The option defaults to `null`, preserving the bundled version and automatic
recovery. Setting a version supplies `ANTHROPIC_CLAUDE_CODE_VERSION` to both managed
and on-demand OpenCode servers and disables automatic version adoption. An
explicit environment value takes precedence. The plugin reads it at startup and
uses it for both the user-agent and billing metadata; apply Home Manager and restart
the OpenCode server after changing it. This setting controls the plugin's reported
compatibility version, independently of any installed Claude Code executable.

Refresh rotation is deduplicated within a process. `ANTHROPIC_BASE_URL` can override
the endpoint; `ANTHROPIC_INSECURE` cannot disable TLS verification.

## Guarded source research

```nix
programs.limitless.github = {
  enable = true;
  allowedRepos = [ "owner/repo" ];
  tokenFile = "/run/agenix/github-read-token";
};
```

Without `tokenFile`, the tool reads `tokenEnv`, which defaults to `GITHUB_TOKEN`.
Use a fine-grained read-only token for private repositories. The token is passed
to Git through ephemeral github.com-scoped environment configuration and never
written to URLs, arguments, tool results, or repository configuration.

`allowedRepos` must be nonempty unless `allowUnrestrictedRepos = true`. The policy
also covers every transitive submodule; non-GitHub hosts are rejected. Clones are
depth-one, project-local snapshots. Default-branch requests refresh immediately;
explicit branches, tags, and SHAs use distinct deterministic paths. Dirty checkouts
are never overwritten. New clones are staged and published atomically. LFS objects
are not materialized.

Managed repositories are read-only supporting source. The edit policy denies
normal writes below `.limitless/repos/`; shell access is not sandboxed. Set
`git.ignoreStorage = false` if the repository should manage `.limitless/` itself.

## Artifacts

`artifact_create` creates a project-local folder under `.limitless/artifacts/` with
a manifest recording its slug, optional title, timestamp, and creating session.
Use normal file tools to add notes, source, assets, or generated outputs.
`artifact_list` reports valid artifacts and folders with invalid/missing manifests.
Explicit duplicate slugs fail; generated slugs include a random component. Failed
creation cleans up only its own incomplete manifest and empty folder.

## Native service and Tailscale

OpenCode starts its native background service on demand by default. Use
`opencode service status` and `opencode service restart` to inspect and manage it.

For automatic startup at user login and process supervision on Linux, enable the
Home Manager systemd user service:

```nix
programs.limitless.opencode.service = {
  enable = true;
  hostname = "127.0.0.1";
  port = 4096;
};
```

`hostname` defaults to `127.0.0.1`; `port` defaults to OpenCode's native `49374`.
Declare `4096` explicitly to retain an existing Tailscale proxy target:

```text
Tailscale HTTPS → 127.0.0.1:4096 → OpenCode
```

Reuse the declared port in your proxy configuration. The listener stays on
loopback, and OpenCode's native authentication still applies through the proxy.

The service persists hostname and port through native `opencode service` commands
when they differ, stops any existing native daemon, then runs `serve --service`
in the foreground. It preserves OpenCode's private password, CORS configuration,
and configured service environment. Use native OpenCode pairing for each host;
keep credentials out of Nix and do not share service passwords between hosts.
Disabling supervision leaves the last persisted binding in place.

### Supervision lifecycle

**Enabling, starting, or restarting this unit can interrupt active work and
persistent terminals.** The unit takes ownership of the shared native daemon.
While enabled, use systemd for lifecycle commands:

```sh
systemctl --user status opencode
systemctl --user restart opencode
systemctl --user stop opencode
```

`opencode service stop` is normally undone by supervision. A local OpenCode client
can still start a native daemon after the unit is stopped. Keep local clients on
the configured OpenCode version; clients that replace the daemon with another
version can conflict with supervision. Restarting a failed process is automatic;
this unit does not detect a live but unhealthy process.

Home Manager applies changed units automatically when `systemd.user.startServices`
is enabled. Changes to the runtime, binding, configuration, agents, or installed
skills trigger a restart. With service switching disabled, apply the suggested
systemd commands yourself.

The unit starts with the systemd user manager, normally at login. Boot startup is
optional: user lingering starts that manager before login and keeps it running
after logout. To opt in, set this in your **NixOS system configuration**:

```nix
users.users."your-user".linger = true;
```

On other systemd distributions, an administrator can enable lingering with
`loginctl enable-linger <your-user>`. Tailscale's proxy must also start at boot.

## Desktop clients

Limitless installs OpenCode Desktop and T3 Code through independent flags:

```nix
programs.limitless = {
  opencode.desktop.enable = true;
  t3.desktop.enable = true;
};
```

On **x86_64 Linux**, import `limitless.homeModules.default` into Home Manager.
The flags install pinned AppImages, also exported as `packages.opencode-desktop`
and `packages.t3-desktop`. Each has a `desktop.package`
override. Desktop-only use does not require `programs.limitless.enable` and does
not provision agents, configuration or background services.

On **macOS**, import `limitless.darwinModules.default` into nix-darwin and set the
same flags in the system configuration. They install the native Homebrew casks
`opencode-desktop` and `t3-code`. Homebrew must already be installed.
The module enables Homebrew by default when a desktop is requested, but leaves
its upgrade and cleanup policy to the host. Cask versions follow Homebrew rather
than the Linux pins, and apps may update themselves. Use cleanup `"uninstall"`,
not `"zap"`, to preserve app data when removing or switching clients.

```text
Linux Home Manager flags → pinned desktop packages
macOS nix-darwin flags   → native Homebrew casks
```

### OpenCode Desktop and the shared service

The Linux desktop is pinned to the Limitless OpenCode release (`packages.opencode`). When the
Limitless workspace is enabled, module assertions reject a desktop/CLI version
mismatch: Desktop can stop and replace a registered local service at startup
when its bundled CLI version differs. Other, independently installed CLIs are
outside this check.

With the matching managed service healthy, Desktop adopts that service. If no
healthy service exists, it starts its bundled CLI, without the Limitless launcher
environment; systemd may then take ownership again and interrupt work. Start the
managed service before opening Desktop and close Desktop before runtime upgrades.
Selecting a remote server in Desktop does not disable local service startup.
On Macs without a configured local Limitless workspace, this local service uses
ordinary OpenCode configuration. Add remote servers through Desktop's pairing UI.

T3 desktop installation likewise does not configure its local backend settings.
Follow the section below when attaching it to a managed Linux service. Its Linux
package ships with a matching server version; an independently updated client
needs compatible protocols and feature support. Home Manager restarts T3 on
changed units when service switching is enabled.

The Linux desktops run in AppImage sandboxes, so each finds private launchers
first on its PATH. These start handlers as transient systemd user services,
outside the sandbox, so they use the user manager's environment and opened editors
keep running after the desktop closes:

| Desktop | Launchers |
| --- | --- |
| T3 Code | `xdg-open`, for links and **Open in** targets such as Zed's remote `zed://ssh/…` links |
| OpenCode | `xdg-open` for links and files, plus the **Open in** editors `code`, `cursor`, and `zed`. Each starts the first executable host command found on PATH; `zed` tries `zeditor` first, the Linux package's name for Zed |

Both desktops replace their PATH with your login shell's at startup. T3 prepends
the shell's entries, so its package patches T3's bundled environment publication
to keep the launchers first. OpenCode is unpatched and adopts the shell's PATH as
printed. NixOS's shell setup keeps the inherited launchers first only when the
desktop session has already run it (`__NIXOS_SET_ENVIRONMENT_DONE`, which graphical
NixOS sessions set). Otherwise every command falls back to OpenCode's unwrapped
behavior: links open inside the sandbox and **Open in → Zed** finds no `zed`
command. A shell startup file that puts another `xdg-open` or editor command ahead
causes the same fallback for that command only. An
OpenCode service that Desktop starts itself also inherits the launchers, so editor
commands run from it return once the editor starts; a Limitless-managed service
does not inherit them.

The launchers require a running systemd user manager; without one, links and
editors fail rather than open inside the sandbox. Your desktop session must also
export its display and `XDG_DATA_DIRS` to the user manager, as most sessions do.

## T3 Code

Use the packaged `opencode-t3` launcher to connect T3 to an existing native
OpenCode service. It starts only a loopback proxy, never another OpenCode server.
`nix build .#t3-integration` builds the bridge and its companion `limitless.t3`
server plugin independently of the core `limitless` plugin and T3 app packages.
Home Manager registers `limitless.t3` whenever the Limitless workspace is enabled,
whether or not Home Manager supervises OpenCode or T3.
`programs.limitless.plugins.t3Integration.package` overrides both pieces of the
integration together. `plugins.limitless.package` overrides only the core plugin.

OpenCode's native `subagent` tool owns delegation to the helpers and preserves
native child sessions and events. `limitless` can delegate to Research, Oracle,
and Worker; `review` can delegate only to Research. The helpers do not delegate.
Resume related work in the child session by passing its `sessionID`.

### Setup

On Linux, let Home Manager run T3 independently of its desktop GUI:

```nix
programs.limitless = {
  enable = true;
  opencode.service.enable = true;
  t3.enable = true;
};
```

```text
T3 desktop / web → t3code.service → opencode-t3 → opencode.service
```

The `t3code` user service listens on `127.0.0.1:3773` and uses the existing
`~/.t3` home, preserving threads and accounts. Options `t3.port`, `t3.baseDir`, and
`t3.package` override these defaults. Enable `t3.desktop.enable` for the GUI. Linux user
lingering and a private HTTPS proxy belong in the host configuration, as described
above; T3's own Tailscale Serve management is disabled.

For NixOS browser previews and HTML rendering, enable `programs.nix-ld.enable = true`
in the **system configuration**. The T3 package supplies its downloaded Chrome's
libraries through a `nix-ld` path inherited by T3's process tree, including
terminals and provider CLIs. It preserves inherited library paths and the host's
loader without introducing an architecture override. It does not add global libraries or set
`LD_LIBRARY_PATH`. Keep Limitless's `nixpkgs` input following the host's input so
the browser libraries and host loader stay compatible. Chrome's sandbox remains
enabled; the host must support unprivileged user namespaces. T3's suggested
`sudo t3 browser setup` uses apt and is not the NixOS installation path.

Before the first switch, finish active work, back up your T3 home, and close the
desktop's local environment. On startup, the service enables the default OpenCode
provider, points it to the absolute `opencode-t3` profile path, and clears any remote
Server URL. It also sets `localEnvironmentEnabled = false` for the desktop sharing
that T3 home. Reopen the desktop and add `http://127.0.0.1:3773` as a remote
environment, using a pairing link from `t3 pair --base-dir "$HOME/.t3"`. Pairing
credentials remain runtime state, never Nix configuration. A desktop on another
machine must have its local environment disabled separately if desired.

Only those settings are managed, at service startup rather than activation.
Unrelated fields and file modes are preserved; settings must be regular files
containing plain JSON. JSONC, symlinks, malformed data, or a live server PID block
startup instead of being overwritten. `t3.opencode.enable = false` stops managing
the provider binding without undoing existing settings. Disabling the module does
not revert the mutable desktop or provider settings.

After an unclean shutdown, PID reuse can leave a stale runtime record blocking
startup. The error identifies the PID and file. Stop retries with
`systemctl --user stop t3code`, close any desktop backend, and inspect that PID.
Only after confirming the record is stale and no T3 backend uses this home, move
`userdata/server-runtime.json` aside and start `t3code` again. Do not kill an
unrelated process or remove settings or databases. Timestamps are not used to
bypass this guard because clock changes can make a live process look stale.

With `systemd.user.startServices = true`, Home Manager automatically restarts T3
when its package or service configuration changes during a switch. Active clients
may briefly disconnect. OpenCode configuration changes can also restart OpenCode
during a switch. Do not use `t3 service install`
or `t3 service update` alongside Home Manager: they own the same unit. T3 requests
OpenCode startup when both units are enabled, but stopping either does not stop
the other. With external OpenCode supervision, ensure that service is available.

For an independently managed T3 desktop or server:

1. Enable the Limitless workspace on the OpenCode host and apply Home Manager.
   Finish active work before switching a supervised service that may restart.
   Check that the native service is already running with `opencode service status`;
   `opencode-t3` does not start it.
2. In **T3 Settings → Providers → OpenCode**, set **Binary path** to `opencode-t3`
   and leave **Server URL** blank. If T3 does not inherit your PATH, use the absolute
   path printed by `command -v opencode-t3`. Reconnect the provider.

Leaving Server URL blank lets T3 attach its thread-scoped MCP credentials. The launcher discovers and authenticates to the existing service;
no password needs copying into T3 settings. Other CLI use still goes through `opencode`.

### Behavior

Every agent other than the helpers, including `limitless` and `review`, keeps
only its thread's T3 pull request links and watches and secret requests:
`link_pull_request`, `link_pull_requests`, `unlink_pull_request`,
`unlink_pull_requests`, `list_thread_pull_requests`, `watch_pull_request`,
`unwatch_pull_request`, and `request_secret`. Every other T3
tool is denied, including thread, worktree, project, schedule, environment,
device, attachment, theme, review guide, delegation, HTML visual, and preview
browser tools, plus tools added by later T3 releases. Use [browse](#browse) for
browser work. Helpers receive no T3 tools. Denied tools are hidden from Code Mode
and `search`; there is no execution-only deny hook. Subagents return findings and blockers through their
native results. By default, unbound TUI/CLI sessions do not receive thread-bound tools.

The `limitless.t3` plugin removes the blanket session allow that T3 Full access writes, which would
otherwise erase native role restrictions. Native configuration remains authoritative,
with T3's operator asks, Plan restrictions and specific grants preserved. The bridge
forwards T3's permission writes unchanged; the plugin repairs each one from OpenCode's
`session.created` and `session.permissions` events, in commit order, and again before
every prompt, including a native child's first. Without `limitless.t3`, T3's
rules stay as written, and native children inherit them. Normal mode selects the actual
configured default agent. Limitless ships with the built-in Plan agent disabled:
T3 Plan turns fail with agent-not-found unless a Plan agent is configured. Returning
to normal mode restores the default agent.

Only T3's named `t3-code` instruction entry is replaced, with a neutral marker before
persistence. The plugin expands that marker into T3 guidance for primary agents
when preparing model requests. Helpers receive no T3
guidance, and any inherited marker is removed from their outgoing requests.
The [primary guidance](clients/t3/opencode-plugin/prompts/primary.md) belongs to
the T3 plugin, not the base agent definitions. Ordinary sessions receive no T3
guidance.
Other context, conversation content, and
subagent events pass through unchanged. Existing provider history is not retroactively
erased; use a fresh thread for the cleanest instruction cutover.

Closing or reconnecting T3 only detaches the bridge. Native sessions and background
children keep running, and can continue consuming tokens and changing files. Use
explicit Stop before disconnecting when cancellation is wanted. T3's MCP cleanup
calls pass through; browser/app capabilities may be unavailable while disconnected.
The bridge never interrupts sessions or stops the service.

### Compatibility boundary

The bridge in `clients/t3/bridge/` is an Effect loopback proxy. It authenticates T3,
forwards HTTP and server-sent events to the native service with that service's
credentials, and rewrites three requests: the `t3-code` instruction entry,
T3 MCP server names, and normal mode's `build` agent. It rejects WebSocket
upgrades, which T3's OpenCode provider does not use. Permission policy lives
only in `limitless.t3`:
between T3's write and the plugin's repair, a running session keeps T3's rules, and
the repair has no latency bound. Repairs follow the order of T3's writes; a plugin
reload or session move in the middle of one can leave an earlier write's rules,
still in repaired form, until T3 emits another permission write; turns that change
nothing emit none. This is not a shell or HTTP sandbox.

The `t3-code` and `t3-code-*` connection names are reserved; use `t3-external` for
independent T3 OAuth connections. Underscore-containing thread namespaces, such as
a fork's `<thread>_fork`, receive stable `t3-code-<32 hex>` aliases so
prefix-related names cannot grant sibling tools.

This adapter targets OpenCode `2.4.4` and upstream T3 `0.1.13` on both
x86_64 and ARM Linux. T3's OpenCode 2 provider still selects `build` for normal
mode, which the bridge maps to the configured default agent. The per-thread
agent picker is not available on this V2 path.
T3 0.1.13 can attach a reused subagent's report to an earlier call if it missed
the earlier notification. It also does not track OpenCode's native image
jobs or attach their completion previews. Use the native transcript for the
subagent result or saved image path in those cases.
Keep the integration checks with runtime upgrades.

## Notifications

The TUI uses [OpenCode's stock notifications and sounds](https://opencode.ai/docs/cli/config/#alerts).
Limitless enables sound by default. Configure sound and notifications independently
through the native CLI settings:

```nix
programs.limitless.opencode.cliSettings.attention = {
  sound = true;
  volume = 0.4;
  notifications = true;
};
```

Set `opencode.cliSettings.attention.sound = false` to mute sounds. System
notifications normally appear when the terminal is unfocused. Preferences omitted
from `cliSettings` can be changed through the TUI and stored in
`~/.config/opencode/cli.json`.

## Migration

Before switching to the stock OpenCode package, finish active work; a supervised
switch can restart the service.

- Drop `programs.limitless.pipeline`, `programs.limitless.capsule`, the
  `homeModules.pipeline` import, and references to the `pipeline` and `capsule`
  packages. Use the [native review flow](#pull-request-review).
- Drop `programs.limitless.mcp.executor`, the `nixosModules.executor` import,
  and `services.limitless.executor`. Configure [direct MCP connections](#mcp-connections)
  and sign in through `/mcps`; previous gateway grants are not used.
- Drop `programs.limitless.opencode.service.passwordFile`. The native service
  keeps its existing private password; dropping the option does not rotate it.
- Drop `programs.limitless.plugins.limitless.cacheStatus.enable`. The prompt-cache
  indicator and custom notification handler have been removed. Existing
  `opencode.cliSettings.attention` settings now apply to the stock TUI.

### Earlier Limitless layouts

| Removed | Migration |
| --- | --- |
| `paseo.*`, `paseo.desktop.enable`, `opencode-paseo`, `paseo_*` tools, `packages.paseo` and `packages.paseo-desktop` | Remove `programs.limitless.paseo` settings and any Paseo hostname or proxy configuration. Use T3 Code or the OpenCode TUI with the managed service. The Paseo daemon's data in `~/.paseo` is left in place. |
| `lsp.*`, bundled language servers, `ast_grep_*` and `lsp_*` tools | Remove `programs.limitless.lsp` settings. Install any language servers or TypeScript needed on PATH through `home.packages`. Use project tooling or an independently installed `ast-grep` CLI through the shell. |
| `oracle-design` and `oracle-solve` agents | Use `oracle` and move any `opencode.settings.agents` overrides to that ID; the module rejects retired IDs. Update custom instructions and remove stale agent files in manual installations. Finish active consultations before applying. To continue an existing consultation, pass `agent: "oracle"` with its existing `sessionID` from the parent. Oracle does not delegate to Research. Existing sessions retain their selected model. |
| `lead` and `unit` agents, automatic Unit worktree placement | Finish active Lead/Unit runs before upgrading, then select `limitless` to continue existing sessions. Use separate Limitless sessions for independent changes and native subagents for Research, Oracle, and Worker. Existing sessions and worktrees remain available. |
| `slack.*`, Gary, Slack tools | Remove Slack configuration and retire its bot credentials when no longer used. |
| `desktop.enable` | Use `programs.limitless.opencode.desktop.enable`. The `opencode-desktop` package is available again as the upstream V2 client; it does not restore the old patched launcher. |
| `tools.agentBrowser.*`, `agent-browser` package/skill | Enable [browse](#browse). OpenCode's native browser catalog and T3 Code's preview browser tools are disabled. |
| `tools.acli.*`, Atlassian CLI skill | Add an `atlassian` MCP connection and authorize it. |
| `tools.notion.*`, `notion-cli` package/skill | Add separately named `notion` MCP connections for each workspace. |
| `tools.sentry.*`, `sentry` package/skill | Add a `sentry` MCP connection. Install specialized release tooling separately if required. |
| `mcp.linear.enable` | Set `mcp.servers.linear.preset = "linear"` and sign in through `/mcps`. |
| `notifications.*` | Use `opencode.cliSettings.attention` for stock sounds and system notifications. Arbitrary command hooks are retired. |
| `opencode.service.alias` and its attach alias | Use native OpenCode service discovery. Optional Linux supervision uses `opencode.service.{enable,hostname,port}`. |
| `pull-request` skill | Use `commit-and-pr`, and update any instructions that name the old skill. |
| `limitless-fast` agent, `agents.fastSubagents` | Use `limitless`. Select a `-fast` model alias to request Fast processing for a session. |

If migrating from the old systemd service, remove `opencode.service.alias` and
declare `port = 4096` to preserve its old default. Applying the generation with
supervision enabled replaces the old unit and takes over any native daemon. If
using native on-demand startup instead, disable the unit before launching OpenCode.
Do not keep a separate OpenCode supervisor alongside this unit. Applying these
settings is a Home Manager operation; repository checks use isolated fixtures.

For an existing Linear API key, the connection's native settings can explicitly
set `oauth = false` and `headers.Authorization = "Bearer {env:LINEAR_API_KEY}"`.
Default connections use OAuth. Former CLI token files are not imported into MCP
authentication; authorize and verify each new connection before retiring tokens.

OpenCode 1 sessions are not migrated. Back up OpenCode state and record your flake
revision before switching major versions. Rollback requires the matching runtime
and state backup; never run V1 and V2 against the same writable state directory.

## Development

See [AGENTS.md](AGENTS.md) for repository-local architecture, code style, and review guidance.
Use `nix develop`, then `bun install --frozen-lockfile` and `bun run ci`. The gate
runs formatting and lint checks, TypeScript, tests, flake checks, and six package
builds: `.#skills`, `.#opencode-agents`, `.#anthropic-auth`, `.#limitless`,
`.#t3-integration`, and `.#opencode`. The suite covers Limitless-owned behavior:
tool safety and lifecycle, role permission outcomes, MCP namespace collisions,
launcher environment handling, and native service supervision. It leaves
configuration values and upstream packages to their owners.

The Linux `t3-browser` check verifies the actual package wrapper's environment
and the pinned browser's loader dependencies. Run its sandboxed browser smoke
test outside the Nix build sandbox on each NixOS host:

```sh
nix run .#checks.x86_64-linux.t3-browser
# On ARM Linux, use checks.aarch64-linux.t3-browser instead.
```

It exercises isolated shared and persistent browser contexts plus direct HTML
rendering, using temporary profiles and no live T3 state or external websites.

The runtime, OpenCode plugin SDK, client, and schema are pinned to `2.4.4`.
The workspace uses Effect and platform packages at `4.1.0` to match the host.
The `limitless` and `limitless.t3` server plugins use OpenCode's shared Effect
and plugin runtime; the standalone T3 bridge bundles its own dependencies.
Validate hosted compatibility against the pinned OpenCode release when updating
Effect. Re-audit native capabilities and MCP read exceptions when upgrading.
Vendor references for the current allowlists are linked in the integration table
above.

When upgrading OpenCode or T3, update the desktop package hash in
`clients/opencode-desktop/package.nix` or `clients/t3/packaging/desktop.nix`.
The x86_64 Linux flake checks build `.#opencode-desktop` and `.#t3-desktop` to
catch stale desktop pins before deployment.
