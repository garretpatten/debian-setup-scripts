#!/bin/bash
# Shared setup for the bats unit tests. Load with: load ../helpers/setup

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$TESTS_DIR/.." && pwd)"
LIB_DIR="$REPO_ROOT/src/scripts/lib"
FIXTURES_DIR="$TESTS_DIR/fixtures"
export TESTS_DIR REPO_ROOT LIB_DIR FIXTURES_DIR

# bats-support, bats-assert and bats-file live in different places depending on
# how they were installed (bats-action, distro packages, manual clones).
BATS_LIB_PATH="${BATS_LIB_PATH:+$BATS_LIB_PATH:}/usr/lib:/usr/local/lib:/usr/lib/bats:/opt/homebrew/lib"
export BATS_LIB_PATH

common_setup() {
    # run --separate-stderr needs bats >= 1.5.0.
    bats_require_minimum_version 1.5.0
    bats_load_library bats-support
    bats_load_library bats-assert
    bats_load_library bats-file

    SANDBOX="$(mktemp -d "${BATS_TMPDIR:-/tmp}/debian-setup-tests.XXXXXX")"
    export SANDBOX
    export HOME="$SANDBOX/home"
    export TEMP_DIR="$SANDBOX/tmp"
    export PROJECT_ROOT="$SANDBOX/project"
    mkdir -p "$HOME" "$TEMP_DIR" "$PROJECT_ROOT"
    unset XDG_CONFIG_HOME DOTFILES_HOME DOTFILES_REPO SYSTEM_SCRIPTS_HOME \
        SYSTEM_SCRIPTS_REPO GITHUB_USERNAME PROJECTS_DIR

    # Isolated git config so local seed repos (standing in for the dotfiles
    # and system-scripts remotes) never use host signing or user settings.
    export GIT_CONFIG_GLOBAL="$SANDBOX/gitconfig"
    export GIT_CONFIG_SYSTEM=/dev/null
    git config --file "$GIT_CONFIG_GLOBAL" user.email "test@example.com"
    git config --file "$GIT_CONFIG_GLOBAL" user.name "Test"
    git config --file "$GIT_CONFIG_GLOBAL" commit.gpgsign false
    git config --file "$GIT_CONFIG_GLOBAL" tag.gpgsign false
    git config --file "$GIT_CONFIG_GLOBAL" init.defaultBranch master

    export STUB_CALL_LOG="$SANDBOX/stub-calls.log"
    : >"$STUB_CALL_LOG"
}

common_teardown() {
    if [[ -n "${SANDBOX:-}" && -d "$SANDBOX" ]]; then
        rm -rf "$SANDBOX"
    fi
}

# Print the recorded stub calls (one per line).
stub_calls() {
    cat "$STUB_CALL_LOG"
}

# Assert the recorded stub calls equal the given lines, in order.
assert_stub_calls() {
    local expected=""
    if [[ $# -gt 0 ]]; then
        expected="$(printf '%s\n' "$@")"
    fi
    assert_equal "$(stub_calls)" "$expected"
}
