#!/usr/bin/env bash
# -*- coding: utf-8 -*-
# vim: set ft=sh et ts=4 sw=4 sts=4:
# ----------------------------------------------------------------------------#
#                           _                               _
#              __ _   ___  | |  __ _  _ __    __ _     ___ | |__
#             / _` | / _ \ | | / _` || '_ \  / _` |   / __|| '_ \
#            | (_| || (_) || || (_| || | | || (_| | _ \__ \| | | |
#             \__, | \___/ |_| \__,_||_| |_| \__, |(_)|___/|_| |_|
#             |___/                          |___/
#
#
# Author: Serhat Teker <me@serhatteker.com>
# Source: https://github.com/SerhatTeker/dotfiles
#
# Install go with brew and the go tools listed in golang/tools.txt
# ----------------------------------------------------------------------------#

# Bash safeties: exit on error, no unset variables, pipelines can't hide errors
set -o errexit
set -o nounset
set -o pipefail

# Locate the root directory
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Locate the repo root; common.sh sets ROOT again, so keep our own
REPO_ROOT="$(cd "${ROOT}/.." && pwd)"

# shellcheck disable=1091
source "${ROOT}/common.sh"

# One `go install` argument per line, e.g. github.com/simonw/showboat@latest.
# GOLANG_TOOLS_FILE points it at another list.
TOOLS_FILE="${GOLANG_TOOLS_FILE:-${REPO_ROOT}/golang/tools.txt}"

# Install {{{

install_go() {
    if command_exists go; then
        info "go already installed: $(command -v go)"
        return
    fi

    command_exists brew || abort "Homebrew not installed, install it first!"

    msg "go not installed, installing with brew"
    brew install go

    command_exists go || abort "go still not found after brew install go"
}

# Where `go install` puts binaries: GOBIN, else the first GOPATH entry's bin
go_bin_dir() {
    local gobin
    gobin="$(go env GOBIN)"

    if [[ -n "${gobin}" ]]; then
        echo "${gobin}"
        return
    fi

    local gopath
    gopath="$(go env GOPATH)"
    echo "${gopath%%:*}/bin"
}

# Binary name of a go install argument: the last path part before `@`.
# A major version suffix (.../v2) is skipped, the same as go does.
tool_name() {
    local pkg="${1%@*}"
    local name="${pkg##*/}"

    if [[ "${name}" =~ ^v[0-9]+$ ]]; then
        pkg="${pkg%/*}"
        name="${pkg##*/}"
    fi

    echo "${name}"
}

install_tools() {
    local bin_dir line name
    bin_dir="$(go_bin_dir)"

    while IFS= read -r line || [[ -n "${line}" ]]; do
        # Drop comments and surrounding whitespace, skip empty lines
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "${line}" ]] && continue

        name="$(tool_name "${line}")"

        if [[ -x "${bin_dir}/${name}" ]]; then
            info "${name} already in ${bin_dir}, skipped"
            continue
        fi

        msg "installing ${name}: go install ${line}"
        go install "${line}"
    done <"${TOOLS_FILE}"
}
# }}}

main() {
    info "Go install started"

    is_macos || abort "golang.sh supports macOS only"

    install_go
    mkdir -p "${HOME}/go" # GOPATH
    install_tools

    success "go and go tools installed"
}

main
