(*
  An ERC-3643 token suite as an executable state machine (T-REX 5.0.1).

  The suite is the token, its Identity Registry with the registry's storage,
  its compliance contract, the contract that grants the suite's permissions,
  and the beacons of their proxies.  Each function below is a reading of the
  T-REX 5.0.1 and OpenZeppelin 5.7.0 source lines named next to it.  That the
  deployed code behaves as this machine is not proved; the facts named U1 to
  U16 at the end of each section are the statements the profile model rests
  on, and nothing outside this theory unfolds the definitions.

  The compliance modules are parameters: a rule limit, asked before an
  ordinary transfer and an issuance, and a tracker hook, told after every
  movement, whose refusal stops the movement.
*)

theory TRUST_ERC3643_Upstream
  imports TRUST_Holding_Operations
begin

section \<open>State\<close>

type_synonym trex_identity = nat

datatype trex_permission =
    Perm_Partial_Freezer
  | Perm_Address_Freezer
  | Perm_Forced_Transfer
  | Perm_Minter
  | Perm_Burner
  | Perm_Recovery
  | Perm_Registry_Agent
  | Perm_Owner
  | Perm_Token_Manager
  | Perm_Pauser
  | Perm_Identity_Manager
  | Perm_Compliance_Manager
  | Perm_Validation_Keeper
  | Perm_Storage_Writer
  | Perm_Storage_Binder
  | Perm_Agent_Admin
  | Perm_Suite_Admin
  | Perm_Manager_Admin
  | Perm_Locked
  | Perm_Issuer_Admin

datatype trex_movement_kind =
    Move_Transfer
  | Move_Mint
  | Move_Burn
  | Move_Forced
  | Move_Recovery
  | Move_Cross_Chain
  | Move_Delegation
  | Move_Unknown nat

record trex_movement =
  move_source :: trust_address
  move_destination :: trust_address
  move_amount :: nat
  move_kind :: trex_movement_kind

record trex_suite =
  sx_token :: trust_address
  sx_balance :: "trust_address \<Rightarrow> nat"
  sx_native_supply :: nat
  sx_bridged :: nat
  sx_frozen :: "trust_address \<Rightarrow> nat"
  sx_address_frozen :: "trust_address \<Rightarrow> bool"
  sx_paused :: bool
  sx_compliance :: trust_address
  sx_registry :: trust_address
  sx_route_open :: bool
  sx_stored_identity :: "trust_address \<Rightarrow> trex_identity"
  sx_revoked :: "trust_address \<Rightarrow> bool"
  sx_factory_links :: bool
  sx_factory_identity :: "trust_address \<Rightarrow> trex_identity"
  sx_factory_revoked :: "trust_address \<Rightarrow> bool"
  sx_claims_ok :: "trex_identity \<Rightarrow> bool"
  sx_checks_disabled :: bool
  sx_modules :: "trust_address set"
  sx_members :: "trex_permission \<Rightarrow> trust_address set"
  sx_role_admin :: "trex_permission \<Rightarrow> trex_permission"
  sx_beacon_owner :: "nat \<Rightarrow> trust_address"
  sx_beacon_code :: "nat \<Rightarrow> trust_hash"
  sx_proxy_code :: "nat \<Rightarrow> trust_hash"

text \<open>The total supply a T-REX token reports includes the holdings on other chains
  (\<open>Token.sol\<close> 263 to 266).\<close>

definition trex_total_supply :: "trex_suite \<Rightarrow> nat" where
  "trex_total_supply s = sx_native_supply s + sx_bridged s"

section \<open>Registry reads (U8, U15)\<close>

text \<open>\<open>TREXRegistry.sol\<close> 368 to 391 and 432 to 435; \<open>IdentityRegistryStorage.sol\<close> 195 to 237.
  Attribution survives a revocation; admission does not.\<close>

definition trex_identity_of :: "trex_suite \<Rightarrow> trust_address \<Rightarrow> trex_identity" where
  "trex_identity_of s wallet =
     (if sx_stored_identity s wallet \<noteq> 0 then sx_stored_identity s wallet
      else sx_factory_identity s wallet)"

definition trex_active_identity :: "trex_suite \<Rightarrow> trust_address \<Rightarrow> trex_identity" where
  "trex_active_identity s wallet =
     (if sx_revoked s wallet \<or> sx_factory_revoked s wallet then 0
      else if sx_stored_identity s wallet = 0 then sx_factory_identity s wallet
      else if sx_factory_identity s wallet \<noteq> 0 \<and>
              sx_factory_identity s wallet \<noteq> sx_stored_identity s wallet then 0
      else sx_stored_identity s wallet)"

definition trex_verified :: "trex_suite \<Rightarrow> trust_address \<Rightarrow> bool" where
  "trex_verified s wallet \<longleftrightarrow>
     trex_active_identity s wallet \<noteq> 0 \<and>
     (sx_checks_disabled s \<or> sx_claims_ok s (trex_active_identity s wallet))"

definition trex_contains :: "trex_suite \<Rightarrow> trust_address \<Rightarrow> bool" where
  "trex_contains s wallet \<longleftrightarrow> trex_identity_of s wallet \<noteq> 0"

definition trex_locally_active :: "trex_suite \<Rightarrow> trust_address \<Rightarrow> bool" where
  "trex_locally_active s wallet \<longleftrightarrow> sx_stored_identity s wallet \<noteq> 0 \<and> \<not> sx_revoked s wallet"

section \<open>Compliance modules as hooks (U7)\<close>

text \<open>\<open>IModule.sol\<close> 160 to 205 and \<open>ModularCompliance.sol\<close> 339 to 349, 455 to 482.  A rule
  module answers with the largest amount it allows and the compliance contract takes the
  smallest answer; no answer means no limit.  While a rule module is bound, a sender that
  resolves to no identity is refused.\<close>

record 'x trex_hooks =
  hook_rule_bound :: "trex_suite \<Rightarrow> bool"
  hook_rule_limit :: "'x \<Rightarrow> trex_suite \<Rightarrow> trex_movement \<Rightarrow> nat option"
  hook_tracker :: "trex_suite \<Rightarrow> trex_movement \<Rightarrow> 'x \<Rightarrow> 'x option"

definition amount_within :: "nat \<Rightarrow> nat option \<Rightarrow> bool" where
  "amount_within amount answer \<longleftrightarrow> (case answer of None \<Rightarrow> True | Some limit \<Rightarrow> amount \<le> limit)"

definition limit_min :: "nat option \<Rightarrow> nat option \<Rightarrow> nat option" where
  "limit_min first second =
     (case first of
        None \<Rightarrow> second
      | Some a \<Rightarrow> (case second of None \<Rightarrow> Some a | Some b \<Rightarrow> Some (min a b)))"

lemma amount_within_limit_min:
  "amount_within amount (limit_min first second) \<longleftrightarrow>
   amount_within amount first \<and> amount_within amount second"
  by (auto simp: amount_within_def limit_min_def split: option.splits)

definition trex_can_transfer :: "'x trex_hooks \<Rightarrow> 'x \<Rightarrow> trex_suite \<Rightarrow> trex_movement \<Rightarrow> bool" where
  "trex_can_transfer hooks x s m \<longleftrightarrow>
     (hook_rule_bound hooks s \<longrightarrow>
        (move_source m = 0 \<or> trex_identity_of s (move_source m) \<noteq> 0) \<and>
        amount_within (move_amount m) (hook_rule_limit hooks x s m))"

text \<open>U7 as named facts: the answer of the compliance contract, and what an answer allows.\<close>

lemma U7_can_transfer:
  "trex_can_transfer hooks x s m \<longleftrightarrow>
     (hook_rule_bound hooks s \<longrightarrow>
        (move_source m = 0 \<or> trex_identity_of s (move_source m) \<noteq> 0) \<and>
        amount_within (move_amount m) (hook_rule_limit hooks x s m))"
  by (simp add: trex_can_transfer_def)

lemma U7_amount_within:
  "amount_within amount None"
  "amount_within amount (Some limit) \<longleftrightarrow> amount \<le> limit"
  by (simp_all add: amount_within_def)

lemma U7_limit_min:
  "limit_min None second = second"
  "limit_min (Some a) None = Some a"
  "limit_min (Some a) (Some b) = Some (min a b)"
  by (simp_all add: limit_min_def)

section \<open>Token functions\<close>

text \<open>U5: an ordinary transfer, also through \<open>transferFrom\<close> and \<open>identityTransfer\<close>
  (\<open>ERC3643Token.sol\<close> 501 to 527, \<open>Token.sol\<close> 340 to 378; the zero addresses are refused by
  OpenZeppelin \<open>ERC20Upgradeable.sol\<close> 182 to 188).  Who may start the transfer for the sender
  is not modelled.\<close>

definition trex_transfer ::
  "'x trex_hooks \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trex_suite \<Rightarrow> 'x \<Rightarrow>
   (trex_suite \<times> 'x) option"
where
  "trex_transfer hooks src dst amount s x =
     (let m = \<lparr>move_source = src, move_destination = dst, move_amount = amount,
               move_kind = Move_Transfer\<rparr>
      in if src = 0 \<or> dst = 0 \<or> sx_paused s \<or> sx_address_frozen s src \<or> sx_address_frozen s dst \<or>
            sx_balance s src - sx_frozen s src < amount \<or> \<not> trex_verified s dst \<or>
            \<not> trex_can_transfer hooks x s m
         then None
         else (case hook_tracker hooks s m x of
                 None \<Rightarrow> None
               | Some x' \<Rightarrow>
                   Some (s\<lparr>sx_balance := move_balance (sx_balance s) src dst amount\<rparr>, x')))"

text \<open>U1: a forced transfer (\<open>Token.sol\<close> 523 to 536, \<open>ERC3643Token.sol\<close> 534 to 550;
  the zero addresses are refused in \<open>ModularCompliance.sol\<close> 369 to 372).\<close>

definition trex_forced_transfer ::
  "'x trex_hooks \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trex_suite \<Rightarrow> 'x \<Rightarrow>
   (trex_suite \<times> 'x) option"
where
  "trex_forced_transfer hooks caller src dst amount s x =
     (let m = \<lparr>move_source = src, move_destination = dst, move_amount = amount,
               move_kind = Move_Forced\<rparr>
      in if caller \<notin> sx_members s Perm_Forced_Transfer \<or> src = 0 \<or> dst = 0 \<or> sx_paused s \<or>
            \<not> trex_verified s dst \<or> sx_balance s src < amount
         then None
         else (case hook_tracker hooks s m x of
                 None \<Rightarrow> None
               | Some x' \<Rightarrow>
                   Some (s\<lparr>sx_balance := move_balance (sx_balance s) src dst amount,
                           sx_frozen := (sx_frozen s)
                             (src := min (sx_frozen s src) (sx_balance s src - amount))\<rparr>, x')))"

text \<open>U3: an issuance (\<open>ERC3643Token.sol\<close> 501 to 527, \<open>ModularCompliance.sol\<close> 339 to 355;
  the zero address is refused by \<open>ERC20Upgradeable.sol\<close> 238 to 240).  The pause, the address
  freezes and the free balance are not checked.\<close>

definition trex_mint ::
  "'x trex_hooks \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trex_suite \<Rightarrow> 'x \<Rightarrow>
   (trex_suite \<times> 'x) option"
where
  "trex_mint hooks caller dst amount s x =
     (let m = \<lparr>move_source = 0, move_destination = dst, move_amount = amount,
               move_kind = Move_Mint\<rparr>
      in if caller \<notin> sx_members s Perm_Minter \<or> dst = 0 \<or> \<not> trex_verified s dst \<or>
            \<not> trex_can_transfer hooks x s m
         then None
         else (case hook_tracker hooks s m x of
                 None \<Rightarrow> None
               | Some x' \<Rightarrow>
                   Some (s\<lparr>sx_balance := (sx_balance s)(dst := sx_balance s dst + amount),
                           sx_native_supply := sx_native_supply s + amount\<rparr>, x')))"

text \<open>U4: a burn (\<open>ERC3643Token.sol\<close> 501 to 527 and 540 to 550; the zero address is refused
  by \<open>ERC20Upgradeable.sol\<close> 253 to 255).  It releases just enough of the frozen amount, asks no
  rule, and does not depend on the pause.\<close>

definition trex_burn ::
  "'x trex_hooks \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trex_suite \<Rightarrow> 'x \<Rightarrow>
   (trex_suite \<times> 'x) option"
where
  "trex_burn hooks caller src amount s x =
     (let m = \<lparr>move_source = src, move_destination = 0, move_amount = amount,
               move_kind = Move_Burn\<rparr>
      in if caller \<notin> sx_members s Perm_Burner \<or> src = 0 \<or> sx_balance s src < amount
         then None
         else (case hook_tracker hooks s m x of
                 None \<Rightarrow> None
               | Some x' \<Rightarrow>
                   Some (s\<lparr>sx_balance := (sx_balance s)(src := sx_balance s src - amount),
                           sx_native_supply := sx_native_supply s - amount,
                           sx_frozen := (sx_frozen s)
                             (src := min (sx_frozen s src) (sx_balance s src - amount))\<rparr>, x')))"

text \<open>U2: a wallet recovery (\<open>Token.sol\<close> 488 to 516, \<open>TokenRecoveryLib.sol\<close> 88 to 128,
  \<open>ERC3643Token.sol\<close> 458 to 478).  The token registers the new wallet when the registry does
  not know it and revokes the lost wallet when it is locally active; both writes use the
  token's own registry permission.\<close>

definition trex_recovery ::
  "'x trex_hooks \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> trex_identity \<Rightarrow>
   trex_suite \<Rightarrow> 'x \<Rightarrow> (trex_suite \<times> 'x) option"
where
  "trex_recovery hooks caller lost new holder s x =
     (let amount = sx_balance s lost;
          m = \<lparr>move_source = lost, move_destination = new, move_amount = amount,
               move_kind = Move_Recovery\<rparr>;
          must_register = \<not> trex_contains s new;
          s1 = (if must_register
                then s\<lparr>sx_stored_identity := (sx_stored_identity s)(new := holder)\<rparr> else s);
          migrate = trex_locally_active s lost
      in if caller \<notin> sx_members s Perm_Recovery \<or> sx_paused s \<or> lost = new \<or> lost = 0 \<or> new = 0 \<or>
            amount = 0 \<or> \<not> (trex_contains s lost \<or> trex_contains s new) \<or>
            (trex_contains s lost \<and> trex_identity_of s lost \<noteq> holder) \<or>
            (trex_contains s new \<and> trex_identity_of s new \<noteq> holder) \<or>
            (must_register \<and>
               (sx_token s \<notin> sx_members s Perm_Registry_Agent \<or> sx_revoked s new \<or>
                (sx_factory_identity s new \<noteq> 0 \<and> sx_factory_identity s new \<noteq> holder))) \<or>
            \<not> trex_verified s1 new \<or>
            (migrate \<and> sx_token s \<notin> sx_members s Perm_Registry_Agent)
         then None
         else (case hook_tracker hooks s m x of
                 None \<Rightarrow> None
               | Some x' \<Rightarrow>
                   Some (s1\<lparr>sx_balance := move_balance (sx_balance s) lost new amount,
                            sx_frozen := (sx_frozen s)
                              (lost := 0, new := sx_frozen s new + sx_frozen s lost),
                            sx_address_frozen :=
                              (if sx_address_frozen s lost
                               then (sx_address_frozen s)(lost := False, new := True)
                               else sx_address_frozen s),
                            sx_revoked :=
                              (if migrate then (sx_revoked s)(lost := True) else sx_revoked s)\<rparr>,
                         x')))"

text \<open>U6: the freeze functions (\<open>ERC3643Token.sol\<close> 211 to 214 and 371 to 402).  No module is
  told and the functions carry no reentrancy guard.\<close>

definition trex_freeze_partial ::
  "trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_freeze_partial caller account amount s =
     (if caller \<notin> sx_members s Perm_Partial_Freezer \<or>
         sx_balance s account - sx_frozen s account < amount
      then None
      else Some (s\<lparr>sx_frozen := (sx_frozen s)(account := sx_frozen s account + amount)\<rparr>))"

definition trex_unfreeze_partial ::
  "trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_unfreeze_partial caller account amount s =
     (if caller \<notin> sx_members s Perm_Partial_Freezer \<or> sx_frozen s account < amount
      then None
      else Some (s\<lparr>sx_frozen := (sx_frozen s)(account := sx_frozen s account - amount)\<rparr>))"

definition trex_set_address_frozen ::
  "trust_address \<Rightarrow> trust_address \<Rightarrow> bool \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_set_address_frozen caller account flag s =
     (if caller \<notin> sx_members s Perm_Address_Freezer then None
      else Some (s\<lparr>sx_address_frozen := (sx_address_frozen s)(account := flag)\<rparr>))"

definition trex_set_paused :: "trust_address \<Rightarrow> bool \<Rightarrow> trex_suite \<Rightarrow> trex_suite option" where
  "trex_set_paused caller flag s =
     (if caller \<notin> sx_members s Perm_Pauser then None else Some (s\<lparr>sx_paused := flag\<rparr>))"

text \<open>U12: the cross-chain paths (\<open>Token.sol\<close> 195 to 210 and 575 to 588,
  \<open>TransferValidation.sol\<close> 460 to 463, \<open>TokenDelegationLib.sol\<close> 104 to 115,
  \<open>TREXMessagingLib.sol\<close> 383 and 409).  A delegation tells the trackers before it is sent, a
  settlement tells them after the native credit, and the credit of a recalled holding tells
  no module.  Each needs an open route.\<close>

definition trex_delegate_out ::
  "'x trex_hooks \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trex_suite \<Rightarrow> 'x \<Rightarrow>
   (trex_suite \<times> 'x) option"
where
  "trex_delegate_out hooks caller holder amount s x =
     (let m = \<lparr>move_source = holder, move_destination = holder, move_amount = amount,
               move_kind = Move_Delegation\<rparr>
      in if sx_paused s \<or>
            \<not> (caller = holder \<or> (trex_identity_of s holder \<noteq> 0 \<and> caller = trex_identity_of s holder) \<or>
               caller \<in> sx_members s Perm_Registry_Agent) \<or>
            sx_address_frozen s holder \<or> sx_balance s holder - sx_frozen s holder < amount \<or>
            \<not> sx_route_open s
         then None
         else (case hook_tracker hooks s m x of
                 None \<Rightarrow> None
               | Some x' \<Rightarrow>
                   Some (s\<lparr>sx_balance := (sx_balance s)(holder := sx_balance s holder - amount),
                           sx_native_supply := sx_native_supply s - amount,
                           sx_bridged := sx_bridged s + amount\<rparr>, x')))"

definition trex_settle ::
  "'x trex_hooks \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trex_suite \<Rightarrow> 'x \<Rightarrow> (trex_suite \<times> 'x) option"
where
  "trex_settle hooks dst amount s x =
     (let m = \<lparr>move_source = 0, move_destination = dst, move_amount = amount,
               move_kind = Move_Cross_Chain\<rparr>
      in if sx_paused s \<or> \<not> sx_route_open s \<or> dst = 0 \<or> sx_bridged s < amount
         then None
         else (case hook_tracker hooks s m x of
                 None \<Rightarrow> None
               | Some x' \<Rightarrow>
                   Some (s\<lparr>sx_balance := (sx_balance s)(dst := sx_balance s dst + amount),
                           sx_native_supply := sx_native_supply s + amount,
                           sx_bridged := sx_bridged s - amount\<rparr>, x')))"

definition trex_recall :: "trust_address \<Rightarrow> nat \<Rightarrow> trex_suite \<Rightarrow> trex_suite option" where
  "trex_recall dst amount s =
     (if sx_paused s \<or> \<not> sx_route_open s \<or> dst = 0 \<or> sx_bridged s < amount then None
      else Some (s\<lparr>sx_balance := (sx_balance s)(dst := sx_balance s dst + amount),
                   sx_native_supply := sx_native_supply s + amount,
                   sx_bridged := sx_bridged s - amount\<rparr>))"

section \<open>Registry, compliance, and token administration\<close>

text \<open>U8: a stored binding never changes, a deletion revokes the wallet and it cannot be
  registered again (\<open>IdentityRegistryStorage.sol\<close> 195 to 237).\<close>

definition trex_register ::
  "trust_address \<Rightarrow> trust_address \<Rightarrow> trex_identity \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_register caller wallet identity s =
     (if caller \<notin> sx_members s Perm_Registry_Agent \<or> wallet = 0 \<or> identity = 0 \<or>
         sx_stored_identity s wallet \<noteq> 0 \<or> sx_revoked s wallet \<or>
         (sx_factory_identity s wallet \<noteq> 0 \<and> sx_factory_identity s wallet \<noteq> identity)
      then None
      else Some (s\<lparr>sx_stored_identity := (sx_stored_identity s)(wallet := identity)\<rparr>))"

definition trex_delete_registration ::
  "trust_address \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_delete_registration caller wallet s =
     (if caller \<notin> sx_members s Perm_Registry_Agent \<or> wallet = 0 \<or>
         \<not> trex_locally_active s wallet
      then None
      else Some (s\<lparr>sx_revoked := (sx_revoked s)(wallet := True)\<rparr>))"

text \<open>The registry's rule values (trusted issuers with their topics, required topics, the
  eligibility switch) decide which identities carry valid claims.  The model keeps their
  effect, not the values.\<close>

definition trex_set_rule_values ::
  "trust_address \<Rightarrow> (trex_identity \<Rightarrow> bool) \<Rightarrow> bool \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_set_rule_values caller claims disabled s =
     (if caller \<notin> sx_members s Perm_Owner then None
      else Some (s\<lparr>sx_claims_ok := claims, sx_checks_disabled := disabled\<rparr>))"

text \<open>U14: an identity factory that links wallets does so on the wallet's own signature;
  a factory without state links none (U15).\<close>

definition trex_factory_link ::
  "trust_address \<Rightarrow> trex_identity \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_factory_link wallet identity s =
     (if \<not> sx_factory_links s \<or> wallet = 0 \<or> identity = 0 \<or> sx_factory_identity s wallet \<noteq> 0
      then None
      else Some (s\<lparr>sx_factory_identity := (sx_factory_identity s)(wallet := identity)\<rparr>))"

definition trex_set_module ::
  "trust_address \<Rightarrow> trust_address \<Rightarrow> bool \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_set_module caller module bound s =
     (if caller \<notin> sx_members s Perm_Owner then None
      else Some (s\<lparr>sx_modules :=
                     (if bound then insert module (sx_modules s) else sx_modules s - {module})\<rparr>))"

text \<open>U11: the compliance contract and the Identity Registry of a token can be replaced only
  by the holder of one permission and only while the token has no supply
  (\<open>Token.sol\<close> 453 to 478, \<open>TokenGuardsLib.sol\<close> 80 to 104); a route is set by the same
  permission.\<close>

definition trex_set_compliance ::
  "trust_address \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_set_compliance caller compliance s =
     (if caller \<notin> sx_members s Perm_Identity_Manager \<or> trex_total_supply s \<noteq> 0 then None
      else Some (s\<lparr>sx_compliance := compliance, sx_modules := {}\<rparr>))"

definition trex_set_registry ::
  "trust_address \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_set_registry caller registry s =
     (if caller \<notin> sx_members s Perm_Identity_Manager \<or> trex_total_supply s \<noteq> 0 then None
      else Some (s\<lparr>sx_registry := registry\<rparr>))"

definition trex_set_route :: "trust_address \<Rightarrow> bool \<Rightarrow> trex_suite \<Rightarrow> trex_suite option" where
  "trex_set_route caller open_route s =
     (if caller \<notin> sx_members s Perm_Identity_Manager then None
      else Some (s\<lparr>sx_route_open := open_route\<rparr>))"

section \<open>Permissions and beacons (U9, U10)\<close>

text \<open>OpenZeppelin \<open>AccessManagerUpgradeable\<close> 5.7.0: a permission is granted and revoked by
  a holder of its administrator role, a holder can renounce its own, and only the manager's
  own administrator changes the administrator of a role.  No view lists the holders.\<close>

definition trex_grant ::
  "trust_address \<Rightarrow> trex_permission \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_grant caller permission account s =
     (if caller \<notin> sx_members s (sx_role_admin s permission) then None
      else Some (s\<lparr>sx_members := (sx_members s)
                     (permission := insert account (sx_members s permission))\<rparr>))"

definition trex_revoke ::
  "trust_address \<Rightarrow> trex_permission \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_revoke caller permission account s =
     (if caller \<notin> sx_members s (sx_role_admin s permission) then None
      else Some (s\<lparr>sx_members := (sx_members s)
                     (permission := sx_members s permission - {account})\<rparr>))"

definition trex_renounce ::
  "trust_address \<Rightarrow> trex_permission \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_renounce caller permission s =
     (if caller \<notin> sx_members s permission then None
      else Some (s\<lparr>sx_members := (sx_members s)
                     (permission := sx_members s permission - {caller})\<rparr>))"

definition trex_set_role_admin ::
  "trust_address \<Rightarrow> trex_permission \<Rightarrow> trex_permission \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_set_role_admin caller permission admin s =
     (if caller \<notin> sx_members s Perm_Manager_Admin then None
      else Some (s\<lparr>sx_role_admin := (sx_role_admin s)(permission := admin)\<rparr>))"

text \<open>OpenZeppelin \<open>UpgradeableBeacon.sol\<close> 52: only the owner of a beacon replaces its
  implementation or hands the ownership on, and no call comes from the zero address.\<close>

definition trex_upgrade_beacon ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_hash \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_upgrade_beacon caller beacon code s =
     (if caller = 0 \<or> caller \<noteq> sx_beacon_owner s beacon then None
      else Some (s\<lparr>sx_beacon_code := (sx_beacon_code s)(beacon := code)\<rparr>))"

definition trex_transfer_beacon ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "trex_transfer_beacon caller beacon owner s =
     (if caller = 0 \<or> caller \<noteq> sx_beacon_owner s beacon then None
      else Some (s\<lparr>sx_beacon_owner := (sx_beacon_owner s)(beacon := owner)\<rparr>))"

section \<open>The named upstream facts\<close>

text \<open>Each fact is the reading of one row of the assumption table of the profile draft, as
  an equivalence between a successful call and its gates, its tracker answer and its exact
  post-state.  The theories that import this one use these facts and not the definitions.\<close>

lemma U5_ordinary_transfer:
  "trex_transfer hooks src dst amount s x = Some (s', x') \<longleftrightarrow>
     src \<noteq> 0 \<and> dst \<noteq> 0 \<and> \<not> sx_paused s \<and> \<not> sx_address_frozen s src \<and> \<not> sx_address_frozen s dst \<and>
     amount \<le> sx_balance s src - sx_frozen s src \<and> trex_verified s dst \<and>
     trex_can_transfer hooks x s
       \<lparr>move_source = src, move_destination = dst, move_amount = amount, move_kind = Move_Transfer\<rparr> \<and>
     hook_tracker hooks s
       \<lparr>move_source = src, move_destination = dst, move_amount = amount, move_kind = Move_Transfer\<rparr>
       x = Some x' \<and>
     s' = s\<lparr>sx_balance := move_balance (sx_balance s) src dst amount\<rparr>"
  by (auto simp: trex_transfer_def Let_def split: option.splits)

lemma U1_forced_transfer:
  "trex_forced_transfer hooks caller src dst amount s x = Some (s', x') \<longleftrightarrow>
     caller \<in> sx_members s Perm_Forced_Transfer \<and> src \<noteq> 0 \<and> dst \<noteq> 0 \<and> \<not> sx_paused s \<and>
     trex_verified s dst \<and> amount \<le> sx_balance s src \<and>
     hook_tracker hooks s
       \<lparr>move_source = src, move_destination = dst, move_amount = amount, move_kind = Move_Forced\<rparr>
       x = Some x' \<and>
     s' = s\<lparr>sx_balance := move_balance (sx_balance s) src dst amount,
            sx_frozen := (sx_frozen s)(src := min (sx_frozen s src) (sx_balance s src - amount))\<rparr>"
  by (auto simp: trex_forced_transfer_def Let_def split: option.splits)

lemma U3_issuance:
  "trex_mint hooks caller dst amount s x = Some (s', x') \<longleftrightarrow>
     caller \<in> sx_members s Perm_Minter \<and> dst \<noteq> 0 \<and> trex_verified s dst \<and>
     trex_can_transfer hooks x s
       \<lparr>move_source = 0, move_destination = dst, move_amount = amount, move_kind = Move_Mint\<rparr> \<and>
     hook_tracker hooks s
       \<lparr>move_source = 0, move_destination = dst, move_amount = amount, move_kind = Move_Mint\<rparr>
       x = Some x' \<and>
     s' = s\<lparr>sx_balance := (sx_balance s)(dst := sx_balance s dst + amount),
            sx_native_supply := sx_native_supply s + amount\<rparr>"
  by (auto simp: trex_mint_def Let_def split: option.splits)

lemma U4_burn:
  "trex_burn hooks caller src amount s x = Some (s', x') \<longleftrightarrow>
     caller \<in> sx_members s Perm_Burner \<and> src \<noteq> 0 \<and> amount \<le> sx_balance s src \<and>
     hook_tracker hooks s
       \<lparr>move_source = src, move_destination = 0, move_amount = amount, move_kind = Move_Burn\<rparr>
       x = Some x' \<and>
     s' = s\<lparr>sx_balance := (sx_balance s)(src := sx_balance s src - amount),
            sx_native_supply := sx_native_supply s - amount,
            sx_frozen := (sx_frozen s)(src := min (sx_frozen s src) (sx_balance s src - amount))\<rparr>"
  by (auto simp: trex_burn_def Let_def split: option.splits)

text \<open>The recovery of a wallet whose new wallet the registry already knows: nothing is
  registered, the whole balance moves, the frozen amount and the address freeze of the lost
  wallet move with it, and the lost wallet is revoked when it is locally active.\<close>

lemma U2_recovery_to_a_known_wallet:
  assumes "trex_contains s new"
  shows "trex_recovery hooks caller lost new holder s x = Some (s', x') \<longleftrightarrow>
     caller \<in> sx_members s Perm_Recovery \<and> \<not> sx_paused s \<and> lost \<noteq> new \<and> lost \<noteq> 0 \<and> new \<noteq> 0 \<and>
     sx_balance s lost \<noteq> 0 \<and>
     (trex_contains s lost \<longrightarrow> trex_identity_of s lost = holder) \<and>
     trex_identity_of s new = holder \<and> trex_verified s new \<and>
     (trex_locally_active s lost \<longrightarrow> sx_token s \<in> sx_members s Perm_Registry_Agent) \<and>
     hook_tracker hooks s
       \<lparr>move_source = lost, move_destination = new, move_amount = sx_balance s lost,
        move_kind = Move_Recovery\<rparr> x = Some x' \<and>
     s' = s\<lparr>sx_balance := move_balance (sx_balance s) lost new (sx_balance s lost),
            sx_frozen := (sx_frozen s)(lost := 0, new := sx_frozen s new + sx_frozen s lost),
            sx_address_frozen :=
              (if sx_address_frozen s lost
               then (sx_address_frozen s)(lost := False, new := True)
               else sx_address_frozen s),
            sx_revoked :=
              (if trex_locally_active s lost then (sx_revoked s)(lost := True)
               else sx_revoked s)\<rparr>"
  using assms by (auto simp: trex_recovery_def Let_def split: option.splits)

text \<open>The token's own check passes when the replaced wallet resolves to no identity and only
  the new wallet is registered.\<close>

lemma U2_recovery_gates:
  assumes "trex_recovery hooks caller lost new holder s x = Some (s', x')"
  shows "caller \<in> sx_members s Perm_Recovery \<and> \<not> sx_paused s \<and> lost \<noteq> new \<and>
         sx_balance s lost \<noteq> 0 \<and> (trex_contains s lost \<or> trex_contains s new) \<and>
         hook_tracker hooks s
           \<lparr>move_source = lost, move_destination = new, move_amount = sx_balance s lost,
            move_kind = Move_Recovery\<rparr> x = Some x'"
  using assms by (auto simp: trex_recovery_def Let_def split: option.splits if_splits)

lemma U6_freeze_partial:
  "trex_freeze_partial caller account amount s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Partial_Freezer \<and> amount \<le> sx_balance s account - sx_frozen s account \<and>
     s' = s\<lparr>sx_frozen := (sx_frozen s)(account := sx_frozen s account + amount)\<rparr>"
  by (auto simp: trex_freeze_partial_def)

lemma U6_unfreeze_partial:
  "trex_unfreeze_partial caller account amount s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Partial_Freezer \<and> amount \<le> sx_frozen s account \<and>
     s' = s\<lparr>sx_frozen := (sx_frozen s)(account := sx_frozen s account - amount)\<rparr>"
  by (auto simp: trex_unfreeze_partial_def)

lemma U6_set_address_frozen:
  "trex_set_address_frozen caller account flag s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Address_Freezer \<and>
     s' = s\<lparr>sx_address_frozen := (sx_address_frozen s)(account := flag)\<rparr>"
  by (auto simp: trex_set_address_frozen_def)

lemma U16_pause:
  "trex_set_paused caller flag s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Pauser \<and> s' = s\<lparr>sx_paused := flag\<rparr>"
  by (auto simp: trex_set_paused_def)

lemma U12_delegation:
  "trex_delegate_out hooks caller holder amount s x = Some (s', x') \<longleftrightarrow>
     \<not> sx_paused s \<and>
     (caller = holder \<or> (trex_identity_of s holder \<noteq> 0 \<and> caller = trex_identity_of s holder) \<or>
      caller \<in> sx_members s Perm_Registry_Agent) \<and>
     \<not> sx_address_frozen s holder \<and> amount \<le> sx_balance s holder - sx_frozen s holder \<and>
     sx_route_open s \<and>
     hook_tracker hooks s
       \<lparr>move_source = holder, move_destination = holder, move_amount = amount,
        move_kind = Move_Delegation\<rparr> x = Some x' \<and>
     s' = s\<lparr>sx_balance := (sx_balance s)(holder := sx_balance s holder - amount),
            sx_native_supply := sx_native_supply s - amount,
            sx_bridged := sx_bridged s + amount\<rparr>"
  by (auto simp: trex_delegate_out_def Let_def split: option.splits)

lemma U12_settlement:
  "trex_settle hooks dst amount s x = Some (s', x') \<longleftrightarrow>
     \<not> sx_paused s \<and> sx_route_open s \<and> dst \<noteq> 0 \<and> amount \<le> sx_bridged s \<and>
     hook_tracker hooks s
       \<lparr>move_source = 0, move_destination = dst, move_amount = amount,
        move_kind = Move_Cross_Chain\<rparr> x = Some x' \<and>
     s' = s\<lparr>sx_balance := (sx_balance s)(dst := sx_balance s dst + amount),
            sx_native_supply := sx_native_supply s + amount,
            sx_bridged := sx_bridged s - amount\<rparr>"
  by (auto simp: trex_settle_def Let_def split: option.splits)

lemma U12_recall:
  "trex_recall dst amount s = Some s' \<longleftrightarrow>
     \<not> sx_paused s \<and> sx_route_open s \<and> dst \<noteq> 0 \<and> amount \<le> sx_bridged s \<and>
     s' = s\<lparr>sx_balance := (sx_balance s)(dst := sx_balance s dst + amount),
            sx_native_supply := sx_native_supply s + amount,
            sx_bridged := sx_bridged s - amount\<rparr>"
  by (auto simp: trex_recall_def)

text \<open>The total supply the token reports (\<open>Token.sol\<close> 263 to 266).\<close>

lemma U12_reported_total_supply:
  "trex_total_supply s = sx_native_supply s + sx_bridged s"
  by (simp add: trex_total_supply_def)

lemma U8_register:
  "trex_register caller wallet identity s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Registry_Agent \<and> wallet \<noteq> 0 \<and> identity \<noteq> 0 \<and>
     sx_stored_identity s wallet = 0 \<and> \<not> sx_revoked s wallet \<and>
     (sx_factory_identity s wallet = 0 \<or> sx_factory_identity s wallet = identity) \<and>
     s' = s\<lparr>sx_stored_identity := (sx_stored_identity s)(wallet := identity)\<rparr>"
  by (auto simp: trex_register_def)

lemma U8_delete_registration:
  "trex_delete_registration caller wallet s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Registry_Agent \<and> wallet \<noteq> 0 \<and> trex_locally_active s wallet \<and>
     s' = s\<lparr>sx_revoked := (sx_revoked s)(wallet := True)\<rparr>"
  by (auto simp: trex_delete_registration_def)

lemma U8_rule_values:
  "trex_set_rule_values caller claims disabled s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Owner \<and>
     s' = s\<lparr>sx_claims_ok := claims, sx_checks_disabled := disabled\<rparr>"
  by (auto simp: trex_set_rule_values_def)

lemma U14_factory_link:
  "trex_factory_link wallet identity s = Some s' \<longleftrightarrow>
     sx_factory_links s \<and> wallet \<noteq> 0 \<and> identity \<noteq> 0 \<and> sx_factory_identity s wallet = 0 \<and>
     s' = s\<lparr>sx_factory_identity := (sx_factory_identity s)(wallet := identity)\<rparr>"
  by (auto simp: trex_factory_link_def)

lemma U15_factory_without_state_links_no_wallet:
  assumes "\<not> sx_factory_links s"
  shows "trex_factory_link wallet identity s = None"
  using assms by (simp add: trex_factory_link_def)

lemma U7_set_module:
  "trex_set_module caller module bound s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Owner \<and>
     s' = s\<lparr>sx_modules :=
              (if bound then insert module (sx_modules s) else sx_modules s - {module})\<rparr>"
  by (auto simp: trex_set_module_def)

lemma U11_set_compliance:
  "trex_set_compliance caller compliance s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Identity_Manager \<and> trex_total_supply s = 0 \<and>
     s' = s\<lparr>sx_compliance := compliance, sx_modules := {}\<rparr>"
  by (auto simp: trex_set_compliance_def)

lemma U11_set_registry:
  "trex_set_registry caller registry s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Identity_Manager \<and> trex_total_supply s = 0 \<and>
     s' = s\<lparr>sx_registry := registry\<rparr>"
  by (auto simp: trex_set_registry_def)

lemma U11_set_route:
  "trex_set_route caller open_route s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Identity_Manager \<and> s' = s\<lparr>sx_route_open := open_route\<rparr>"
  by (auto simp: trex_set_route_def)

lemma U9_grant:
  "trex_grant caller permission account s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s (sx_role_admin s permission) \<and>
     s' = s\<lparr>sx_members := (sx_members s)(permission := insert account (sx_members s permission))\<rparr>"
  by (auto simp: trex_grant_def)

lemma U9_revoke:
  "trex_revoke caller permission account s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s (sx_role_admin s permission) \<and>
     s' = s\<lparr>sx_members := (sx_members s)(permission := sx_members s permission - {account})\<rparr>"
  by (auto simp: trex_revoke_def)

lemma U9_renounce:
  "trex_renounce caller permission s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s permission \<and>
     s' = s\<lparr>sx_members := (sx_members s)(permission := sx_members s permission - {caller})\<rparr>"
  by (auto simp: trex_renounce_def)

lemma U9_set_role_admin:
  "trex_set_role_admin caller permission admin s = Some s' \<longleftrightarrow>
     caller \<in> sx_members s Perm_Manager_Admin \<and>
     s' = s\<lparr>sx_role_admin := (sx_role_admin s)(permission := admin)\<rparr>"
  by (auto simp: trex_set_role_admin_def)

lemma U10_upgrade_beacon:
  "trex_upgrade_beacon caller beacon code s = Some s' \<longleftrightarrow>
     caller \<noteq> 0 \<and> caller = sx_beacon_owner s beacon \<and>
     s' = s\<lparr>sx_beacon_code := (sx_beacon_code s)(beacon := code)\<rparr>"
  by (auto simp: trex_upgrade_beacon_def)

lemma U10_transfer_beacon:
  "trex_transfer_beacon caller beacon owner s = Some s' \<longleftrightarrow>
     caller \<noteq> 0 \<and> caller = sx_beacon_owner s beacon \<and>
     s' = s\<lparr>sx_beacon_owner := (sx_beacon_owner s)(beacon := owner)\<rparr>"
  by (auto simp: trex_transfer_beacon_def)

section \<open>Registry facts (U8, U15)\<close>

lemma U8_verified_wallet_has_an_identity:
  assumes "trex_verified s wallet"
  shows "trex_identity_of s wallet \<noteq> 0 \<and> \<not> sx_revoked s wallet"
  using assms
  by (auto simp: trex_verified_def trex_active_identity_def trex_identity_of_def split: if_splits)

text \<open>\<open>TREXRegistry.sol\<close> 219 to 221: a wallet is locally active when the storage binds it
  and it was not revoked.\<close>

lemma U8_locally_active:
  "trex_locally_active s wallet \<longleftrightarrow> sx_stored_identity s wallet \<noteq> 0 \<and> \<not> sx_revoked s wallet"
  by (simp add: trex_locally_active_def)

lemma U8_contains_is_attribution:
  "trex_contains s wallet \<longleftrightarrow> trex_identity_of s wallet \<noteq> 0"
  by (simp add: trex_contains_def)

lemma U8_revoked_wallet_is_not_verified:
  assumes "sx_revoked s wallet"
  shows "\<not> trex_verified s wallet"
  using assms by (simp add: trex_verified_def trex_active_identity_def)

text \<open>With a factory that binds no wallet, every wallet resolves through the storage only.\<close>

lemma U15_storage_only_resolution:
  assumes "sx_factory_identity s = (\<lambda>_. 0)" and "sx_factory_revoked s = (\<lambda>_. False)"
  shows "trex_identity_of s wallet = sx_stored_identity s wallet"
    and "trex_active_identity s wallet = (if sx_revoked s wallet then 0 else sx_stored_identity s wallet)"
    and "trex_verified s wallet \<longleftrightarrow>
           sx_stored_identity s wallet \<noteq> 0 \<and> \<not> sx_revoked s wallet \<and>
           (sx_checks_disabled s \<or> sx_claims_ok s (sx_stored_identity s wallet))"
  using assms
  by (auto simp: trex_identity_of_def trex_active_identity_def trex_verified_def)

text \<open>The registry reads depend on the registry fields only.\<close>

lemma registry_reads_frame:
  assumes "sx_stored_identity s' = sx_stored_identity s" and "sx_revoked s' = sx_revoked s"
      and "sx_factory_identity s' = sx_factory_identity s"
      and "sx_factory_revoked s' = sx_factory_revoked s"
      and "sx_claims_ok s' = sx_claims_ok s" and "sx_checks_disabled s' = sx_checks_disabled s"
  shows "trex_identity_of s' = trex_identity_of s" and "trex_active_identity s' = trex_active_identity s"
    and "trex_verified s' = trex_verified s" and "trex_contains s' = trex_contains s"
    and "trex_locally_active s' = trex_locally_active s"
  using assms
  by (auto simp: fun_eq_iff trex_identity_of_def trex_active_identity_def trex_verified_def
      trex_contains_def trex_locally_active_def)

end
