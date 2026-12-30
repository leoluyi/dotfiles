# dotfiles

Personal dotfiles for macOS (primary), Ubuntu, and CentOS. Uses [GNU Stow](https://www.gnu.org/software/stow/) to symlink config directories into `$HOME`.

## Setup

### macOS

Clone and run the bootstrap script:

```bash
git clone https://github.com/leoluyi/dotfiles.git ~/.dotfiles \
  && cd ~/.dotfiles \
  && ./bootstrap_macos.sh
```

To re-run without confirmation prompts:

```bash
set -- -f; bash bootstrap_macos.sh
```

### Ubuntu / CentOS

```bash
./bootstrap_ubuntu.sh
# or
./bootstrap_centos.sh
```

## Individual Steps

### Install applications

```bash
./install_apps_macos.sh   # macOS (Homebrew + casks + MAS)
./install_apps_ubuntu.sh  # Ubuntu
```

### Install agent plugins and skills

Agent scripts live under `scripts/agents/`.
Install the CLIs you use first, then run `install-all.sh`; it skips any CLI that is not installed.
Each script also runs on its own, and stops before changing anything if a required command is missing.
`install_apps_centos.sh` installs neither Node.js (`npm`, `npx`) nor `jq`.

```bash
./scripts/agents/install-all.sh                 # everything below except Firecrawl
./scripts/agents/install-agent-skills.sh        # shared skills, for any CLI (npm, npx)
./scripts/agents/install-claude-plugins.sh      # Claude Code (claude, npx, jq)
./scripts/agents/install-codex-plugins.sh       # Codex (codex, npx)
./scripts/agents/install-antigravity-plugins.sh # Antigravity (agy)
./scripts/agents/install-pi-plugins.sh          # pi-agent (pi)
./scripts/agents/install-firecrawl.sh           # Firecrawl CLI and skills (npx, browser login)
```

### macOS setup scripts

macOS-only setup scripts live under `scripts/macos/` (run from repo root). Cross-platform installers stay at `scripts/` root.

```bash
./scripts/macos/setup-preferences.sh                # system defaults (Finder, Dock, etc.)
./scripts/macos/setup-keyboard-shortcuts.sh         # import symbolic hotkeys
./scripts/macos/setup-menubar-spacing.sh            # menu bar item spacing
./scripts/macos/install-bash.sh                     # install bash 5.x via Homebrew
./scripts/macos/setup-quicklook-markdown.sh         # make Markdown Preview the Quick Look .md engine
./scripts/macos/fix-quicklook-quarantine.sh         # clear quarantine on legacy .qlgenerator plugins
./scripts/macos/install-espanso-watchdog.sh         # install espanso-watchdog launchd agent
./scripts/macos/disable-espanso-app-login-item.sh   # remove espanso's duplicate login item
./scripts/macos/setup-openinterminal-lite.sh ghostty # set OpenInTerminal-Lite default app (no argument lists them)
```

### Stow a specific package

```bash
# From repo root
stow -t "$HOME" common_dotfiles
stow -t "$HOME" nvim

# Dry run
stow -n -t "$HOME" common_dotfiles
```

## Secrets & Local Overrides

Never commit credentials or machine-specific settings to this repo. Two escape hatches are auto-sourced by the macOS shell startup files:

### `~/.secrets/` — credentials and API keys

Create the directory and drop shell files into it. Each file is sourced in alphabetical order.

```bash
mkdir -p ~/.secrets

# Example: ~/.secrets/api_keys
cat > ~/.secrets/api_keys <<'EOF'
export OPENAI_API_KEY="sk-..."
export ANTHROPIC_API_KEY="..."
EOF
```

The directory lives entirely outside the dotfiles repo and should never be committed anywhere.

### `~/.config/bash/99_extra` — local machine overrides

For settings that are real config (not secrets) but shouldn't be shared — e.g., work-specific aliases, host-specific paths. Sourced automatically by `.bash_profile` as the last file in `~/.config/bash/`.

```bash
# Example: ~/.config/bash/99_extra
export WORK_PROXY="http://proxy.corp:3128"
alias vpn='openconnect corp.example.com'
```

This file is gitignored and won't be created by bootstrap. Create it manually as needed.

## AI / LLM Shell Integrations

Shell functions via [`llm` CLI](https://llm.datasette.io/) (`llm-cmd`, `llm-explain`, `llm-fix`, `Alt+a`) and [`fabric-ai`](https://github.com/danielmiessler/fabric) (`??` general query). Custom fabric patterns are tracked in this repo and symlinked via Stow.

See [docs/ai-workflow.md](./docs/ai-workflow.md) for full setup and usage details.

## Claude Code

Custom slash commands live in `common_dotfiles/.claude/commands/` and are symlinked via Stow.

See [docs/autopilot.md](./docs/autopilot.md) for what `/autopilot` does — delegation model, branch/worktree isolation rules, naming, verification gate, and hard stops.

## Codex CLI

Portable Codex guidance and defaults live in `common_dotfiles/.codex/AGENTS.md` and `common_dotfiles/.codex/config.toml`.
Stow links only `AGENTS.md` into `~/.codex`.
The bootstrap scripts install `~/.codex/config.toml` as a regular machine-local file because the Codex App writes to it.
Later tracked changes are applied with a three-way merge, preserving App-written local changes and reporting overlapping edits as conflicts without replacing the working config.
An optional profile at `~/.codex/<name>.config.toml` can stay machine-local and untracked when a separate overlay is useful.

```bash
./bootstrap_macos.sh
# or ./bootstrap_ubuntu.sh / ./bootstrap_centos.sh
```

Start the CLI with the merged user config:

```bash
codex
```

The interactive `cx` and `cx-*` aliases use the merged user config automatically after the shell reloads.

`install-codex-plugins.sh` and `install-agent-skills.sh` patch Codex plugin hooks when they finish.
After updating plugins any other way, run `scripts/agents/fix-codex-session-start-hooks.sh` to keep Claude-style SessionStart hooks compatible with Codex's JSON output contract.

## Cheatsheets

- [Vim](./cheatsheets/vim_shortcut_keys.md)
- [Tmux](./cheatsheets/tmux_cheatsheet.md)
- [Linux commands](./cheatsheets/linux-commands-cheatsheet.txt)

## References

- https://github.com/omerxx/dotfiles
- https://github.com/mathiasbynens/dotfiles
- https://github.com/alrra/dotfiles
- https://github.com/holman/dotfiles
- https://github.com/skwp/dotfiles
- https://github.com/ccwang002/dotfiles
- https://github.com/danteissaias/dotfiles
