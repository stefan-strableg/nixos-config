#!/usr/bin/env bash

if [[ -f flake.nix ]]; then
    echo -en ">> Checking flake...\r"

    if grep -qi microsoft /proc/version 2>/dev/null; then
        echo ">> WSL detected. Ignoring flake's vscode target."
        nix develop -c code .
    elif nix eval .#vscode.drvPath &>/dev/null; then
        echo ">> Flake's vscode target detected. Opening VSCode in flake environment."
        nix develop .#vscode -c code .
    else
        echo ">> Flake.nix detected. Opening VSCode in flake environment."
        nix develop -c code .
    fi
elif [[ -d .devcontainer ]]; then
    echo ">> Devcontainer detected. Opening VSCode. Please manually open the Devcontainer."
    code .
else
    echo ">> Opening VSCode."
    code .
fi