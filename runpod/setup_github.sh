#!/bin/bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 || -z "$1" || -z "$2" ]]; then
    echo "Usage: $0 EMAIL USERNAME [REPOSITORY_URL]" >&2
    exit 2
fi
git config --global user.email "$1"
git config --global user.name "$2"

key="$HOME/.ssh/id_ed25519"
if [[ ! -e "$key" && ! -e "$key.pub" ]]; then
    mkdir -p "$HOME/.ssh"
    ssh-keygen -t ed25519 -C "$1" -f "$key"
elif [[ ! -f "$key" || ! -f "$key.pub" ]]; then
    echo "Incomplete SSH key pair at $key. Check the existing files before continuing." >&2
    exit 1
fi
cat "$key.pub"
response=""
until [[ $response =~ ^([yY][eE][sS]|[yY])$ ]]; do
    read -r -p "Is this public key registered at https://github.com/settings/keys? (y/yes) " response
done

if [[ -n ${3:-} ]]; then
    repo_name=$(basename "$3" .git)
    if [[ ! -d "$repo_name/.git" ]]; then
        git clone -- "$3" "$repo_name"
    elif [[ $(git -C "$repo_name" remote get-url origin) != "$3" ]]; then
        echo "Existing checkout $repo_name has a different origin." >&2
        exit 1
    fi
    cd "$repo_name"
    uv pip install -r requirements.txt
fi
