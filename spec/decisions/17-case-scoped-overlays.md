# Kernel version 4 case effects

An independent freeze or restriction opens its own case. A case keeps its
subject, family and opening authority reference. The authority registry can
rotate the account and epoch for that reference. A registered authority
contract can enforce its own delegation rules.

The aggregate frozen target sums the current amounts of the open freeze
cases. A new case or an increase is refused when the aggregate would
exceed `uint256.max` (reason 16). A deployment assigns separately reserved
quantities to the cases it opens and resolves orders that scope the same
assets through its governance. A freeze case can increase its own target.
An UNFREEZE pops that case's current head and subtracts only the difference
between that amount and the previous case target. A restriction stays in
effect until the last open restriction case closes.

A seizure, disposition or release leaves the other cases' targets intact.
The Native ERC-7943 amount adds custody backing to the aggregate target
within the `uint256` output range. The view, the `Frozen` amount and the
authorised `setFrozenTokens` argument use the same value. A decrease in
backing reports `Frozen` before the ERC-20 `Transfer`. The ERC-3643
adapter applies the lesser of aggregate target and upstream balance, and
its ordinary movement rule separately accounts for custody backing.

The interface selectors are preserved. The `ERC-TRUST/v4` domain and
`trustProfile().standardVersion` distinguish the wire generations. The
[version 4 definition](../erc-trust-kernel-v4.json) and [rendered reference](../generated/kernel-v4.md)
give the exact rules and encodings. Earlier vectors remain available for
clients that use an earlier kernel.
