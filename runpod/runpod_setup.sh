#!/bin/bash
set -euo pipefail

# On a fresh Pod, pipe to bash for regular inference or bash -s -- nnceptor.
profile=${1-inference}
if (( $# > 1 )) || [[ $profile != inference && $profile != nnceptor ]]; then
    echo "Usage: runpod_setup.sh [inference|nnceptor]" >&2
    exit 2
fi
cd "$HOME"
if [[ ! -d git/dotfiles/.git ]]; then
    mkdir -p git
    git clone https://github.com/constanzafierro/dotfiles.git git/dotfiles
fi
exec bash "$HOME/git/dotfiles/runpod/setup_common.sh" "$profile"
