# Tomorrow Factory

**An assembly line for software, where AI assistants do the work and checks along the way control the quality.**

You describe what you need: a new feature, or a bug to fix. The factory helps turn that request into a clear plan, builds it, tests it, and prepares it for release. People set the goals and make the important decisions.

> **New here?** Read the [User Guide](./docs/USER_GUIDE.md): why and how to use the factory, without technical knowledge. To install the factory, go to [Setup for developers](#setup-for-developers).

---

## How It Works

```mermaid
flowchart LR
    A(["Your idea<br/>or bug"])
    B["<b>1. Plan</b><br/>Agree on<br/>what to do"]
    C["<b>2. Build</b><br/>Write<br/>the code"]
    D["<b>3. Check</b><br/>Test that<br/>it works"]
    E["<b>4. Release</b><br/>When you<br/>ask for it"]
    F(["Change<br/>is live"])

    A --> B --> C --> D
    D -->|"Works"| E --> F
    D -.->|"Needs a fix"| C

    classDef person fill:#fff3cd,stroke:#b58900,color:#222
    classDef step fill:#dbeafe,stroke:#2563eb,color:#222
    classDef done fill:#d1fae5,stroke:#047857,color:#222
    class A person
    class B,C,D,E step
    class F done
```

| Step | What happens | What you get |
|---|---|---|
| **1. Plan** | The AI asks questions until the request is clear, then writes a plan. | A written description of what will be built and how it will be tested |
| **2. Build** | The AI writes the code in its own workspace, away from the live product. | A proposed change, ready to check |
| **3. Check** | The AI runs automated tests, uses the app as a person would, and fixes problems it finds. Other AI tools review the change independently. | Test results, an independent review, and a report with screenshots |
| **4. Release** | When you ask for a release, the change is added to the product, but only if every required check passes. | The change in the product, with its release monitored |

### An example

Suppose customers say they can't reset their password.

1. **Plan:** the AI looks into the report and describes the problem, the fix, and how to prove that it works.
2. **Build:** it makes the fix in a separate workspace, so the live product is not affected.
3. **Check:** it tests the password reset and saves screenshots of each step.
4. **Release:** you review the result. If you approve, you ask the factory to release it.

---

## Why Not Just Chat With an AI?

A chat gives you an answer. A factory gives you a process you can repeat:

- **Every step leaves a record.** Plans, changes, and test reports are saved, so you can see what was done and why.
- **Work stays separate.** Each task has its own workspace, so several AI assistants can work at once without getting in each other's way.
- **Quality is checked before release.** A change that fails a required check is not released.
- **You stay in charge.** The AI stops and asks when an important choice is still open.

---

## What Works Today and What Is Planned

The four steps above are available today. We estimate that they cover 60–65% of a complete factory. These parts are planned but **not built yet**:

| Planned addition | What it will do |
|---|---|
| [Security check](./TODO/01-security-and-secrets-gate.md) | Look for security weaknesses and exposed passwords |
| [Easier project setup](./TODO/03-repo-onboarding-and-ci-bootstrap.md) | Prepare a new project for the factory automatically |
| [Monitoring after release](./TODO/04-post-deploy-observability-and-rollback.md) | Watch for problems and undo a bad release |
| [Cost and performance tracking](./TODO/05-factory-metrics-cost-and-evals.md) | Measure speed, cost, and quality |
| [Routine maintenance](./TODO/06-dependency-and-tech-debt-maintenance.md) | Keep the software up to date and tidy |
| [Work scheduling](./TODO/07-multi-agent-swarm-scheduler.md) | Coordinate many AI assistants at once |
| [Long-term memory](./TODO/08-factory-memory-and-adrs.md) | Remember past decisions and lessons |

See the [full roadmap](./TODO/README.md) for details.

---

## Words You May See

| Word | Meaning |
|---|---|
| **AI coding agent** | An AI assistant that can read, write, and test code, such as Claude Code or Cursor |
| **Skill** | Written instructions that teach an agent to do one job |
| **Issue** | A request or bug report recorded on GitHub |
| **Repository** | The folder that holds a project's code and its history |
| **Worktree** | A separate workspace for one task |
| **Pull request (PR)** | A proposed change, open for review before it joins the product |
| **Merge** | Adding an approved change to the main version of the product |
| **End-to-end (E2E) test** | An automated test that uses the app as a real person would |

---

# Setup for Developers

The rest of this page is technical. For the design in depth, see [`docs/ARCHITECTURE.md`](./docs/ARCHITECTURE.md).

## Quick Start

1. **Get the factory:**
   ```bash
   git clone https://github.com/remitoudic/Tomorrow_Factory.git
   cd Tomorrow_Factory
   ```
2. **Configure your project** by copying the settings template into its root folder, then editing the values:
   ```bash
   cp factory.config.example.env /path/to/your-project/factory.config.env
   ```
   Never commit `factory.config.env` with real credentials.
3. **Preview the installation** without changing anything:
   ```bash
   ./sync_skills.sh --dry-run
   ```
4. **Install the skills** (creates symlinks and OpenCode `/` command wrappers):
   ```bash
   ./sync_skills.sh
   ```
   If you already have your own link with the name of a factory skill, it stays and is reported as `CONFLICT`. Add `--replace-links` to switch such links to the factory.
5. **Check the installation**, scan this repository for leaked secrets, and run the factory test suite:
   ```bash
   ./sync_skills.sh --check
   ./scripts/verify_sanitized.sh
   ./tests/run.sh
   ```

To run the factory on a GitHub issue, use one of these skills in your coding agent:

- `/issue-solving <issue-number>` plans, builds, and checks the change, then leaves an open pull request for you to review.
- `/issue-shipping <issue-number>` does the same, then merges the pull request if every gate passes and watches the deployment.

## Supported Coding Agents

`sync_skills.sh` installs the skills from this repository into:

- **Antigravity** (`~/.gemini/config/skills`)
- **Gemini CLI** (`~/.gemini/skills`)
- **Claude Code** (`~/.claude/skills`)
- **Cursor** (`~/.cursor/skills`)
- **OpenCode** (`~/.config/opencode/skills` + `~/.config/opencode/commands`)

## Skills by Stage

There are 16 skills, stored in `skills/<stage>/<skill-name>/`. Project-specific settings come from [`factory.config.example.env`](./factory.config.example.env).

| Stage | Skill | What it does |
|---|---|---|
| **01-intake** (Plan) | `grilling` | Asks questions until the request is clear |
| | `create-issue-gate` | Requires clear acceptance criteria before work starts |
| | `issues` | Creates, lists, and views GitHub issues |
| | `github-issue-creator` | Turns logs, screenshots, and notes into bug reports |
| | `issue-description` | Writes the four-section feature spec |
| | `prepare-todo` | Turns GitHub Project TODO tickets into specs |
| | `team-collaboration-issue` | Guides issue triage and root-cause analysis |
| **02-build** (Build) | `issue-implementation` | Implements a spec in its own worktree and opens a PR |
| | `clean-wt` | Removes worktrees whose work is already merged |
| **03-verify** (Check) | `no-mistakes` | Runs review, tests, lint, docs, and CI checks |
| | `issue-review` | Has other AI tools review the change and posts the result on the PR |
| | `issue-testing` | Runs the manual checks and reports with screenshots |
| | `run-e2e-local` | Runs E2E tests locally and fixes failures |
| | `run-e2e-remote` | Runs E2E tests on a remote machine and fixes failures |
| **04-ship** (Release) | `issue-solving` | Takes an issue from spec to verified PR |
| | `issue-shipping` | Runs `issue-solving`, then merges and tracks deployment |

*Aliases set in [`.sync-aliases`](./.sync-aliases): `grill-me` → `grilling`, `prepare_todo` → `prepare-todo`, `issue-implementing` → `issue-implementation`, `clean_wt` → `clean-wt`.*

## Repository Structure

```text
Tomorrow_Factory/
├── README.md                        # Code Factory overview, pipeline diagram, quick start
├── LICENSE                          # MIT License
├── factory.config.example.env       # Target project adapter configuration template
├── factory.manifest.yaml            # Machine-readable stage, skill, and roadmap registry
├── sync_skills.sh                   # Stage-aware multi-agent symlink & command installer
├── .sync-aliases                    # Legacy/alternate skill name aliases
├── .sync-ignore                     # Per-agent skill exclusion rules
├── docs/
│   ├── USER_GUIDE.md                # Why and how to use the factory, without technical knowledge
│   └── ARCHITECTURE.md              # Stage contracts, worktree model, and extension hooks
├── scripts/
│   ├── factory                      # Unified CLI wrapper installed by sync_skills.sh
│   ├── factory_env.sh               # Shared config loader and logging helpers
│   └── verify_sanitized.sh          # Automated secret, PII, and leak-guard scanner
├── tests/                           # Local and CI test suite (./tests/run.sh)
├── skills/
│   ├── README.md                    # Stage conventions and skill authoring guide
│   ├── 01-intake/
│   ├── 02-build/
│   ├── 03-verify/
│   └── 04-ship/
└── TODO/                            # Gap analysis and specs for missing factory modules
```

---

## License

Released under the [MIT License](./LICENSE).
