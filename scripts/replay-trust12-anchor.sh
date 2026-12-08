#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-3-Clause
#
# Replay the TRUST 1.2 gate on the TRUST 1.2 anchor commit with the anchor's own scripts.
#
# TRUST 1.2 completion evidence binds the source, theories, runtimes, and receipts of one commit
# (evidence/trust12-anchor-v1.json). Later trees do not run the TRUST 1.2 gate on themselves; this
# script checks out the anchor into a detached worktree, rebuilds it, requires the anchor runtimes
# to be reproduced, and runs the anchor's ledger, policy, runtime binding, obligation ledger, lane
# index, and required evidence controls unchanged. It changes nothing in the calling clone except
# the temporary worktree registration, which it removes on exit.
#
# Requirements: full Git history, Foundry 1.7.1, Node.js 24 with pnpm, Python 3.12 or later, and
# network access for the pinned T-REX and SDK packages unless they are already cached.
#
# Usage: bash scripts/replay-trust12-anchor.sh [WORK_DIRECTORY]
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
record="$repo_root/evidence/trust12-anchor-v1.json"
anchor=$(node -e 'process.stdout.write(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).anchorCommit)' "$record")
test "${#anchor}" -eq 40
work_parent=${1:-$(mktemp -d)}
mkdir -p "$work_parent"
worktree="$work_parent/trust12-anchor"
test ! -e "$worktree"

cleanup() {
  git -C "$repo_root" worktree remove --force "$worktree" >/dev/null 2>&1 || true
  git -C "$repo_root" worktree prune >/dev/null 2>&1 || true
}
trap cleanup EXIT

git -C "$repo_root" merge-base --is-ancestor "$anchor" HEAD
node "$repo_root/scripts/verify-trust12-anchor.mjs" >/dev/null
git -C "$repo_root" worktree add --detach "$worktree" "$anchor" >/dev/null
cd "$worktree"
test "$(git rev-parse HEAD)" = "$anchor"

step() { printf '\n== %s\n' "$*"; }

step "SDK dependencies of the anchor"
pnpm --dir sdk install --frozen-lockfile --ignore-scripts
step "Build the anchor and enforce the size gate"
forge build --sizes
step "Prepare the pinned T-REX integration input"
python3 scripts/prepare-trex-integration.py
step "Preserved runtimes of the anchor (TrustToken, ERC-3643 Partial adapter and governor)"
python3 scripts/check-trust12-runtime-identity.py
node -e '
const fs = require("fs");
const { createHash } = require("crypto");
const record = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
for (const [name, expected] of Object.entries(record.anchorIdentity.runtimes)) {
  const artifact = JSON.parse(fs.readFileSync(`out/${name}.sol/${name}.json`, "utf8"));
  const runtime = Buffer.from(artifact.deployedBytecode.object.replace(/^0x/, ""), "hex");
  const digest = createHash("sha256").update(runtime).digest("hex");
  if (digest !== expected.runtimeSha256 || runtime.length !== expected.runtimeBytes) {
    throw new Error(`anchor runtime not reproduced: ${name} ${digest} ${runtime.length}`);
  }
  console.log(`${name} runtime reproduced: ${digest} (${runtime.length} bytes)`);
}' "$record"
step "TRUST 1.2 conditional evidence ledger"
python3 scripts/verify-trust12-evidence.py
step "Runtime bridge and runtime binding of the anchor"
node scripts/generate-runtime-bridge-v2.mjs --check
node scripts/generate-runtime-binding-v3.mjs --check
node scripts/verify-runtime-binding-v3.mjs --replay
step "Central obligation ledger of the anchor"
node scripts/verify-obligation-ledger-v3.mjs
step "Lane index of the anchor"
node scripts/verify-current-profile-release-v3.mjs
node scripts/verify-current-profile-release-v3.mjs --self-test
step "TRUST 1.2 required evidence controls"
node scripts/test-trust12-required.mjs
step "The replay left the anchor tree unchanged"
git diff --exit-code
printf '\nTRUST 1.2 anchor replay PASS: %s\n' "$anchor"
