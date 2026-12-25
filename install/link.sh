#!/usr/bin/env bash
# -*- coding: utf-8 -*-
# vim: set ft=sh et ts=4 sw=4 sts=4:
# ----------------------------------------------------------------------------#
#                           _ _       _          _
#                          | (_)_ __ | | __  ___| |__
#                          | | | '_ \| |/ / / __| '_ \
#                          | | | | | |   < _\__ \ | | |
#                          |_|_|_| |_|_|\_(_)___/_| |_|
#
#
# Author: Serhat Teker <me@serhatteker.com>
# Source: https://github.com/SerhatTeker/dotfiles
#
# Make soft links for bin to ~/.local/bin
# Make soft links for dotfiles configs to ~/.config
# ----------------------------------------------------------------------------#

# Bash safeties: exit on error, no unset variables, pipelines can't hide errors
set -o errexit
set -o nounset
set -o pipefail

# Locate the root directory
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck disable=1091
source "${ROOT}/install/common.sh"

# Link all configs
dot_configs() {
    declare -a arr=(
        "aerospace"
        "bat"
        "crit"
        "ghostty"
        "gh"
        "fd"
        "httpie"
        "kube" # TODO: link after docker & k8s installed
        "lsd"
        "rg"
        "node"
        # "nvim" # this will be NvChad
        "rofi"
        "tmux"  # done inside install/tmux.sh too
        "zsh"
    )

    for dir in "${arr[@]}"; do
        force_remove "${DOTFILES}/${dir}" "${XDG_CONFIG_HOME}/${dir}"
    done
}

# Link git files one by one, not the dir, so a private config can take over
git_configs() {
    local target="${XDG_CONFIG_HOME}/git"

    # Drop the old whole-dir link before linking files inside it
    [ -L "${target}" ] && unlink "${target}"
    mkdir -p "${target}"

    force_remove "${DOTFILES}/git/config" "${target}/config"
    force_remove "${DOTFILES}/git/ignore" "${target}/ignore"
}

# Link only herdr's config into a real dir, so another config can take over
# and herdr's runtime state (socket, session.json, logs) stays out of the repo
herdr_configs() {
    local target="${XDG_CONFIG_HOME}/herdr"

    # Drop the old whole-dir link before linking files inside it
    [ -L "${target}" ] && unlink "${target}"
    mkdir -p "${target}"

    # Keep a config link that points elsewhere: another config took over
    local source="${DOTFILES}/herdr/config.toml"
    local link="${target}/config.toml"
    if [ -L "${link}" ] && [ "$(readlink "${link}")" != "${source}" ]; then
        info "Keeping ${link}, it links to $(readlink "${link}")"
        return
    fi

    force_remove "${source}" "${link}"
}

# Link all bins
bins() {
    local source="${DOTFILES}/bin"
    local target="${XDG_BIN_HOME}"

    ln -sf "${source}/"* "${target}"
}

# other stuff
home_others() {
    force_remove "${DOTFILES}/ctags/.ctags" "${HOME}/.ctags"
    force_remove "${DOTFILES}/reldb/.sqliterc" "${HOME}/.sqliterc"
}

main() {
    dot_configs
    git_configs
    herdr_configs
    bins
    home_others

    success "All dotfiles linked"
}

main
