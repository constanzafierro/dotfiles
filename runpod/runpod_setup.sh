#!/bin/bash
set -euo pipefail

# Also works when streamed directly into bash on a new Pod.
cd "$HOME"
if [[ ! -d git/dotfiles/.git ]]; then
    mkdir -p git
    git clone https://github.com/constanzafierro/dotfiles.git git/dotfiles
fi
exec bash "$HOME/git/dotfiles/runpod/setup_common.sh" inference
