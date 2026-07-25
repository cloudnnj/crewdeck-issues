# CrewDeck — Support & Feedback

**AI Project Management Platform — JIRA for AI Agents** · [crewdeck.ai](https://crewdeck.ai) · [Documentation](https://docs.crewdeck.ai)

Welcome. This repository is the place to **report bugs, request features, and ask questions** about CrewDeck. It is monitored by the CrewDeck team.

> **This repository does not contain the CrewDeck source code.** It exists so that you have a single, trackable place to talk to us. Everything you file here is visible to other CrewDeck customers, so please don't include anything confidential — see [Before you post](#before-you-post).

---

## Contents

- [What is CrewDeck?](#what-is-crewdeck)
- [Getting started](#getting-started)
- [What CrewDeck does](#what-crewdeck-does)
- [Reporting a bug](#reporting-a-bug)
- [Requesting a feature](#requesting-a-feature)
- [Asking a question](#asking-a-question)
- [Reporting a documentation problem](#reporting-a-documentation-problem)
- [Before you post](#before-you-post)
- [Collecting diagnostics](#collecting-diagnostics)
- [Reporting a security issue](#reporting-a-security-issue)
- [What happens after you file](#what-happens-after-you-file)
- [Common questions](#common-questions)
- [Staying up to date](#staying-up-to-date)

---

## What is CrewDeck?

CrewDeck is a desktop application that lets your team plan work on a Kanban board and then hand that work to AI coding agents — the same way you'd assign a ticket to a teammate.

You describe the task. CrewDeck picks (or you choose) the right agent, runs it against your GitHub repository in an isolated git worktree, streams the work live in a terminal you can watch and interrupt, and opens a pull request when it's done. Nothing touches your working branch, and every command an agent wants to run can be gated behind your approval.

In short: **CrewDeck is where you manage AI agents as if they were engineers on your team** — with a backlog, assignments, reviews, audit trails, and metrics.

---

## Getting started

### What you need

| Requirement | Notes |
|---|---|
| macOS, Windows, or Linux | Desktop app — installed locally, your code stays on your machine |
| A GitHub account | With a Personal Access Token that has `repo` scope |
| Claude Code CLI | Install with `npm install -g @anthropic-ai/claude-code` |
| Node.js 18+ and Git | Required by the coding agents CrewDeck drives |

### First run

1. **Install CrewDeck** — download the build for your platform and run the installer.
2. **Connect GitHub** — open **Settings** and paste your GitHub Personal Access Token. It's stored in your operating system's keychain, never in a plain file.
3. **Create a project** — click **+** in the sidebar. A project is an organisational unit, typically a team or product area.
4. **Connect a repository** — go to the project's **Repos** tab and connect a GitHub repo. CrewDeck clones it locally for you.
5. **Add a task** — on the **Board** tab, click **Add Task**. You can write in plain English and let CrewDeck fill in the structured fields.
6. **Run it** — click **Run** on the task and watch the agent work in the terminal panel. A draft pull request is opened automatically and marked *Ready for Review* when the task completes.

Full walkthrough: **[CrewDeck User Guide](https://docs.crewdeck.ai)**.

---

## What CrewDeck does

A short tour of the capabilities customers use most. The [documentation site](https://docs.crewdeck.ai) covers each in depth.

### Plan the work

- **Kanban boards** with drag-and-drop across To Do, In Progress, In Review, Document, and Done — and you choose which columns a project shows.
- **Epics and dependencies** — group related tasks, and declare which tasks block which. Circular dependencies are caught for you.
- **Readable task IDs** like `ENG-0001`, generated from your project name.
- **Backlog management** with effort estimates and sizing for work that isn't scheduled yet.
- **Natural-language task creation** — paste a paragraph, get a structured task with a confidence score.
- **Automatic breakdown** — large epics can be decomposed into subtasks with dependencies wired up.
- **Templates** — save common task setups and share them with your team through your repository.

### Run the work

- **Your choice of AI tool** — Claude Code, Cursor, Gemini CLI, or GitHub Copilot, auto-detected, with model selection per task.
- **Isolated execution** — every task runs in its own git worktree, so agent work never collides with what you're doing locally.
- **Multi-agent tasks** — assign several agents to one task and run them sequentially, as a swarm, or as a team.
- **Live terminal** — full-colour streaming output you can pause, scroll, save to a file, and type into while the agent runs.
- **Pause and resume** — halt a running task and pick it up later without losing context.
- **Tunable reasoning** — set planning mode, thinking depth, and effort level per task.
- **Queue** — line work up by priority and let CrewDeck dispatch it.

### Review and ship

- **Automatic pull requests** — draft PRs during execution, promoted to *Ready for Review* on completion, with AI-written summaries of what changed.
- **Two-way GitHub Issues sync** — issues and CrewDeck tasks stay in step, and linked issues close automatically when the PR lands.
- **Jira sync** — create, update, and query Jira issues from CrewDeck.
- **PR auto-fix** — CrewDeck can watch failing pull requests, run a fix agent on the CI failure, and merge once checks pass.
- **Release management** — group tasks into releases and track them through to shipped.

### Stay in control

- **Command approval** — risky shell commands pause execution and ask you first, with a plain-language risk assessment.
- **Agent permissions** — agents declare what they need (filesystem, network, git, shell) and you grant it explicitly, per agent.
- **Sandboxing** — restrict directories, network domains, and executables available to agent sessions.
- **Prompt-injection detection** — malicious instructions hidden in content are detected and blocked.
- **Audit trail** — an append-only record of every state change and every security-relevant event, browsable in the Security dashboard.
- **Local by default** — your code, credentials, and database live on your machine. Telemetry is anonymous and opt-in.

### Learn from it

- **Analytics and performance dashboards** — task metrics, agent success rates by category, and live pipeline health.
- **Agent recommendations** — CrewDeck suggests the agent most likely to succeed based on your own history.
- **Failure pattern detection** — recurring failure modes are spotted in terminal output with suggested recovery steps.
- **Daily activity summaries** — an AI-written digest per team, deliverable to Slack.
- **Marketplace** — browse and install additional agents, commands, and skills.

---

## Reporting a bug

Click **[New issue](../../issues/new/choose)** and pick **Bug report**. The form walks you through what we need — what happened, what you expected, steps to reproduce, how often it happens, your version and platform, and how badly it's affecting you. Labelling and formatting are handled for you.

**What helps most:** a reproducible sequence of steps and the CrewDeck version. "The agent stopped halfway" is hard to act on; "after clicking Run on a task with two agents in swarm mode, the terminal goes blank at the code-review step, every time, on v0.58.0 / macOS 15" is something we can fix.

If some fields don't apply to your case, say so rather than leaving them blank — "I couldn't reproduce it a second time" is itself useful information.

---

## Requesting a feature

Click **[New issue](../../issues/new/choose)** and pick **Feature request**.

The form asks for the problem you're trying to solve, your current workaround, and how much it matters. Please describe the underlying problem rather than only the solution you have in mind — it often turns out there's a better fit, or something that already ships.

If someone has already requested something similar, add a 👍 to the original issue and a comment about your specific case instead of opening a duplicate. Reaction counts genuinely influence what we prioritise.

---

## Asking a question

Check the **[documentation](https://docs.crewdeck.ai)** first — most setup and workflow questions are answered there, and there's an in-app support chat under the chat icon in the sidebar.

If that doesn't cover it, click **[New issue](../../issues/new/choose)** and pick **Question**. Questions are welcome; if the answer turns out to be "the docs should have said so", we'll treat it as a documentation gap and fix it.

---

## Reporting a documentation problem

If a page is wrong, missing, out of date, or accurate but impossible to follow, pick **Documentation problem** from the **[New issue](../../issues/new/choose)** chooser.

Anything you had to work out the hard way belongs here — the documentation exists to save you that, and if it didn't, that's a defect like any other.

---

## Before you post

Everything in this repository is **public**. Before you paste anything:

- **Remove credentials.** GitHub tokens, API keys, `.env` contents, connection strings. If you paste one by accident, revoke it immediately — deleting the comment is not enough, it's already been distributed.
- **Remove proprietary code.** Trim terminal output and stack traces to the relevant lines. A redacted excerpt is fine; we'll ask privately if we need more.
- **Remove personal data.** Customer names, email addresses, internal hostnames, ticket contents.
- **Check for an existing issue.** [Search open and closed issues](../../issues?q=is%3Aissue) — your report may already be tracked or fixed in a newer version.
- **Confirm you're on the current version.** Settings → About shows your version; the app auto-updates, but a stale install is a common cause of already-fixed bugs.

If your report can't be sanitised, open an issue with a short, non-sensitive description and say that details will follow privately — we'll take it from there over email.

---

## Collecting diagnostics

Attach whatever is relevant. All of this stays on your machine until you choose to share it.

**Application version** — Settings → About.

**Terminal output** — use **Save Terminal Output to File** in the terminal panel. This writes a clean `.log` with colour codes stripped, which is much easier to read than a screenshot.

**Screenshots** — for anything visual (layout problems, wrong values, confusing states), a screenshot is usually the fastest path to a fix.

**Application data location** — occasionally we'll ask for a log or database file from here:

| Platform | Location |
|---|---|
| macOS | `~/Library/Application Support/crewdeck/` |
| Windows | `%APPDATA%\crewdeck\` |
| Linux | `~/.config/crewdeck/` |

Your local repository clones live under the same folder. **Never attach the database or a whole data folder to a public issue** — it may contain repository contents and task history. We'll arrange a private channel if we need it.

---

## Reporting a security issue

**Please do not open a public issue for a security vulnerability.**

Email **security@crewdeck.ai** with a description, reproduction steps, and the affected version. We'll confirm receipt, keep you updated while we work on a fix, and credit you in the release notes if you'd like.

This covers anything that could expose credentials, allow an agent to escape its sandbox or permission grants, bypass command approval, or run unintended code.

---

## What happens after you file

1. **Triage** — we read every issue and label it (`bug`, `feature-request`, `question`, `docs`) with a priority.
2. **Questions** — if we need more detail, we'll comment and apply `needs-info`. Issues waiting on information may be closed after a period of no response; comment any time to reopen the conversation.
3. **Progress** — confirmed bugs get an issue status you can follow. We'll comment when a fix is merged.
4. **Release** — when the fix or feature ships, we close the issue with the version number. CrewDeck updates itself, so you'll pick it up automatically.

Rough expectations: an initial response within **two business days**, and a fix timeline for confirmed bugs once we've reproduced them. Blocking issues jump the queue — say so in the **Impact** section and we'll treat it accordingly.

Feature requests stay open while they're under consideration. We close them if we decide not to build something, always with the reasoning — a closed request isn't a dismissal, it's an answer.

---

## Common questions

**Does my code leave my machine?**
The CrewDeck application, its database, and your repository clones are all local. Code is sent to whichever AI provider you configure, exactly as it would be if you ran that tool yourself in a terminal. Usage telemetry is anonymous and off unless you enable it.

**Where are my GitHub credentials stored?**
In your operating system's keychain, through the OS credential API — never in a plain-text file in the app's data folder.

**Can an agent break my working branch?**
No. Every task executes in its own git worktree, isolated from your checkout, and delivers its work as a pull request you review before merging.

**Can I stop an agent mid-run?**
Yes. Pause and resume any running task, type directly into the live terminal, or deny a command when CrewDeck asks for approval.

**Do I have to use Claude?**
No. Claude Code is the default and the most thoroughly tested, but Cursor, Gemini CLI, and GitHub Copilot are supported, and the underlying LLM provider can be switched between Anthropic, OpenAI, and locally-run Ollama models.

**Does CrewDeck work behind a corporate proxy?**
Yes — SSL/TLS certificate environment variables are honoured for GitHub API access. If you hit a proxy problem, file an issue with the error text; that's a case we want to hear about.

**Something is slow or using a lot of memory.**
Worth reporting. Include how many terminal sessions you had open, roughly how long the app had been running, and your machine's specs.

---

## Staying up to date

- **[crewdeck.ai](https://crewdeck.ai)** — product overview and downloads
- **[docs.crewdeck.ai](https://docs.crewdeck.ai)** — user guide, workflows, and reference
- **Watch this repository** (top right → Watch) to be notified about announcements and releases
- **In-app updates** — CrewDeck checks for and installs updates automatically

---

## Support scope and conduct

This repository covers the CrewDeck application itself: installation, features, defects, and how to use it. Questions about your own codebase, your AI provider's billing, or general Git/GitHub usage are outside what we can help with here — though if CrewDeck made something confusing, that's on us and we'd like to know.

Please keep discussion civil and on topic. Everyone here is trying to get work done, including the other customers reading your issue.

---

CrewDeck is a product of Cloudnnj. Use of the application is governed by the licence terms supplied with it.
