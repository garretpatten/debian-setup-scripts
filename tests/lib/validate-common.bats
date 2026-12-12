#!/usr/bin/env bats
# Unit tests for scripts/lib/validate-common.sh, the shared validate-gate
# helpers: output format, failure counting, check_command / check_path /
# check_grep, and the dotfiles-clone checks (clone_root, check_clone_path).
# Each @test runs in its own subshell, so per-test state changes are intentional.
# shellcheck disable=SC2030,SC2031

setup() {
    load ../helpers/setup
    common_setup
    # shellcheck source=../../scripts/lib/validate-common.sh
    source "$REPO_ROOT/scripts/lib/validate-common.sh"
}

teardown() {
    common_teardown
}

# Expected pass/fail lines, formatted exactly like validate-common.sh.
ok_line() {
    if [[ -n "${2:-}" ]]; then
        printf '  ok  %-28s %s' "$1" "$2"
    else
        printf '  ok  %s' "$1"
    fi
}

fail_line() {
    printf '  FAIL %-28s %s' "$1" "${2:-}"
}

@test "section prints the banner" {
    run section 'Packages'
    assert_success
    assert_output --partial '== Packages =='
}

@test "pass prints ok with the name, padded when a detail is present" {
    run pass curl
    assert_success
    assert_output "  ok  curl"
    run pass bat 'bat 0.24.0'
    assert_success
    assert_output "$(ok_line bat 'bat 0.24.0')"
}

@test "fail prints FAIL on stderr and counts the failure" {
    run --separate-stderr fail curl 'expected: curl --version'
    assert_success
    # shellcheck disable=SC2154 # $stderr is set by run --separate-stderr
    assert_equal "$stderr" "$(fail_line curl 'expected: curl --version')"
    fail curl 'expected: curl --version' 2>/dev/null
    assert_equal "$FAILURES" 1
}

@test "check_path passes for an existing path and fails for a missing one" {
    touch "$SANDBOX/a-file"
    run check_path a-file "$SANDBOX/a-file"
    assert_success
    assert_output "$(ok_line a-file "$SANDBOX/a-file")"
    run --separate-stderr check_path missing "$SANDBOX/not-here"
    assert_success
    # shellcheck disable=SC2154 # $stderr is set by run --separate-stderr
    assert_equal "$stderr" "$(fail_line missing "missing path: $SANDBOX/not-here")"
}

@test "check_grep matches a pattern in a file and fails otherwise" {
    printf 'min-release-age=7\n' >"$SANDBOX/npmrc"
    run check_grep npm-cooldown "$SANDBOX/npmrc" '^min-release-age=7$'
    assert_success
    assert_output "$(ok_line npm-cooldown "$SANDBOX/npmrc")"
    run --separate-stderr check_grep npm-cooldown "$SANDBOX/npmrc" '^nope$'
    assert_success
    run --separate-stderr check_grep gone "$SANDBOX/no-file" 'x'
    # shellcheck disable=SC2154 # $stderr is set by run --separate-stderr
    assert_equal "$stderr" "$(fail_line gone "missing file: $SANDBOX/no-file")"
}

@test "clone_root reads ~/.dotfiles_path and falls back to ~/Projects/dotfiles" {
    run clone_root
    assert_output "$HOME/Projects/dotfiles"
    printf '%s\n' "$SANDBOX/custom-clone" >"$HOME/.dotfiles_path"
    run clone_root
    assert_output "$SANDBOX/custom-clone"
}

@test "check_clone_path passes for a path linked into the clone and fails otherwise" {
    mkdir -p "$HOME/Projects/dotfiles/config/nvim" "$HOME/.config" "$SANDBOX/elsewhere"
    ln -s "$HOME/Projects/dotfiles/config/nvim" "$HOME/.config/nvim"
    run check_clone_path nvim "$HOME/.config/nvim"
    assert_success
    assert_output "$(ok_line nvim "$HOME/.config/nvim -> $HOME/Projects/dotfiles/config/nvim")"
    ln -s "$SANDBOX/elsewhere" "$HOME/.config/other"
    run --separate-stderr check_clone_path other "$HOME/.config/other"
    assert_success
    # shellcheck disable=SC2154 # $stderr is set by run --separate-stderr
    assert_equal "$stderr" "$(fail_line other "not linked into the clone: $HOME/.config/other")"
    run --separate-stderr check_clone_path gone "$HOME/.config/gone"
    assert_equal "$stderr" "$(fail_line gone "missing path: $HOME/.config/gone")"
    check_clone_path other "$HOME/.config/other" 2>/dev/null
    assert_equal "$FAILURES" 1
}

@test "finish_validation exits 0 when nothing failed" {
    run finish_validation 'Gate validation'
    assert_success
    assert_output "$(printf '\nGate validation passed.')"
}

@test "finish_validation reports the failure count and exits 1" {
    fail one 'not found' 2>/dev/null
    fail two 2>/dev/null
    run --separate-stderr finish_validation 'Gate validation'
    assert_failure 1
    # shellcheck disable=SC2154 # $stderr is set by run --separate-stderr
    assert_equal "$stderr" "Gate validation failed: 2 check(s)."
}
