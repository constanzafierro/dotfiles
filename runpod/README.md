# RunPod setup notes

The three scripts serve different kinds of work on a fresh Linux Pod. Keep the
entry points usable from a pipe because the Pod starts without a dotfiles
checkout. Work from the home directory (normally `/root`). The scripts reuse
`~/git/dotfiles` without pulling over local edits. When reusing an older Pod,
check the checkout and update it yourself before running a newer script.

## Which setup to use

[Launch commands](../README.md#runpod) are in the main README. Pick a profile
when creating the Pod. Rerun the same script if installation is interrupted.
Use a fresh Pod when changing profiles so that earlier packages do not leak
into a new environment. Existing environments with a different Python version
are left intact and setup stops with an error.

Each profile uses one Python 3.12 environment at `~/.venv`.

| Entry point | What `sv` activates |
| --- | --- |
| `runpod_simple_setup.sh` | ipykernel, HF CLI and W&B |
| `runpod_setup.sh` | API inference, vLLM and Transformers patching |
| `runpod_setup.sh nnceptor` | NNceptor patching with vLLM 0.33.0 |
| `runpod_axolotl_setup.sh` | Axolotl, DeepSpeed and FlashAttention |

Run `sv` from home and select the `venv` kernel in Jupyter. In `rules-learning`,
run these checks from the repository root before a long job.

```bash
export PYTHONPATH="$PWD"
# Inference Pod
python -c 'import torch, transformers, peft, inference.utils_inference; print(torch.__version__, torch.cuda.device_count())'
python inference/api_inference.py --help
python inference/patching_inference.py --help
python inference/vllm_inference.py --help
vllm --version

# NNceptor Pod
python -c 'from nnsight.modeling.vllm import VLLM; import inference.utils_inference, inference.model_loading, patching.nnceptor'
python inference/patching_inference.py --help

# Training Pod
python -c 'import torch, axolotl, deepspeed, flash_attn; print(torch.__version__, torch.cuda.device_count())'
```

On a training Pod, run a small example and
validate the training config before starting a full job. CPU-side metadata
checks do not validate CUDA, compiled extensions, or model behavior.

## Credentials and shell startup

Choose either of these approaches, or use both with different variables.

- Set tokens once in [RunPod Secrets](https://docs.runpod.io/pods/templates/secrets).
  In a saved Pod template, use the key icon to map only the secrets needed for
  the job to environment variables such as `HF_TOKEN` and `WANDB_API_KEY`.
- Paste shell assignments into a private file with `(umask 077; touch ~/.env_vars)`,
  `chmod 600 ~/.env_vars` and `nano ~/.env_vars`. Quote values as shell strings.
  This file is sourced as trusted code. Assignments there take precedence over
  inherited values. Use shell syntax accepted by both Bash and Zsh.

Do not put token values in this repo, a kernelspec, or a copy under the project.
The original installers printed the whole private file and appended it to
`config/zshrc.sh`, which is tracked. Only the instruction to source the private
file belongs in `~/.zshrc`. On an old Pod, check `git -C ~/git/dotfiles status --short`
before committing. Updating the scripts cannot remove earlier copies. Rotate any
credentials you previously exposed.

Interactive Bash sessions that read `~/.bashrc` switch to Zsh automatically.
Login sessions start in your home directory. New tmux panes keep their
requested working directory. Use `bash --norc` for an interactive Bash prompt.

`sv` activates `.venv` relative to the current directory. Run it at home before
changing into a project. The scripts use the existing Powerlevel10k theme and
configuration. Run `p10k configure` only if you want to change the prompt.
Use `hf auth whoami` to check authentication. Run `hf auth login` if you
didn't map a token. W&B reads `WANDB_API_KEY` from the process environment.

## Storage and dependencies

- Inference, NNceptor and training run `uv cache clean` after package installation. Use local
  Pod storage for the virtual environments and the uv cache. The cleanup
  clears the entire configured uv cache, so avoid pointing it at a shared
  cache. It frees space after installation, not during the initial download.
- To persist models without putting the login file on shared storage,
  optionally set `export HF_HUB_CACHE=/workspace/hf_cache/hub` in
  `~/.env_vars` when `/workspace` is a persistent mount. Jupyter receives
  `PATH`, `VIRTUAL_ENV`, and the values of `HF_HOME` and `HF_HUB_CACHE` when set.
  Tokens are not copied into kernelspecs. A kernel launched by a separate
  Jupyter server needs its own access to the template variables or HF login.
- Inference targets Linux x86_64 with CUDA 12.8 wheels.
  [Inference requirements](inference-requirements.txt) match Hendrix
  `weight-interp` for Torch 2.9.0, vLLM 0.11.2, Transformers 4.57.3, PEFT 0.15.2
  and Hugging Face Hub 0.36.0. Hendrix ran Python 3.11.13. The Pod uses 3.12
  and a pinned [safety-tooling revision](https://github.com/safety-research/safety-tooling/blob/ff26176c1b8c2fa16c76f465797b4d8ea6ef9812/pyproject.toml).
- [Three uv overrides](inference-overrides.txt) let safety-tooling share
  the environment with vLLM. They select OpenAI 2.14.0, Pydantic 2.12.5 and
  Anthropic 0.71.0. These overrides apply to the entire inference install.
  `uv pip check` will report the three mismatches with safety-tooling's
  metadata. Investigate any additional conflicts. Setup prints the exceptions,
  checks imports and runs `vllm --version`. Try a small request with each
  backend you plan to use and save `uv pip freeze` alongside experiment results.
- NNceptor targets Linux x86_64 and CUDA 13.0. Choose this profile on a
  fresh Pod because the regular inference profile pins a different vLLM.
  Keep the [NNsight revision and vLLM version](nnceptor-requirements.txt)
  aligned with `rules-learning/patching/benchmark_nnceptor/requirements.txt`.
  The shared prompt utilities import safety-tooling. Its dependencies need
  the [five overrides](nnceptor-overrides.txt) tested on Hendrix in
  `check_safetytooling.sh`. Expect metadata conflicts from those overrides.
  Setup checks the tracing and LoRA imports and CUDA visibility.
- Training targets Linux x86_64, CUDA 13.0 and Torch 2.14.
  [Axolotl 0.22.0](https://pypi.org/project/axolotl/0.22.0/) needs Python
  3.12 or newer. It supplies the DeepSpeed version constraints through its
  extra. If Torch or CUDA changes, verify the [FlashAttention wheel](https://github.com/mjun0812/flash-attention-prebuild-wheels/releases/tag/v0.10.0)
  and its checksum against Python, architecture, Torch and CUDA together.
  The previous wheel targeted Python 3.11 and Torch 2.8 and cannot be reused.

## Maintenance decisions

- Keep shared installation logic in `setup_common.sh`. Virtual environments
  belong on local Pod storage. Store model downloads and durable results on
  a mounted volume. Changing Pods means reinstalling local packages.
- The previous scripts forced NumPy 2.2 at the end, possibly for an Axolotl or
  LoRA compatibility problem. The original cause is unconfirmed. Let each
  environment resolve NumPy alongside its dependencies. If the problem recurs,
  record the exact error, Python, CUDA, Torch, NumPy, Axolotl and PEFT versions
  and constrain only the affected environment.
- The custom Dockerfile and entrypoint are a separate workflow. The curl
  commands use the running Pod image and do not build that image or invoke
  its entrypoint.

## Checking a pre-existing experiment

For the TOS patching resume, match the `torch`, `transformers` and `peft`
versions in the saved run's `args.json` before spending GPU time. For example,
after setting `RUN` to the downloaded split folder, run these checks inside
the activated environment.

```bash
jq '.model_info.model.packages' "$RUN/args.json"
python - <<'PY'
from importlib.metadata import version
for package in ("torch", "transformers", "peft"):
    print(package, version(package))
PY
```

The runner validates package versions as well as model and dataset revisions.
For a full rerun under newer libraries, use a separate output directory, retain
the prior results, and match the original prompts, split, model and dataset
revisions, patch settings and decoding parameters.
A working import alone does not establish that an interrupted run can be resumed.
Keep the original settings and preserve the original journal.
