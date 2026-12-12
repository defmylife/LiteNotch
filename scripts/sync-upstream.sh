#!/usr/bin/env bash
# Bring Tang's main into the current fork branch (this fork only).
#
#   scripts/sync-upstream.sh             fetch, fast-forward main, merge into this branch
#   scripts/sync-upstream.sh --continue  after resolving code conflicts by hand
#
# Fixtures are generated, so their conflicts are never resolved by hand:
# they are regenerated once the code compiles. Code conflicts stop the
# script with the list of files. Nothing is pushed. UPSTREAM names Tang's
# remote (default `upstream`; in ../LiteNotch it is `origin`).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
export PATH=/opt/homebrew/opt/rustup/bin:$HOME/.cargo/bin:$PATH
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
up=${UPSTREAM:-upstream}

case "$(git config user.email)" in
*perceptra*) echo "Commit email is a company account; stop." >&2; exit 1 ;;
esac
branch=$(git branch --show-current)
[ "$branch" != main ] || { echo "Run on a fork branch, not main." >&2; exit 1; }

if [ "${1:-}" != --continue ]; then
    git fetch -q "$up"
    git config rerere.enabled true
    # main mirrors Tang's main and holds nothing of ours.
    git fetch -q . "$up/main:main" 2>/dev/null || echo "note: local main is checked out elsewhere or has diverged; not moved"
    if git merge-base --is-ancestor "$up/main" HEAD; then echo "$branch already has $up/main."; exit 0; fi
    git merge --no-ff --no-commit "$up/main" -m "Merge Tang's main into $branch" >/dev/null 2>&1 || true
fi

code=$(git diff --name-only --diff-filter=U | grep -v '^macos/Fixtures/' || true)
if [ -n "$code" ]; then
    echo "Resolve these, then run: scripts/sync-upstream.sh --continue"
    echo "$code"
    exit 1
fi

git checkout -q --theirs macos/Fixtures 2>/dev/null || true
cargo run -q -p litenotch-core --example fixtures -- macos/Fixtures >/dev/null
git add -A macos/Fixtures
if git rev-parse -q --verify MERGE_HEAD >/dev/null; then git commit -q --no-edit; fi

cargo fmt --all --check
cargo clippy -q --workspace --all-targets -- -D warnings
cargo test -q --workspace >/dev/null
cargo build -q --release -p litenotch-app
swift test --package-path macos >/dev/null 2>&1 || { echo "swift test failed; run it to see why" >&2; exit 1; }
xcrun swift format lint --strict --recursive macos/Sources macos/Tests
echo "Merged $up/main into $branch; checks pass. Nothing pushed."
