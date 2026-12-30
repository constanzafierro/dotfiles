# dotfiles
ZSH, Tmux, Vim and ssh setup on both local/remote machines.

## Installation

### RunPod

On a fresh Linux Pod, choose **one** setup. Each command clones these dotfiles
into `~/git/dotfiles` if needed. Run from your home directory on the Pod as root.
Use a Linux x86_64 Pod with a driver supporting CUDA 12.8 for regular inference
or CUDA 13.0 for NNceptor.
Training needs a CUDA 13.0 development image with a compatible driver and compiler.

```bash
# Regular inference and Transformers patching
curl -fsSL https://raw.githubusercontent.com/constanzafierro/dotfiles/master/runpod/runpod_setup.sh | bash

# NNceptor patching (choose this on a fresh Pod for direct vLLM tracing)
curl -fsSL https://raw.githubusercontent.com/constanzafierro/dotfiles/master/runpod/runpod_setup.sh | bash -s -- nnceptor

# Training with Axolotl, DeepSpeed and FlashAttention
curl -fsSL https://raw.githubusercontent.com/constanzafierro/dotfiles/master/runpod/runpod_axolotl_setup.sh | bash

# Lightweight notebooks
curl -fsSL https://raw.githubusercontent.com/constanzafierro/dotfiles/master/runpod/runpod_simple_setup.sh | bash
```

Set `HF_TOKEN` and, if needed, `WANDB_API_KEY` in the Pod template using RunPod
Secrets, or paste your exports into a private `~/.env_vars` before setup. See
[RunPod setup notes](runpod/README.md) for private file permissions, storage,
package choices and troubleshooting.

After setup, run the following in Zsh. The existing Powerlevel10k config is ready to use.

```bash
cd ~
sv
python --version
python -c 'import ipykernel'
hf auth whoami     # If no token is configured, run hf auth login first.
# Optional GitHub setup for cloning private repos
~/git/dotfiles/runpod/setup_github.sh "you@example.com" "your-github-username"
```

Each profile uses one Python 3.12 environment at `~/.venv`. On an inference Pod,
`sv` activates API inference, vLLM and patching together. On a training Pod,
it activates Axolotl, DeepSpeed and FlashAttention.

### Other machines

### Step 1
Install dependencies (e.g. oh-my-zsh and related plugins), you can specify options to install specific programs: tmux, zsh, note that your dev-vm will already have tmux and zsh installed so you don't need to provide any options in this case, but you may need to provide these if you are installing locally. 

Installation on a mac machine requires homebrew so install this [from here](https://brew.sh/) first if you haven't already.

```bash
# Install dependencies (remove tmux or zsh if you don't need to install them)
./install.sh --tmux --zsh
```

### Step 2
Deploy (e.g. source aliases for .zshrc, apply oh-my-zsh settings etc..)
```bash
# Remote linux machine
./deploy.sh  
# (optional) Deploy with extra aliases (useful for remote machines where you want specific aliases)
./deploy.sh --aliases=speechmatics
# (optional) Include simple vimrc 
./deploy.sh --vim
```

### Step 3
This set of dotfiles uses the powerlevel10k theme for zsh, this makes your terminal look better and adds lots of useful features, e.g. env indicators, git status etc...

Note that as the provided powerlevel10k config uses special icons it is *highly recommended* you install a custom font that supports these icons. A guide to do that is [here](https://github.com/romkatv/powerlevel10k#meslo-nerd-font-patched-for-powerlevel10k). Alternatively you can set up powerlevel10k to not use these icons (but it won't look as good!)

This repo comes with a preconfigured powerlevel10k theme in [`./config/p10k.zsh`](./config/p10k.zsh) but you can reconfigure this by running `p10k configure` which will launch an interactive window. 


When you get to the last two options below
```
Powerlevel10k config file already exists.
Overwrite ~/git/dotfiles/config/p10k.zsh?
# Press y for YES

Apply changes to ~/.zshrc?
# Press n for NO 
```

## Getting to know these dotfiles

* Any software or command line tools you need, add them to the [install.sh](./install.sh) script. Try adding a new command line tool to the install script.
* Any new plugins or environment setup, add them to the [config/zshrc.sh](./config/zshrc.sh) script.
* Any aliases you need, add them to the [config/aliases.sh](./config/aliases.sh) script. Try adding your own alias to the bottom of the file. For example, try setting `cd1` to your most used git repo so you can just type `cd1` to get to it.
* Any setup you do in a new RunPod, add it to [runpod/runpod_setup.sh](./runpod/runpod_setup.sh).

## Docker image for runpod

To build the docker image for runpod, you can run the following command:

```bash
export DOCKER_DEFAULT_PLATFORM=linux/amd64
docker build -f runpod/johnh_dev.Dockerfile -t jplhughes1/runpod-dev .

# Build with buildx
docker buildx create --name mybuilder --use
docker buildx build --platform linux/amd64 -f runpod/johnh_dev.Dockerfile -t jplhughes1/runpod-dev . --push

```

To test it

```bash
docker run -it -v $PWD/runpod/entrypoint.sh:/dotfiles/runpod/entrypoint.sh -e USE_ZSH=true jplhughes1/runpod-dev /bin/zsh
```

To push it to docker hub

```bash
docker push jplhughes1/runpod-dev
```

