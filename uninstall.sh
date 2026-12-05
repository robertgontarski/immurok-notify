#!/bin/bash
LABEL="pl.local.immurok-notify"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist" "$HOME/.local/bin/immurok-notify"
echo "Uninstalled."
