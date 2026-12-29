#!/usr/bin/env bash
# Set the default app of OpenInTerminal-Lite (terminals) or OpenInEditor-Lite (editors).
# < https://github.com/Ji4n1ng/OpenInTerminal/blob/master/Resources/README-Lite.md >
# Reset: defaults remove wang.jianing.app.OpenInTerminal-Lite LiteDefaultTerminal
#        defaults remove wang.jianing.app.OpenInEditor-Lite LiteDefaultEditor

set -euo pipefail

set_terminal() { defaults write wang.jianing.app.OpenInTerminal-Lite LiteDefaultTerminal "$1"; }
set_editor() { defaults write wang.jianing.app.OpenInEditor-Lite LiteDefaultEditor "$1"; }

case "${1:-}" in
  alacritty) set_terminal Alacritty ;;
  ghostty) set_terminal Ghostty ;;
  wezterm) set_terminal WezTerm ;;
  iterm2)
    set_terminal iTerm
    # Open a new window
    defaults write com.googlecode.iterm2 OpenFileInNewWindows -bool true
    ;;
  coteditor) set_editor CotEditor ;;
  typora) set_editor Typora ;;
  *)
    echo "Usage: $0 alacritty|ghostty|wezterm|iterm2|coteditor|typora" >&2
    exit 2
    ;;
esac
