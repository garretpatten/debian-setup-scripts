#!/usr/bin/env bats
# Composition tests for the dotfiles-clone step of the orchestrators: the real
# run-config.sh and master.sh run against a sandbox tree of recording leaf
# stubs, asserting that the clone is ensured before any config or install
# phase runs. No network: the clone is pre-seeded as an empty git repository.
# shellcheck disable=SC2016 # stub bodies are literal on purpose

setup() {
    load ../helpers/setup
    common_setup
}

teardown() {
    common_teardown
}

# Stage a minimal src/scripts tree with the real lib helpers the orchestrators
# source. env.sh is replaced by a sandbox-safe stand-in that exports the same
# variables without writing under /tmp.
stage_scripts_tree() {
    STAGE_SCRIPTS="$SANDBOX/stage/src/scripts"
    mkdir -p "$STAGE_SCRIPTS/lib"
    cp "$LIB_DIR/run.sh" "$LIB_DIR/dotfiles-install.sh" "$LIB_DIR/zsh-login.sh" "$STAGE_SCRIPTS/lib/"
    cat >"$STAGE_SCRIPTS/lib/env.sh" <<'SCRIPT'
#!/bin/bash
export PROJECT_ROOT="$SANDBOX/stage"
export TEMP_DIR="$SANDBOX/tmp"
SCRIPT
    # Pre-seed the standalone dotfiles clone as an empty git repository so
    # ensure_dotfiles_clone never reaches the network.
    mkdir -p "$HOME/Projects/dotfiles"
    git -C "$HOME/Projects/dotfiles" init -q
}

# Write a recording stub for a leaf script (path relative to src/scripts/).
stub_leaf() {
    local rel="$1"
    local path="$STAGE_SCRIPTS/$rel"
    mkdir -p "$(dirname "$path")"
    cat >"$path" <<SCRIPT
#!/bin/bash
printf 'leaf %s\n' "$rel" >>"\$STUB_CALL_LOG"
SCRIPT
    chmod +x "$path"
}

@test "run-config.sh ensures the dotfiles clone and the zsh guard, then config/all.sh" {
    stage_scripts_tree
    cp "$REPO_ROOT/src/scripts/run-config.sh" "$STAGE_SCRIPTS/run-config.sh"
    stub_leaf config/all.sh
    run --separate-stderr bash "$STAGE_SCRIPTS/run-config.sh"
    assert_success
    # shellcheck disable=SC2154 # $stderr is set by run --separate-stderr
    assert_equal "$stderr" ""
    assert_equal "$(cat "$HOME/.dotfiles_path")" "$HOME/Projects/dotfiles"
    assert_stub_calls "leaf config/all.sh"
}

@test "master.sh ensures the dotfiles clone, then runs the phases in order" {
    stage_scripts_tree
    cp "$REPO_ROOT/src/scripts/master.sh" "$STAGE_SCRIPTS/master.sh"
    local leaf
    for leaf in install/preflight/all.sh config/system/all.sh config/home/all.sh \
        install/all.sh config/dev/all.sh config/security/all.sh config/shell/all.sh; do
        stub_leaf "$leaf"
    done
    run --separate-stderr bash "$STAGE_SCRIPTS/master.sh"
    assert_success
    assert_equal "$(cat "$HOME/.dotfiles_path")" "$HOME/Projects/dotfiles"
    assert_stub_calls \
        "leaf install/preflight/all.sh" \
        "leaf config/system/all.sh" \
        "leaf config/home/all.sh" \
        "leaf install/all.sh" \
        "leaf config/dev/all.sh" \
        "leaf config/security/all.sh" \
        "leaf config/shell/all.sh"
}

@test "install/all.sh runs dev/projects.sh in the asynchronous phase" {
    run grep -n '^    dev/projects.sh$' "$REPO_ROOT/src/scripts/install/all.sh"
    assert_success
}

@test "no script references the removed src/dotfiles submodule" {
    run grep -rn 'src/dotfiles\|git-submodules\|ensure_submodules_synced' \
        "$REPO_ROOT/src" "$REPO_ROOT/scripts" "$REPO_ROOT/.github"
    assert_failure
}
