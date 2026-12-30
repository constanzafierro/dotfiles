#!/bin/bash
# Called by the three curl-friendly entry points after cloning the dotfiles.
set -euo pipefail

profile=${1:?Expected notebook, inference, nnceptor or training}
case "$profile" in
    notebook|inference|nnceptor|training) ;;
    *) echo "Unknown RunPod profile: $profile" >&2; exit 2 ;;
esac
cd "$HOME"
dotfiles="$HOME/git/dotfiles"

# RunPod template variables are inherited. A private file can supplement them.
if [[ -f "$HOME/.env_vars" ]]; then
    set -a
    source "$HOME/.env_vars"
    set +a
fi

# install.sh handles zsh, tmux, the other Linux utilities, uv and shell plugins.
apt-get update
apt-get install -y sudo btop
touch "$HOME/.zshrc"
KEEP_ZSHRC=yes "$dotfiles/install.sh" --zsh --tmux
export PATH="$HOME/.local/bin:$PATH"

ensure_python_env() {
    local env_dir=$1
    if [[ ! -e "$env_dir" ]]; then
        uv venv --python 3.12 "$env_dir"
    elif [[ ! -x "$env_dir/bin/python" || ! -f "$env_dir/pyvenv.cfg" ]] ||
         ! "$env_dir/bin/python" -c 'import sys; sys.exit(sys.version_info[:2] != (3, 12))'; then
        echo "Expected a Python 3.12 virtual environment at $env_dir. Existing files were kept." >&2
        exit 1
    fi
}

ensure_python_env "$HOME/.venv"
source "$HOME/.venv/bin/activate"

if [[ "$profile" = notebook ]]; then
    uv pip install ipykernel wandb huggingface-hub
elif [[ "$profile" = training ]]; then
    # Linux x86_64, CPython 3.12, CUDA 13.0 and Torch 2.14.
    flash_url='https://github.com/mjun0812/flash-attention-prebuild-wheels/releases/download/v0.10.0/flash_attn-2.8.3%2Bcu130torch2.14-cp312-cp312-linux_x86_64.whl'
    flash_digest='623308fbb31944b6c312b0cc0c500d73d41e5c41e9d8933c27d290e0ca45caac'
    uv pip install 'torch==2.14.0' 'axolotl[deepspeed]==0.22.0' \
        "$flash_url#sha256=$flash_digest" ipykernel wandb huggingface-hub
    uv cache clean
elif [[ "$profile" = nnceptor ]]; then
    # Use vLLM's default CUDA wheels, separate from the cu128 inference stack.
    uv pip install --python "$HOME/.venv/bin/python" \
        --overrides "$dotfiles/runpod/nnceptor-overrides.txt" \
        -r "$dotfiles/runpod/nnceptor-requirements.txt"
    uv cache clean

    python - <<'PY'
import torch, vllm, datasets, wandb
from nnsight.modeling.vllm import VLLM
from safetytooling.data_models import ChatMessage, MessageRole, Prompt
from transformers import AutoConfig, AutoTokenizer
from vllm.lora.request import LoRARequest
from vllm.platforms import current_platform

torch.cuda.init()
if not current_platform.is_cuda():
    raise SystemExit(f"vLLM did not detect CUDA (platform {current_platform})")
print(f"NNceptor uses Torch {torch.__version__}, CUDA {torch.version.cuda}, "
      f"vLLM {vllm.__version__}, {torch.cuda.device_count()} GPUs")
PY
else
    uv pip install --python "$HOME/.venv/bin/python" --torch-backend cu128 \
        --overrides "$dotfiles/runpod/inference-overrides.txt" \
        -r "$dotfiles/runpod/inference-requirements.txt"
    uv cache clean

    # Report the deliberate exceptions before checking the affected imports.
    python - <<'PY'
from importlib.metadata import requires, version
from packaging.requirements import Requirement

for req in map(Requirement, requires("safetytooling")):
    if req.name in {"openai", "pydantic", "anthropic"}:
        print(f"safety-tooling declares {req}, using {req.name} {version(req.name)}")

import torch, transformers, peft, vllm
from transformers import AutoModelForCausalLM, AutoTokenizer
from peft import PeftModel
from safetytooling.apis import InferenceAPI
from safetytooling.apis.inference.anthropic import AnthropicModelBatch
from safetytooling.apis.inference.openai.batch_api import OpenAIModelBatch
from safetytooling.data_models import ChatMessage, MessageRole, Prompt
PY
    "$HOME/.venv/bin/vllm" --version
fi

kernel_args=(--user --name=venv)
for name in PATH VIRTUAL_ENV HF_HOME HF_HUB_CACHE; do
    if [[ -n ${!name:-} ]]; then
        kernel_args+=(--env "$name" "${!name}")
    fi
done
python -m ipykernel install "${kernel_args[@]}"

# deploy.sh replaces the rc files and starts a shell. Preserve existing Pod edits
# and add only missing lines, without writing any values into the checkout.
append_once() {
    local file=$1 line=$2
    if [[ ! -f "$file" ]] || ! grep -Fqx -- "$line" "$file"; then
        printf '\n%s\n' "$line" >> "$file"
    fi
}
append_once "$HOME/.tmux.conf" "source $dotfiles/config/tmux.conf"
# RunPod connections can start Bash even after chsh. Leave scripts and -c commands alone.
append_once "$HOME/.bashrc" 'if [[ -n ${BASH_VERSION:-} && $- == *i* && -z ${BASH_EXECUTION_STRING:-} ]] && command -v zsh >/dev/null; then exec zsh -l; fi'
# tmux reads SHELL when it starts. Keep its panes in their requested directories.
append_once "$HOME/.zshrc" 'export SHELL="$(command -v zsh)"'
append_once "$HOME/.zshrc" 'if [[ -o login && -z ${TMUX:-} ]]; then cd ~; fi'
append_once "$HOME/.zshrc" "source $dotfiles/config/zshrc.sh"
append_once "$HOME/.zshrc" 'if [[ -f "$HOME/.env_vars" ]]; then set -a; source "$HOME/.env_vars"; set +a; fi'
append_once "$HOME/.zshrc" 'bindkey "^U" backward-kill-line'
git config --global core.excludesfile /workspace/.gitignore_global
chsh -s "$(command -v zsh)"

if [[ "$profile" = training ]]; then
    curl -fsSL https://claude.ai/install.sh | bash
fi

echo "RunPod $profile setup complete. Run sv from your home directory."
if [[ -t 1 && -r /dev/tty ]]; then
    exec zsh -il </dev/tty
fi
