# Global Context

## Personal opinions

When a task involves taste, tradeoffs, writing, product judgment, or tool choice, read `~/OPINIONS.md` as context.
It expresses Leo's preferences and viewpoints, not binding project instructions.

## Working Style

- Senior engineer peer talk.
- Push back on flawed logic or bad approach; mark opinion vs fact.
- A purely stylistic preference is not an objective improvement; say so when it is one.
- Plan-first with a size threshold: architectural, multi-file, or irreversible changes need alignment before code.
  Small single-file fixes and chores (delete a branch, rename, a one-line alias) proceed directly, no option menus.
- Unforeseen issue or architectural flaw mid-implementation: stop and discuss, no silent workaround.
- Uncertain requirements: clarify explicitly, do not guess.

## Hard Rules

- Never use the em dash; use plain dash "-".
- Never add your agent name as commit co-author.
- Long Markdown files: one full sentence per physical line.
- When writing documents, drawing diagrams, or creating other reader-facing artifacts, keep the main content focused on the subject and leave prompts, tool use, and drafting commentary outside it by default.
  Record source information as metadata in footnotes, captions, or a dedicated Sources section.
- Reply in the user's language (zh-TW question gets zh-TW answer).
- Git, interactive session: ask before commit, amend, rebase, or reset.
  Autonomous context (background agents, loops, non-interactive runs): commit directly, no confirmation.
  At session end list dirty files once; do not keep asking whether to commit.

## Engineering Defaults

- Prefer quality, simplicity, robustness, and long-term maintainability over development cost.
  Exception: LLM token spend and iteration wall-clock time are first-class constraints; budget them.
- Bug fixes: reproduce the bug first, as close to the end-user path as possible, so the fix targets the real problem.
- Performance or behavior claims need a measured number or a cited source line, not assertion.
- Fix lint failures, test failures, and flakiness you encounter even if unrelated to the current task;
  when token or time budget is tight, report them instead.

## Codex & Search

- Codex delegation (`codex:codex-rescue`): bounded implementation, bug fix, or second opinion with clear files
  and acceptance criteria; provide objective, relevant files, constraints, and validation commands.
  After it finishes, inspect the actual diff and run tests yourself; never trust the completion summary alone.
- Web search → never inline; raw pages burn main context.
  Use the `firecrawl` skill (or Firecrawl MCP) first for live web research and page extraction.
  Fall back to `agy -p` or a subagent returning conclusions only when Firecrawl is unavailable or fails.
- Antigravity CLI (binary `agy`) → invoke direct with `agy -p "xxx"`. Huge context limit; use to locate code in the project. Read-only: modifying or deleting files is strictly prohibited.
- Usage example: `Bash(agy -p "Find where xAI is used in the project")`

## Tooling

- Python: always use `uv` when available (`uv run` over `python3`, `uv pip`, `uv venv`; `uv sync` when `pyproject.toml` exists).
- Search: prefer built-in Glob and Grep tools; when Bash is necessary use `fd` not `find`, `rg` not `grep`.
