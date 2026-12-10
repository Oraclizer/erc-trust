// SPDX-License-Identifier: BSD-3-Clause

import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { extname, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { dirname } from "node:path";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const required = [
  "README.md",
  "LICENSE",
  "CONTRIBUTING.md",
  "SECURITY.md",
  "CODE_OF_CONDUCT.md",
  "SUPPORT.md",
  "GOVERNANCE.md",
  "DISCLAIMER.md",
  "CITATION.cff",
  "CHANGELOG.md",
  "FORMAL_VERIFICATION.md",
  "docs/ERC-DRAFT.md",
  "docs/ARCHITECTURE.md",
  "docs/COMMUNITY-REVIEW.md",
  "docs/INTEGRATION.md",
  "docs/PROFILES.md",
  "docs/PROOF-BOUND-IDENTIFIERS.md",
  "docs/assets/erc-trust-banner.svg",
  "docs/assets/erc-trust-banner-medium.svg",
  "docs/assets/erc-trust-banner-mobile.svg",
  "docs/assets/architecture-overview.svg",
  "docs/assets/architecture-action-flow.svg",
  "docs/assets/architecture-native-sequence.svg",
  "docs/assets/verification-architecture.svg",
  ".github/ISSUE_TEMPLATE/config.yml",
  ".github/ISSUE_TEMPLATE/documentation.yml",
  ".github/CODEOWNERS",
  ".github/PULL_REQUEST_TEMPLATE.md",
  ".github/dependabot.yml",
  ".github/workflows/identity.yml",
  ".github/workflows/proofs.yml",
  "schemas/receipt.schema.json",
  "vectors/conformance-v1.json",
  "sdk/package.json",
  "sdk/pnpm-lock.yaml",
  "evidence/trust-ref-matrix.md",
  "evidence/claim-matrix.md",
  "evidence/isabelle-solidity-applicability.md",
  "evidence/verification-summary.md",
  "evidence/release-manifest.json",
  "evidence/candidate-2/current-profile-release-index-v1.json",
  "evidence/candidate-2/current-profile-release-index-v2.json",
  "evidence/current-profile-release-index-v3.json",
  "evidence/evidence-mode.json",
  "evidence/evidence-expectations-v3.json",
  "evidence/mutation-definition-rebind-v1.json",
  "scripts/mutation-campaign-v1.json",
  "evidence/public-release/diet-manifest-v2.json",
  "evidence/public-release/diet-manifest-v1.json",
  "evidence/public-release/proof-bound-identifiers-v1.json",
  "evidence/public-release/supersession-manifest-v1.json",
];
const excludedSegments = new Set([
  ".git",
  ".certora_internal",
  ".kontrol",
  "cache",
  "dist",
  "kout",
  "node_modules",
  "out",
]);
const failures = [];
const proofBoundAllowlist = JSON.parse(readFileSync(
  resolve(root, "evidence", "public-release", "proof-bound-identifiers-v1.json"),
  "utf8",
));
const proofBoundPaths = new Map(proofBoundAllowlist.files.map((entry) => [entry.path, entry]));
const lifecycleTextExtensions = new Set([
  ".cff",
  ".conf",
  ".json",
  ".k",
  ".md",
  ".mjs",
  ".ps1",
  ".sol",
  ".spec",
  ".tex",
  ".thy",
  ".toml",
  ".ts",
  ".yaml",
  ".yml",
]);
const internalLifecyclePattern = /\b(?:M[1-9]\d*|G[1-9]\d*|FV\d+|RL-?\d+)\b/;
const internalSchemaPattern = /changedByM\d|g\d+Regression|fv\d+Rows/i;
const privateBranchPattern = /\b(?:sourceBranch|formerBranch|branch)\s*[:=]\s*["'](?:codex|claude)\//i;
const privateProcessPattern =
  /"root":\s*"ORACLIZER"|tools\/trust12\/|(?:^|[^A-Za-z0-9])(?:RL|FV)[-_]?\d+(?!\d)|(?:^|[^a-z0-9])(?:rl|fv)[-_]?\d+(?!\d)/;
const lifecycleScannerFiles = new Set([
  "docs/PROOF-BOUND-IDENTIFIERS.md",
  "evidence/public-release/diet-manifest-v1.json",
  "evidence/public-release/proof-bound-identifiers-v1.json",
  "evidence/public-release/supersession-manifest-v1.json",
  "scripts/verify-public-release-tree.mjs",
  "scripts/verify-public-surface.mjs",
  "scripts/verify-repository-health.mjs",
]);
const machineProofSaveJsonPattern =
  /^evidence\/candidate-2\/end-to-end-refinement\/kevm\/[^/]+\/(?:positive\/|negative\/)?save\/[0-9a-f]{64}\/(?:proof\.json|kcfg\/(?:kcfg\.json|nodes\/\d+\.json))$/;
const curatedRowProofJsonPattern =
  /^evidence\/candidate-2\/end-to-end-refinement\/row-bundles\/[^/]+\/artifacts\/(?:positive|negative)-(?:proof|kcfg|terminal-node-\d+)\.json$/;

function walk(absolute) {
  const relativePath = relative(root, absolute).replaceAll("\\", "/");
  if (relativePath && relativePath.split("/").some((part) => excludedSegments.has(part))) return [];
  if (statSync(absolute).isFile()) return [absolute];
  return readdirSync(absolute)
    .sort()
    .flatMap((entry) => walk(resolve(absolute, entry)));
}

for (const path of required) {
  if (!existsSync(resolve(root, path))) failures.push(`missing required file: ${path}`);
}
for (const [path, entry] of proofBoundPaths) {
  const absolute = resolve(root, path);
  if (!existsSync(absolute)) {
    failures.push(`proof-bound allowlist path missing: ${path}`);
    continue;
  }
  const actual = createHash("sha256").update(readFileSync(absolute)).digest("hex");
  if (actual !== entry.sha256) failures.push(`proof-bound allowlist hash drift: ${path}`);
}

const files = walk(root);
for (const absolute of files) {
  const path = relative(root, absolute).replaceAll("\\", "/");
  const extension = extname(path).toLowerCase();
  if (extension === ".json") {
    try {
      JSON.parse(readFileSync(absolute, "utf8"));
    } catch (error) {
      failures.push(`invalid JSON: ${path}: ${error.message}`);
    }
  }
  if (extension === ".sol") {
    const text = readFileSync(absolute, "utf8");
    if (!text.startsWith("// SPDX-License-Identifier:")) failures.push(`missing SPDX: ${path}`);
  }
  if ([".md", ".json", ".ts", ".sol", ".yml", ".yaml", ".mjs", ".ps1"].includes(extension)) {
    const text = readFileSync(absolute, "utf8");
    if (/C:\\Users\\|\/Users\/[^/]+\/|\/home\/[^/]+\//i.test(text)) {
      failures.push(`local absolute path: ${path}`);
    }
    if (/(CERTORAKEY\s*[:=]\s*[A-Za-z0-9_-]{12,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)/.test(text)) {
      failures.push(`possible credential: ${path}`);
    }
  }
  if (lifecycleTextExtensions.has(extension) && !lifecycleScannerFiles.has(path) && !proofBoundPaths.has(path)) {
    const text = readFileSync(absolute, "utf8");
    if (!machineProofSaveJsonPattern.test(path) && !curatedRowProofJsonPattern.test(path)) {
      const lines = text.split("\n");
      for (let index = 0; index < lines.length; index += 1) {
        const match = lines[index].match(internalLifecyclePattern) ?? lines[index].match(internalSchemaPattern)
          ?? lines[index].match(privateProcessPattern);
        if (match) {
          failures.push(`internal lifecycle/property identifier: ${path}:${index + 1}: ${match[0]}`);
        }
      }
    }
    if (privateBranchPattern.test(text)) {
      failures.push(`private branch identifier in public artifact: ${path}`);
    }
  }
  for (const segment of path.split("/")) {
    if (!proofBoundPaths.has(path) && /^(?:m\d+|g\d+|fv\d+)(?:$|[-_.])/i.test(segment)) {
      failures.push(`internal lifecycle/property identifier in path: ${path}`);
      break;
    }
  }
}

for (const path of ["README.md", "docs/ERC-DRAFT.md", "docs/COMMUNITY-REVIEW.md", "sdk/README.md"]) {
  if (!existsSync(resolve(root, path))) continue;
  const text = readFileSync(resolve(root, path), "utf8").toLowerCase();
  if (!text.includes("unaudited") || !text.includes("not for production")) {
    failures.push(`missing assurance warning: ${path}`);
  }
}

// The README banner comes in three widths, chosen by the width of the README
// column that GitHub gives the image (the window width minus the page frame):
// the phone banner below a 440px column, the medium banner below 680px and the
// desktop banner above. The media queries write those column bands as window
// widths. Measured on GitHub on 2026-11-10, the column is 66px narrower than
// the window below 544px, 98px narrower from 544px to 767px, 362px narrower
// from 768px to 1011px, 442px narrower from 1012px to 1279px, and 838px wide
// from 1280px. The first matching source wins, so the medium query only needs
// its upper bound.
{
  const readme = readFileSync(resolve(root, "README.md"), "utf8");
  const banner =
    /<picture>\s*<source media="\(max-width: 505px\), \(min-width: 768px\) and \(max-width: 801px\)" srcset="docs\/assets\/erc-trust-banner-mobile\.svg">\s*<source media="\(max-width: 1121px\)" srcset="docs\/assets\/erc-trust-banner-medium\.svg">\s*<img src="docs\/assets\/erc-trust-banner\.svg" alt="[^"]+" width="\d+">\s*<\/picture>/;
  if (!banner.test(readme)) {
    failures.push("README banner must be a <picture> with the phone and medium sources for 440px and 680px README columns and the desktop image");
  }
  for (const [path, viewBox] of [
    ["docs/assets/erc-trust-banner.svg", "0 0 1200 300"],
    ["docs/assets/erc-trust-banner-medium.svg", "0 0 960 244"],
    ["docs/assets/erc-trust-banner-mobile.svg", "0 0 640 218"],
  ]) {
    if (!existsSync(resolve(root, path))) continue; // reported above as a missing required file
    const text = readFileSync(resolve(root, path), "utf8");
    if (!text.includes(`viewBox="${viewBox}"`)) failures.push(`banner canvas must be ${viewBox}: ${path}`);
    for (const [name, pattern] of [["title", /<title[\s>]/], ["desc", /<desc[\s>]/], ['role="img"', /\brole="img"/]]) {
      if (!pattern.test(text)) failures.push(`banner SVG missing ${name}: ${path}`);
    }
    // Banner letters are drawn as outlines, so every device shows the same type
    // instead of a fallback font.
    if (/<text[\s>]/.test(text)) failures.push(`banner text must be drawn as outlines: ${path}`);
  }
}

// The T-REX adapter reports a Full flag only while its sealed topology is live.
// Keep the binding library's profile identifiers aligned with the descriptor.
// Any additional identifier use needs a corresponding surface check.
{
  const profileIds = [];
  for (const version of ["v3", "v2"]) {
    const kernel = JSON.parse(readFileSync(resolve(root, "spec", `erc-trust-kernel-${version}.json`), "utf8"));
    const declared = Object.entries(kernel.profiles ?? {}).filter(([name]) => name.startsWith("erc3643-"));
    const ids = declared.map(([, profile]) => profile.profileId)
      .filter((id) => /^0x[0-9a-f]{64}$/.test(id?.keccak256 ?? "") && typeof id.string === "string" && id.string.length > 0);
    if (declared.length !== 2 || ids.length !== 2) {
      failures.push(`the ERC-3643 profile identifiers cannot be read from spec/erc-trust-kernel-${version}.json`);
    }
    profileIds.push(...ids);
  }
  const usesErc3643ProfileIdentifier = (text) => {
    const lower = text.toLowerCase();
    return /\bPROFILE_ERC3643_/.test(text)
      || profileIds.some((id) => lower.includes(id.keccak256.slice(2))
        || text.includes(JSON.stringify(id.string)) || text.includes("'" + id.string + "'"));
  };
  // Negative control: the 32-byte value alone, in capital letters, is recognized.
  if (profileIds.length === 0
    || !usesErc3643ProfileIdentifier(`bytes32 internal constant ID = 0x${profileIds[0].keccak256.slice(2).toUpperCase()};`)) {
    failures.push("ERC-3643 profile identifier control: a source that writes the 32-byte value was not recognized");
  }
  const adapterPath = "implementation/src/profiles/ERC3643V5Adapter.sol";
  const sealingPath = "implementation/src/profiles/TrexV5Sealing.sol";
  const adapter = readFileSync(resolve(root, adapterPath), "utf8");
  const descriptor = adapter.match(/\bfunction trustProfile\(\)[^{]+\{([\s\S]*?)\n    \}/)?.[1] ?? "";
  if (!/\bprofileId:\s*_profileId\(\)/.test(descriptor)
      || !/\bfull:\s*isVerifiedFull\s*&&\s*_sealedTopologyLive\(\)/.test(descriptor)) {
    failures.push("ERC-3643 Full descriptor must check the live seal: " + adapterPath);
  }
  const profileSelection = (flag) => new RegExp(
    "\\b" + flag + "\\s*\\?\\s*TrustKernelTypes\\.PROFILE_ERC3643_VERIFIED_FULL\\s*:\\s*TrustKernelTypes\\.PROFILE_ERC3643_PARTIAL\\b",
  );
  for (const absolute of walk(resolve(root, "implementation", "src"))) {
    const path = relative(root, absolute).replaceAll("\\", "/");
    if (!path.endsWith(".sol") || path.startsWith("implementation/src/generated/")) continue;
    const text = readFileSync(absolute, "utf8");
    if (path === adapterPath || path === sealingPath) {
      const selection = profileSelection(path === adapterPath ? "isVerifiedFull" : "verifiedFull");
      if (!selection.test(text) || usesErc3643ProfileIdentifier(text.replace(selection, ""))) {
        failures.push("unexpected ERC-3643 profile identifier selection: " + path);
      }
    } else if (usesErc3643ProfileIdentifier(text)) {
      failures.push("ERC-3643 profile identifier without a surface check: " + path);
    }
  }
}

{
  const proposal = readFileSync(resolve(root, "docs/ERC-DRAFT.md"), "utf8");
  const specification = proposal.indexOf("## Specification");
  const rationale = proposal.indexOf("## Rationale");
  if (specification === -1 || rationale <= specification) {
    failures.push("proposal Specification or Rationale boundary missing");
  } else {
    const outsideSpecification = `${proposal.slice(0, specification)}\n${proposal.slice(rationale)}`;
    const normative = [...outsideSpecification.matchAll(/\b(?:MUST(?: NOT)?|SHALL(?: NOT)?|SHOULD(?: NOT)?|REQUIRED|RECOMMENDED|NOT RECOMMENDED|MAY|OPTIONAL)\b/g)];
    if (normative.length > 0) failures.push(`RFC 2119 keyword outside Specification: ${normative[0][0]}`);
  }
}

const tracked = execFileSync("git", ["ls-files", "-z"], {
  cwd: root,
  encoding: "utf8",
})
  .split("\0")
  .filter(Boolean);
const generatedInTree = tracked
  .filter((path) => /(^|\/)(out|cache|kout|node_modules|dist)(\/|$)/.test(path));
for (const path of generatedInTree) failures.push(`generated product in public scan: ${path}`);

if (failures.length) {
  for (const failure of failures) console.error(failure);
  process.exit(1);
}
console.log(`public surface PASS: ${files.length} source/document files scanned`);
