#!/usr/bin/env bats
# Data-file lint over the real dotfiles manifest. The dispatcher silently
# ignores unknown manifest kinds, so a typo is invisible until a real install;
# this catches it at unit speed.

setup() {
    load ../helpers/setup
    common_setup
}

teardown() {
    common_teardown
}

@test "dotfiles.manifest entries are well-formed file or link lines" {
    # Sources live in the standalone ~/Projects/dotfiles clone, not in this
    # repository, so only the line format is checked here.
    local errors="" line kind rel_src dest
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^[[:space:]]*# ]] || [[ -z "${line// /}" ]]; then
            continue
        fi
        read -r kind rel_src dest _unused <<<"$line"
        if [[ ("$kind" != file && "$kind" != link) || -z "$rel_src" || -z "$dest" ]]; then
            errors+="expected 'file|link <src> <dest>': $line"$'\n'
            continue
        fi
        if [[ "${rel_src:0:1}" == "/" || "$rel_src" == *..* ]]; then
            errors+="source must be relative to the dotfiles clone: $line"$'\n'
        fi
        if [[ "${dest:0:1}" != "~" && "${dest:0:1}" != "/" ]]; then
            errors+="destination must start with ~ or /: $line"$'\n'
        fi
    done <"$REPO_ROOT/src/scripts/config/dotfiles.manifest"

    if [[ -n "$errors" ]]; then
        fail "$errors"
    fi
}
