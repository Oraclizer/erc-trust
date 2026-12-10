(*
  The adapter of the ERC-3643 profiles over the upstream suite.

  The adapter owns the regulatory state of the kernel and keeps no balances:
  the kernel state of an adapter and its token is the adapter's regulatory
  state with the balances and the native supply of the token (unit_view).
  The two TRUST modules read and write the adapter: the rule module answers
  from the regulatory state, and the tracker module consumes the movement the
  adapter recorded immediately before its upstream call.

  Every command and holding operation of the adapter is the kernel transition
  on the view, guarded by the profile's checks, with the upstream call made
  through the token's own functions and the mirror of the frozen target and
  the restriction flag written for every account the operation acted on.

*)

theory TRUST_ERC3643_Adapter
  imports TRUST_ERC3643_Upstream
begin

section \<open>The unit and the adapter state\<close>

record erc3643_unit =
  unit_adapter :: trust_address
  unit_rule_module :: trust_address
  unit_tracker_module :: trust_address
  unit_governor :: trust_address
  unit_issuer :: trust_address
  unit_director :: trust_address
  unit_compliance :: trust_address
  unit_registry :: trust_address
  unit_beacons :: "nat set"
  unit_pinned_code :: "nat \<Rightarrow> trust_hash"
  unit_pinned_proxy_code :: "nat \<Rightarrow> trust_hash"
  unit_sealed_suite :: bool

record adapter_state =
  ad_kernel :: trust_compositional_state
  ad_recorded :: "trex_movement option"
  ad_applied :: "trust_address \<Rightarrow> nat"
  ad_custody_identity :: "trust_case_id \<Rightarrow> trex_identity"

definition unit_view :: "adapter_state \<Rightarrow> trex_suite \<Rightarrow> trust_compositional_state" where
  "unit_view ad s =
     (ad_kernel ad)\<lparr>physical_balances := sx_balance s,
                     compositional_total_supply := sx_native_supply s\<rparr>"

lemma unit_view_of_kernel_state:
  assumes "ad_kernel ad = k" and "sx_balance s = physical_balances k"
      and "sx_native_supply s = compositional_total_supply k"
  shows "unit_view ad s = k"
  using assms by (simp add: unit_view_def)

lemma unit_view_fields:
  "physical_balances (unit_view ad s) = sx_balance s"
  "compositional_total_supply (unit_view ad s) = sx_native_supply s"
  "frozen_targets (unit_view ad s) = frozen_targets (ad_kernel ad)"
  "restriction_flags (unit_view ad s) = restriction_flags (ad_kernel ad)"
  "custody_backing (unit_view ad s) = custody_backing (ad_kernel ad)"
  "custody_records (unit_view ad s) = custody_records (ad_kernel ad)"
  "case_records (unit_view ad s) = case_records (ad_kernel ad)"
  "action_records (unit_view ad s) = action_records (ad_kernel ad)"
  by (simp_all add: unit_view_def)

section \<open>The TRUST modules\<close>

text \<open>The rule module answers zero when the sender or the recipient carries a restriction
  flag; otherwise, for a sender that carries a frozen target or custody backing, that
  sender's ordinary capacity; otherwise no limit.  For an issuance only the rule about the
  recipient applies.\<close>

definition trust_rule_limit :: "trust_compositional_state \<Rightarrow> trex_movement \<Rightarrow> nat option" where
  "trust_rule_limit st m =
     (let src = move_source m; dst = move_destination m
      in if restriction_flags st dst \<or> (src \<noteq> 0 \<and> restriction_flags st src) then Some 0
         else if src \<noteq> 0 \<and> (frozen_targets st src \<noteq> 0 \<or> custody_backing st src \<noteq> 0)
              then Some (ordinary_available st src)
         else None)"

text \<open>The tracker module refuses every delegation, refuses an issuance, a burn, a forced
  transfer, a wallet recovery and a cross-chain settlement unless the movement equals the
  recorded movement, which it then consumes, and never refuses an ordinary transfer or a
  kind it does not know.\<close>

definition trust_tracker :: "trex_movement \<Rightarrow> adapter_state \<Rightarrow> adapter_state option" where
  "trust_tracker m ad =
     (case move_kind m of
        Move_Transfer \<Rightarrow> Some ad
      | Move_Unknown _ \<Rightarrow> Some ad
      | Move_Delegation \<Rightarrow> None
      | _ \<Rightarrow> (if ad_recorded ad = Some m then Some (ad\<lparr>ad_recorded := None\<rparr>) else None))"

text \<open>The model receives the issuer modules' answers for each call: whether one of
  them is a rule module, the smallest limit they report, and whether their trackers accept.
  A separate input records whether the upstream token and compliance can complete their
  local movement processing before the tracking callback. The typed request's balance,
  authorization, and policy checks do not decide that upstream result.\<close>

record issuer_modules =
  im_rule_bound :: bool
  im_rule_limit :: "nat option"
  im_upstream_movement_ok :: bool
  im_trackers_accept :: bool

definition unit_hooks :: "erc3643_unit \<Rightarrow> issuer_modules \<Rightarrow> adapter_state trex_hooks" where
  "unit_hooks U env =
     \<lparr>hook_rule_bound = (\<lambda>s. unit_rule_module U \<in> sx_modules s \<or> im_rule_bound env),
      hook_rule_limit =
        (\<lambda>ad s m. limit_min
           (if unit_rule_module U \<in> sx_modules s then trust_rule_limit (unit_view ad s) m else None)
           (im_rule_limit env)),
      hook_tracker =
        (\<lambda>s m ad. if \<not> im_upstream_movement_ok env \<or> \<not> im_trackers_accept env then None
                  else if unit_tracker_module U \<in> sx_modules s then trust_tracker m ad
                  else Some ad)\<rparr>"

theorem upstream_movement_processing_failure_prevents_tracking:
  "\<not> im_upstream_movement_ok env \<Longrightarrow> hook_tracker (unit_hooks U env) s m ad = None"
  by (simp add: unit_hooks_def)

lemma unit_tracker_keeps_or_consumes:
  assumes "hook_tracker (unit_hooks U env) s m ad = Some ad'"
  shows "ad' = ad \<or> (ad_recorded ad = Some m \<and> ad' = ad\<lparr>ad_recorded := None\<rparr>)"
  using assms
  by (auto simp: unit_hooks_def trust_tracker_def split: if_splits trex_movement_kind.splits)

section \<open>The tracker module admits only the recorded movement\<close>

definition privileged_kind :: "trex_movement_kind \<Rightarrow> bool" where
  "privileged_kind kind \<longleftrightarrow> kind \<in> {Move_Mint, Move_Burn, Move_Forced, Move_Recovery, Move_Cross_Chain}"

theorem tracker_admits_only_recorded:
  assumes BOUND: "unit_tracker_module U \<in> sx_modules s"
      and KIND: "privileged_kind (move_kind m)"
      and OK: "hook_tracker (unit_hooks U env) s m ad = Some ad'"
  shows "ad_recorded ad = Some m \<and> ad' = ad\<lparr>ad_recorded := None\<rparr>"
  using assms
  by (auto simp: unit_hooks_def trust_tracker_def privileged_kind_def
      split: if_splits trex_movement_kind.splits)

theorem tracker_refuses_unrecorded_privileged_movement:
  assumes "unit_tracker_module U \<in> sx_modules s" and "privileged_kind (move_kind m)"
      and "ad_recorded ad \<noteq> Some m"
  shows "hook_tracker (unit_hooks U env) s m ad = None"
  using assms
  by (auto simp: unit_hooks_def trust_tracker_def privileged_kind_def
      split: trex_movement_kind.splits)

theorem tracker_refuses_every_delegation:
  assumes "unit_tracker_module U \<in> sx_modules s" and "move_kind m = Move_Delegation"
  shows "hook_tracker (unit_hooks U env) s m ad = None"
  using assms by (simp add: unit_hooks_def trust_tracker_def)

theorem tracker_passes_ordinary_and_unknown_kinds:
  assumes "move_kind m = Move_Transfer \<or> (\<exists>n. move_kind m = Move_Unknown n)"
  shows "trust_tracker m ad = Some ad"
  using assms by (auto simp: trust_tracker_def)

section \<open>The mirror of the frozen target and of the restriction flag\<close>

definition frozen_mirrored :: "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite" where
  "frozen_mirrored st account s =
     s\<lparr>sx_frozen := (sx_frozen s)
          (account := min (frozen_targets st account) (sx_balance s account))\<rparr>"

definition mirrored :: "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite" where
  "mirrored st account s =
     s\<lparr>sx_frozen := (sx_frozen s)
          (account := min (frozen_targets st account) (sx_balance s account)),
       sx_address_frozen := (sx_address_frozen s)(account := restriction_flags st account)\<rparr>"

text \<open>The adapter writes through the token's own freeze functions, with its own permissions.\<close>

definition adapter_frozen_write ::
  "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "adapter_frozen_write self st account s =
     (let wanted = min (frozen_targets st account) (sx_balance s account);
          applied = sx_frozen s account
      in if applied < wanted then trex_freeze_partial self account (wanted - applied) s
         else if wanted < applied then trex_unfreeze_partial self account (applied - wanted) s
         else Some s)"

definition adapter_mirror ::
  "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "adapter_mirror self st account s =
     (case adapter_frozen_write self st account s of
        None \<Rightarrow> None
      | Some s1 \<Rightarrow>
          (if sx_address_frozen s1 account = restriction_flags st account then Some s1
           else trex_set_address_frozen self account (restriction_flags st account) s1))"

lemma adapter_frozen_write_result:
  assumes "adapter_frozen_write self st account s = Some s'"
  shows "s' = frozen_mirrored st account s"
proof -
  let ?wanted = "min (frozen_targets st account) (sx_balance s account)"
  let ?applied = "sx_frozen s account"
  consider (Up) "?applied < ?wanted" | (Down) "?wanted < ?applied" | (Same) "?applied = ?wanted"
    by linarith
  then show ?thesis
  proof cases
    case Up
    have EQ: "adapter_frozen_write self st account s =
              trex_freeze_partial self account (?wanted - ?applied) s"
      unfolding adapter_frozen_write_def Let_def by (simp only: if_P[OF Up])
    have "trex_freeze_partial self account (?wanted - ?applied) s = Some s'" using assms EQ by simp
    then have "s' = s\<lparr>sx_frozen := (sx_frozen s)(account := ?applied + (?wanted - ?applied))\<rparr>"
      by (simp add: U6_freeze_partial)
    then show ?thesis using Up by (simp add: frozen_mirrored_def)
  next
    case Down
    then have NOTUP: "\<not> ?applied < ?wanted" by linarith
    have EQ: "adapter_frozen_write self st account s =
              trex_unfreeze_partial self account (?applied - ?wanted) s"
      unfolding adapter_frozen_write_def Let_def by (simp only: if_not_P[OF NOTUP] if_P[OF Down])
    have "trex_unfreeze_partial self account (?applied - ?wanted) s = Some s'" using assms EQ by simp
    then have "s' = s\<lparr>sx_frozen := (sx_frozen s)(account := ?applied - (?applied - ?wanted))\<rparr>"
      by (simp add: U6_unfreeze_partial)
    then show ?thesis using Down by (simp add: frozen_mirrored_def)
  next
    case Same
    have N1: "\<not> ?applied < ?wanted" and N2: "\<not> ?wanted < ?applied" using Same by simp_all
    have EQ: "adapter_frozen_write self st account s = Some s"
      unfolding adapter_frozen_write_def Let_def by (simp only: if_not_P[OF N1] if_not_P[OF N2])
    have "s' = s" using assms EQ by simp
    moreover have "(sx_frozen s)(account := ?wanted) = sx_frozen s" using Same by (simp add: fun_eq_iff)
    ultimately show ?thesis by (simp add: frozen_mirrored_def)
  qed
qed

lemma adapter_frozen_write_succeeds:
  assumes "self \<in> sx_members s Perm_Partial_Freezer"
  shows "adapter_frozen_write self st account s = Some (frozen_mirrored st account s)"
proof -
  let ?wanted = "min (frozen_targets st account) (sx_balance s account)"
  let ?applied = "sx_frozen s account"
  consider (Up) "?applied < ?wanted" | (Down) "?wanted < ?applied" | (Same) "?applied = ?wanted"
    by linarith
  then show ?thesis
  proof cases
    case Up
    have EQ: "adapter_frozen_write self st account s =
              trex_freeze_partial self account (?wanted - ?applied) s"
      unfolding adapter_frozen_write_def Let_def by (simp only: if_P[OF Up])
    have ROOM: "?wanted - ?applied \<le> sx_balance s account - ?applied" by simp
    have "trex_freeze_partial self account (?wanted - ?applied) s =
          Some (s\<lparr>sx_frozen := (sx_frozen s)(account := ?applied + (?wanted - ?applied))\<rparr>)"
      using assms ROOM by (simp add: U6_freeze_partial)
    then show ?thesis using EQ Up by (simp add: frozen_mirrored_def)
  next
    case Down
    then have NOTUP: "\<not> ?applied < ?wanted" by linarith
    have EQ: "adapter_frozen_write self st account s =
              trex_unfreeze_partial self account (?applied - ?wanted) s"
      unfolding adapter_frozen_write_def Let_def by (simp only: if_not_P[OF NOTUP] if_P[OF Down])
    have "trex_unfreeze_partial self account (?applied - ?wanted) s =
          Some (s\<lparr>sx_frozen := (sx_frozen s)(account := ?applied - (?applied - ?wanted))\<rparr>)"
      using assms by (simp add: U6_unfreeze_partial)
    then show ?thesis using EQ Down by (simp add: frozen_mirrored_def)
  next
    case Same
    have N1: "\<not> ?applied < ?wanted" and N2: "\<not> ?wanted < ?applied" using Same by simp_all
    have EQ: "adapter_frozen_write self st account s = Some s"
      unfolding adapter_frozen_write_def Let_def by (simp only: if_not_P[OF N1] if_not_P[OF N2])
    have "(sx_frozen s)(account := ?wanted) = sx_frozen s" using Same by (simp add: fun_eq_iff)
    then show ?thesis using EQ by (simp add: frozen_mirrored_def)
  qed
qed

lemma adapter_mirror_result:
  assumes "adapter_mirror self st account s = Some s'"
  shows "s' = mirrored st account s"
proof -
  obtain s1 where W: "adapter_frozen_write self st account s = Some s1"
    using assms by (auto simp: adapter_mirror_def split: option.splits)
  have S1: "s1 = frozen_mirrored st account s" by (rule adapter_frozen_write_result[OF W])
  show ?thesis
  proof (cases "sx_address_frozen s1 account = restriction_flags st account")
    case True
    have "s' = s1" using assms W True by (simp add: adapter_mirror_def)
    moreover have "(sx_address_frozen s)(account := restriction_flags st account) = sx_address_frozen s"
      using True S1 by (simp add: fun_eq_iff frozen_mirrored_def)
    ultimately show ?thesis using S1 by (simp add: mirrored_def frozen_mirrored_def)
  next
    case False
    have "trex_set_address_frozen self account (restriction_flags st account) s1 = Some s'"
      using assms W False by (simp add: adapter_mirror_def)
    then have "s' = s1\<lparr>sx_address_frozen :=
                         (sx_address_frozen s1)(account := restriction_flags st account)\<rparr>"
      by (simp add: U6_set_address_frozen)
    then show ?thesis using S1 by (simp add: mirrored_def frozen_mirrored_def)
  qed
qed

lemma adapter_mirror_succeeds:
  assumes "self \<in> sx_members s Perm_Partial_Freezer" and "self \<in> sx_members s Perm_Address_Freezer"
  shows "adapter_mirror self st account s = Some (mirrored st account s)"
proof -
  have W: "adapter_frozen_write self st account s = Some (frozen_mirrored st account s)"
    by (rule adapter_frozen_write_succeeds[OF assms(1)])
  let ?s1 = "frozen_mirrored st account s"
  have MEM: "self \<in> sx_members ?s1 Perm_Address_Freezer"
    using assms(2) by (simp add: frozen_mirrored_def)
  show ?thesis
  proof (cases "sx_address_frozen ?s1 account = restriction_flags st account")
    case True
    have "(sx_address_frozen s)(account := restriction_flags st account) = sx_address_frozen s"
      using True by (simp add: fun_eq_iff frozen_mirrored_def)
    then show ?thesis using W True by (simp add: adapter_mirror_def mirrored_def frozen_mirrored_def)
  next
    case False
    have "trex_set_address_frozen self account (restriction_flags st account) ?s1 =
          Some (?s1\<lparr>sx_address_frozen :=
                      (sx_address_frozen ?s1)(account := restriction_flags st account)\<rparr>)"
      using MEM by (simp add: U6_set_address_frozen)
    then show ?thesis using W False by (simp add: adapter_mirror_def mirrored_def frozen_mirrored_def)
  qed
qed

fun mirrored_all :: "trust_compositional_state \<Rightarrow> trust_address list \<Rightarrow> trex_suite \<Rightarrow> trex_suite" where
  "mirrored_all st [] s = s"
| "mirrored_all st (account # rest) s = mirrored_all st rest (mirrored st account s)"

fun adapter_mirror_all ::
  "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_address list \<Rightarrow> trex_suite \<Rightarrow> trex_suite option"
where
  "adapter_mirror_all self st [] s = Some s"
| "adapter_mirror_all self st (account # rest) s =
     (case adapter_mirror self st account s of
        None \<Rightarrow> None
      | Some s1 \<Rightarrow> adapter_mirror_all self st rest s1)"

lemma adapter_mirror_all_result:
  assumes "adapter_mirror_all self st accounts s = Some s'"
  shows "s' = mirrored_all st accounts s"
  using assms
proof (induction accounts arbitrary: s)
  case Nil
  then show ?case by simp
next
  case (Cons account rest)
  obtain s1 where ONE: "adapter_mirror self st account s = Some s1"
      and REST: "adapter_mirror_all self st rest s1 = Some s'"
    using Cons.prems by (auto split: option.splits)
  have "s1 = mirrored st account s" by (rule adapter_mirror_result[OF ONE])
  then show ?case using Cons.IH[OF REST] by simp
qed

text \<open>The mirror writes change the upstream frozen amounts and address freezes of the listed
  accounts and nothing else.\<close>

lemma mirrored_all_frame:
  "sx_token (mirrored_all st accounts s) = sx_token s \<and>
   sx_balance (mirrored_all st accounts s) = sx_balance s \<and>
   sx_native_supply (mirrored_all st accounts s) = sx_native_supply s \<and>
   sx_bridged (mirrored_all st accounts s) = sx_bridged s \<and>
   sx_paused (mirrored_all st accounts s) = sx_paused s \<and>
   sx_compliance (mirrored_all st accounts s) = sx_compliance s \<and>
   sx_registry (mirrored_all st accounts s) = sx_registry s \<and>
   sx_route_open (mirrored_all st accounts s) = sx_route_open s \<and>
   sx_stored_identity (mirrored_all st accounts s) = sx_stored_identity s \<and>
   sx_revoked (mirrored_all st accounts s) = sx_revoked s \<and>
   sx_factory_links (mirrored_all st accounts s) = sx_factory_links s \<and>
   sx_factory_identity (mirrored_all st accounts s) = sx_factory_identity s \<and>
   sx_factory_revoked (mirrored_all st accounts s) = sx_factory_revoked s \<and>
   sx_claims_ok (mirrored_all st accounts s) = sx_claims_ok s \<and>
   sx_checks_disabled (mirrored_all st accounts s) = sx_checks_disabled s \<and>
   sx_modules (mirrored_all st accounts s) = sx_modules s \<and>
   sx_members (mirrored_all st accounts s) = sx_members s \<and>
   sx_role_admin (mirrored_all st accounts s) = sx_role_admin s \<and>
   sx_beacon_owner (mirrored_all st accounts s) = sx_beacon_owner s \<and>
   sx_beacon_code (mirrored_all st accounts s) = sx_beacon_code s \<and>
   sx_proxy_code (mirrored_all st accounts s) = sx_proxy_code s"
  by (induction accounts arbitrary: s) (simp_all add: mirrored_def)

lemma mirrored_all_outside:
  assumes "account \<notin> set accounts"
  shows "sx_frozen (mirrored_all st accounts s) account = sx_frozen s account \<and>
         sx_address_frozen (mirrored_all st accounts s) account = sx_address_frozen s account"
  using assms by (induction accounts arbitrary: s) (simp_all add: mirrored_def)

lemma mirrored_all_inside:
  assumes "account \<in> set accounts"
  shows "sx_frozen (mirrored_all st accounts s) account =
           min (frozen_targets st account) (sx_balance s account) \<and>
         sx_address_frozen (mirrored_all st accounts s) account = restriction_flags st account"
  using assms
proof (induction accounts arbitrary: s)
  case Nil
  then show ?case by simp
next
  case (Cons first rest)
  show ?case
  proof (cases "account \<in> set rest")
    case True
    have "sx_balance (mirrored st first s) account = sx_balance s account"
      by (simp add: mirrored_def)
    then show ?thesis using Cons.IH[OF True, of "mirrored st first s"] by simp
  next
    case False
    then have FIRST: "account = first" using Cons.prems by simp
    show ?thesis
      using mirrored_all_outside[OF False, of st "mirrored st first s"] FIRST
      by (simp add: mirrored_def)
  qed
qed

definition adapter_owned :: "adapter_state \<Rightarrow> trex_suite \<Rightarrow> trust_address \<Rightarrow> bool" where
  "adapter_owned ad s account \<longleftrightarrow>
     sx_frozen s account = ad_applied ad account \<and>
     sx_address_frozen s account = restriction_flags (ad_kernel ad) account"

section \<open>The live conditions\<close>

text \<open>A Verified Full adapter checks the observed proxy hashes at the five upstream
  slots, the ownership and implementation of their beacons, the two token connections,
  and the TRUST module bindings. A Partial adapter checks the two token connections and
  the module bindings. An entry in the module set represents a live binding of the module
  to the compliance contract recorded in the suite.\<close>

definition unit_live :: "erc3643_unit \<Rightarrow> trex_suite \<Rightarrow> bool" where
  "unit_live U s \<longleftrightarrow>
     (unit_sealed_suite U \<longrightarrow>
        unit_beacons U = {..<5} \<and>
        (\<forall>slot<5. sx_proxy_code s slot = unit_pinned_proxy_code U slot) \<and>
        (\<forall>beacon\<in>unit_beacons U.
           sx_beacon_owner s beacon = 0 \<and> sx_beacon_code s beacon = unit_pinned_code U beacon)) \<and>
     sx_compliance s = unit_compliance U \<and> sx_registry s = unit_registry U \<and>
     unit_rule_module U \<in> sx_modules s \<and> unit_tracker_module U \<in> sx_modules s"

theorem live_full_is_conjunction:
  "unit_live U s \<longleftrightarrow>
     (unit_sealed_suite U \<longrightarrow>
        unit_beacons U = {..<5} \<and>
        (\<forall>slot<5. sx_proxy_code s slot = unit_pinned_proxy_code U slot) \<and>
        (\<forall>beacon\<in>unit_beacons U. sx_beacon_owner s beacon = 0) \<and>
        (\<forall>beacon\<in>unit_beacons U. sx_beacon_code s beacon = unit_pinned_code U beacon)) \<and>
     (sx_compliance s = unit_compliance U \<and> sx_registry s = unit_registry U) \<and>
     (unit_rule_module U \<in> sx_modules s \<and> unit_tracker_module U \<in> sx_modules s)"
  by (auto simp: unit_live_def)

definition unit_reports_full :: "erc3643_unit \<Rightarrow> trex_suite \<Rightarrow> bool" where
  "unit_reports_full U s \<longleftrightarrow> unit_sealed_suite U \<and> unit_live U s"

theorem full_refuses_each_changed_proxy_code:
  assumes "slot < 5" "sx_proxy_code s slot \<noteq> unit_pinned_proxy_code U slot"
  shows "\<not> unit_reports_full U s"
  using assms by (auto simp: unit_reports_full_def unit_live_def)

theorem full_refuses_each_changed_beacon:
  assumes "slot < 5"
    "sx_beacon_owner s slot \<noteq> 0 \<or> sx_beacon_code s slot \<noteq> unit_pinned_code U slot"
  shows "\<not> unit_reports_full U s"
  using assms by (auto simp: unit_reports_full_def unit_live_def)

theorem full_refuses_changed_connections:
  assumes "sx_compliance s \<noteq> unit_compliance U \<or> sx_registry s \<noteq> unit_registry U"
  shows "\<not> unit_reports_full U s"
  using assms by (auto simp: unit_reports_full_def unit_live_def)

theorem full_refuses_missing_trust_binding:
  assumes "unit_rule_module U \<notin> sx_modules s \<or> unit_tracker_module U \<notin> sx_modules s"
  shows "\<not> unit_reports_full U s"
  using assms by (auto simp: unit_reports_full_def unit_live_def)

text \<open>The live conditions read no permission.\<close>

theorem live_conditions_do_not_read_the_permissions:
  "unit_live U (s\<lparr>sx_members := members\<rparr>) = unit_live U s"
  by (simp add: unit_live_def)

section \<open>The registry's judgment\<close>

definition forward_moves :: "legal_action_kind \<Rightarrow> bool" where
  "forward_moves action \<longleftrightarrow> action \<noteq> Legal_Freeze \<and> action \<noteq> Legal_Restrict"

definition forward_target :: "trust_forward_command \<Rightarrow> trust_address" where
  "forward_target command =
     (if forward_action command = Legal_Seize then forward_custodian command
      else forward_destination command)"

definition adapter_forward_judgment ::
  "erc3643_unit \<Rightarrow> adapter_state \<Rightarrow> trex_suite \<Rightarrow> trust_forward_command \<Rightarrow> bool"
where
  "adapter_forward_judgment U ad s command =
     (case forward_action command of
        Legal_Freeze \<Rightarrow> True
      | Legal_Restrict \<Rightarrow> True
      | Legal_Seize \<Rightarrow>
          trex_identity_of s (forward_subject command) \<noteq> 0 \<and> trex_verified s (unit_adapter U)
      | Legal_Recover \<Rightarrow>
          trex_verified s (forward_destination command) \<and>
          trex_identity_of s (forward_destination command) \<noteq>
            (if open_case (ad_kernel ad) (forward_case command)
             then ad_custody_identity ad (forward_case command)
             else trex_identity_of s (forward_source command))
      | _ \<Rightarrow> trex_verified s (forward_destination command))"

definition adapter_reversal_judgment ::
  "erc3643_unit \<Rightarrow> adapter_state \<Rightarrow> trex_suite \<Rightarrow> trust_reversal_command \<Rightarrow> bool"
where
  "adapter_reversal_judgment U ad s command =
     (case reversal_kind command of
        TRUST_RELEASE \<Rightarrow>
          (case reversal_original (ad_kernel ad) command of
             None \<Rightarrow> False
           | Some original \<Rightarrow>
               (case custody_records (ad_kernel ad) (abstract_case original) of
                  None \<Rightarrow> False
                | Some custody \<Rightarrow>
                    trex_verified s (release_effective_destination command custody) \<and>
                    (reversal_destination command \<noteq> 0 \<longrightarrow>
                       trex_identity_of s (reversal_destination command) =
                         ad_custody_identity ad (abstract_case original))))
      | _ \<Rightarrow> True)"

text \<open>The answers of the adapter's two bindings, in the form the kernel model consults them.
  The IDENTITY binding is the Identity Registry: eligibility for an ISSUE (code 64), the
  same nonzero identity for a REKEY (66) and for a RELEASE to another account (129).  The
  POLICY binding is the compliance contract, asked about an ISSUE only.\<close>

definition adapter_answers ::
  "erc3643_unit \<Rightarrow> issuer_modules \<Rightarrow> adapter_state \<Rightarrow> trex_suite \<Rightarrow> trust_dependency_answers"
where
  "adapter_answers U env ad s consultation =
     (let subject = consultation_subject consultation;
          destination = consultation_destination consultation;
          operation = consultation_operation consultation;
          verdict =
            (case consultation_kind consultation of
               TRUST_IDENTITY \<Rightarrow>
                 (if operation = 64 then trex_verified s destination
                  else if operation = 66 then
                    trex_verified s destination \<and> trex_identity_of s subject \<noteq> 0 \<and>
                    trex_identity_of s destination = trex_identity_of s subject
                  else if operation = 129 then
                    trex_verified s destination \<and>
                    (destination = subject \<or>
                     (trex_identity_of s subject \<noteq> 0 \<and>
                      trex_identity_of s destination = trex_identity_of s subject))
                  else True)
             | TRUST_POLICY \<Rightarrow>
                 (if operation = 64 then
                    trex_can_transfer (unit_hooks U env) ad s
                      \<lparr>move_source = 0, move_destination = destination,
                       move_amount = consultation_amount consultation, move_kind = Move_Mint\<rparr>
                  else True)
             | _ \<Rightarrow> True)
      in if verdict then Dependency_Applicable 0 else Dependency_Rejected)"

lemma adapter_answer_applicable:
  "consultation_applicable (adapter_answers U env ad s) consultation \<longleftrightarrow>
     (case consultation_kind consultation of
        TRUST_IDENTITY \<Rightarrow>
          (if consultation_operation consultation = 64
           then trex_verified s (consultation_destination consultation)
           else if consultation_operation consultation = 66 then
             trex_verified s (consultation_destination consultation) \<and>
             trex_identity_of s (consultation_subject consultation) \<noteq> 0 \<and>
             trex_identity_of s (consultation_destination consultation) =
               trex_identity_of s (consultation_subject consultation)
           else if consultation_operation consultation = 129 then
             trex_verified s (consultation_destination consultation) \<and>
             (consultation_destination consultation = consultation_subject consultation \<or>
              (trex_identity_of s (consultation_subject consultation) \<noteq> 0 \<and>
               trex_identity_of s (consultation_destination consultation) =
                 trex_identity_of s (consultation_subject consultation)))
           else True)
      | TRUST_POLICY \<Rightarrow>
          (if consultation_operation consultation = 64 then
             trex_can_transfer (unit_hooks U env) ad s
               \<lparr>move_source = 0, move_destination = consultation_destination consultation,
                move_amount = consultation_amount consultation, move_kind = Move_Mint\<rparr>
           else True)
      | _ \<Rightarrow> True)"
  by (auto simp: consultation_applicable_def adapter_answers_def Let_def
      split: trust_binding_kind.splits)

section \<open>The upstream call of a command\<close>

text \<open>Immediately before the upstream call the adapter records the movement; after the call
  it checks that the record was consumed.\<close>

definition adapter_move ::
  "erc3643_unit \<Rightarrow> issuer_modules \<Rightarrow> trex_movement \<Rightarrow> trex_identity \<Rightarrow> adapter_state \<Rightarrow>
   trex_suite \<Rightarrow> (trex_suite \<times> adapter_state) option"
where
  "adapter_move U env m holder ad s =
     (let self = unit_adapter U;
          hooks = unit_hooks U env;
          armed = ad\<lparr>ad_recorded := Some m\<rparr>;
          called =
            (case move_kind m of
               Move_Forced \<Rightarrow>
                 trex_forced_transfer hooks self (move_source m) (move_destination m)
                   (move_amount m) s armed
             | Move_Mint \<Rightarrow> trex_mint hooks self (move_destination m) (move_amount m) s armed
             | Move_Burn \<Rightarrow> trex_burn hooks self (move_source m) (move_amount m) s armed
             | Move_Recovery \<Rightarrow>
                 trex_recovery hooks self (move_source m) (move_destination m) holder s armed
             | _ \<Rightarrow> None)
      in case called of
           None \<Rightarrow> None
         | Some (s1, ad1) \<Rightarrow> (if ad_recorded ad1 = None then Some (s1, ad1) else None))"

lemma armed_tracker_consumes:
  assumes "hook_tracker (unit_hooks U env) s m (ad\<lparr>ad_recorded := Some m\<rparr>) = Some ad1"
      and "ad_recorded ad1 = None"
  shows "ad1 = ad\<lparr>ad_recorded := None\<rparr>"
  using unit_tracker_keeps_or_consumes[OF assms(1)] assms(2) by auto

text \<open>The four movements an adapter makes, each with its exact upstream effect.\<close>

lemma adapter_forced_move:
  assumes OK: "adapter_move U env m holder ad s = Some (s1, ad1)"
      and KIND: "move_kind m = Move_Forced"
  shows "ad1 = ad\<lparr>ad_recorded := None\<rparr>"
    and "s1 = s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                                 (move_amount m),
                  sx_frozen := (sx_frozen s)
                    (move_source m := min (sx_frozen s (move_source m))
                                         (sx_balance s (move_source m) - move_amount m))\<rparr>"
    and "\<not> sx_paused s" and "trex_verified s (move_destination m)"
proof -
  let ?hooks = "unit_hooks U env"
  let ?armed = "ad\<lparr>ad_recorded := Some m\<rparr>"
  have CALL: "trex_forced_transfer ?hooks (unit_adapter U) (move_source m) (move_destination m)
                (move_amount m) s ?armed = Some (s1, ad1)"
    and CONSUMED: "ad_recorded ad1 = None"
    using OK KIND by (auto simp: adapter_move_def Let_def split: option.splits if_splits)
  note F = CALL[unfolded U1_forced_transfer]
  have M: "\<lparr>move_source = move_source m, move_destination = move_destination m,
            move_amount = move_amount m, move_kind = Move_Forced\<rparr> = m"
    using KIND by simp
  have TR: "hook_tracker ?hooks s m ?armed = Some ad1" using F M by simp
  show "ad1 = ad\<lparr>ad_recorded := None\<rparr>" by (rule armed_tracker_consumes[OF TR CONSUMED])
  show "s1 = s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                                 (move_amount m),
                  sx_frozen := (sx_frozen s)
                    (move_source m := min (sx_frozen s (move_source m))
                                         (sx_balance s (move_source m) - move_amount m))\<rparr>"
    using F by simp
  show "\<not> sx_paused s" using F by simp
  show "trex_verified s (move_destination m)" using F by simp
qed

lemma adapter_mint_move:
  assumes OK: "adapter_move U env m holder ad s = Some (s1, ad1)"
      and KIND: "move_kind m = Move_Mint" and SRC: "move_source m = 0"
  shows "ad1 = ad\<lparr>ad_recorded := None\<rparr>"
    and "s1 = s\<lparr>sx_balance := (sx_balance s)
                    (move_destination m := sx_balance s (move_destination m) + move_amount m),
                  sx_native_supply := sx_native_supply s + move_amount m\<rparr>"
proof -
  let ?hooks = "unit_hooks U env"
  let ?armed = "ad\<lparr>ad_recorded := Some m\<rparr>"
  have CALL: "trex_mint ?hooks (unit_adapter U) (move_destination m) (move_amount m) s ?armed =
                Some (s1, ad1)"
    and CONSUMED: "ad_recorded ad1 = None"
    using OK KIND by (auto simp: adapter_move_def Let_def split: option.splits if_splits)
  note F = CALL[unfolded U3_issuance]
  have M: "\<lparr>move_source = 0, move_destination = move_destination m,
            move_amount = move_amount m, move_kind = Move_Mint\<rparr> = m"
    using KIND SRC by simp
  have TR: "hook_tracker ?hooks s m ?armed = Some ad1" using F M by simp
  show "ad1 = ad\<lparr>ad_recorded := None\<rparr>" by (rule armed_tracker_consumes[OF TR CONSUMED])
  show "s1 = s\<lparr>sx_balance := (sx_balance s)
                    (move_destination m := sx_balance s (move_destination m) + move_amount m),
                  sx_native_supply := sx_native_supply s + move_amount m\<rparr>"
    using F by simp
qed

lemma adapter_burn_move:
  assumes OK: "adapter_move U env m holder ad s = Some (s1, ad1)"
      and KIND: "move_kind m = Move_Burn" and DST: "move_destination m = 0"
  shows "ad1 = ad\<lparr>ad_recorded := None\<rparr>"
    and "s1 = s\<lparr>sx_balance := (sx_balance s)
                    (move_source m := sx_balance s (move_source m) - move_amount m),
                  sx_native_supply := sx_native_supply s - move_amount m,
                  sx_frozen := (sx_frozen s)
                    (move_source m := min (sx_frozen s (move_source m))
                                         (sx_balance s (move_source m) - move_amount m))\<rparr>"
proof -
  let ?hooks = "unit_hooks U env"
  let ?armed = "ad\<lparr>ad_recorded := Some m\<rparr>"
  have CALL: "trex_burn ?hooks (unit_adapter U) (move_source m) (move_amount m) s ?armed =
                Some (s1, ad1)"
    and CONSUMED: "ad_recorded ad1 = None"
    using OK KIND by (auto simp: adapter_move_def Let_def split: option.splits if_splits)
  note F = CALL[unfolded U4_burn]
  have M: "\<lparr>move_source = move_source m, move_destination = 0,
            move_amount = move_amount m, move_kind = Move_Burn\<rparr> = m"
    using KIND DST by simp
  have TR: "hook_tracker ?hooks s m ?armed = Some ad1" using F M by simp
  show "ad1 = ad\<lparr>ad_recorded := None\<rparr>" by (rule armed_tracker_consumes[OF TR CONSUMED])
  show "s1 = s\<lparr>sx_balance := (sx_balance s)
                    (move_source m := sx_balance s (move_source m) - move_amount m),
                  sx_native_supply := sx_native_supply s - move_amount m,
                  sx_frozen := (sx_frozen s)
                    (move_source m := min (sx_frozen s (move_source m))
                                         (sx_balance s (move_source m) - move_amount m))\<rparr>"
    using F by simp
qed

lemma adapter_recovery_move:
  assumes OK: "adapter_move U env m holder ad s = Some (s1, ad1)"
      and KIND: "move_kind m = Move_Recovery"
      and AMOUNT: "move_amount m = sx_balance s (move_source m)"
      and KNOWN: "trex_contains s (move_destination m)"
  shows "ad1 = ad\<lparr>ad_recorded := None\<rparr>"
    and "s1 = s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                                 (sx_balance s (move_source m)),
                  sx_frozen := (sx_frozen s)
                    (move_source m := 0,
                     move_destination m := sx_frozen s (move_destination m) +
                                           sx_frozen s (move_source m)),
                  sx_address_frozen :=
                    (if sx_address_frozen s (move_source m)
                     then (sx_address_frozen s)(move_source m := False, move_destination m := True)
                     else sx_address_frozen s),
                  sx_revoked :=
                    (if trex_locally_active s (move_source m)
                     then (sx_revoked s)(move_source m := True) else sx_revoked s)\<rparr>"
    and "\<not> sx_paused s"
proof -
  let ?hooks = "unit_hooks U env"
  let ?armed = "ad\<lparr>ad_recorded := Some m\<rparr>"
  have CALL: "trex_recovery ?hooks (unit_adapter U) (move_source m) (move_destination m) holder s
                ?armed = Some (s1, ad1)"
    and CONSUMED: "ad_recorded ad1 = None"
    using OK KIND by (auto simp: adapter_move_def Let_def split: option.splits if_splits)
  note F = CALL[unfolded U2_recovery_to_a_known_wallet[OF KNOWN]]
  have M: "\<lparr>move_source = move_source m, move_destination = move_destination m,
            move_amount = sx_balance s (move_source m), move_kind = Move_Recovery\<rparr> = m"
    using KIND AMOUNT by simp
  have TR: "hook_tracker ?hooks s m ?armed = Some ad1" using F M by simp
  show "ad1 = ad\<lparr>ad_recorded := None\<rparr>" by (rule armed_tracker_consumes[OF TR CONSUMED])
  show "s1 = s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                                 (sx_balance s (move_source m)),
                  sx_frozen := (sx_frozen s)
                    (move_source m := 0,
                     move_destination m := sx_frozen s (move_destination m) +
                                           sx_frozen s (move_source m)),
                  sx_address_frozen :=
                    (if sx_address_frozen s (move_source m)
                     then (sx_address_frozen s)(move_source m := False, move_destination m := True)
                     else sx_address_frozen s),
                  sx_revoked :=
                    (if trex_locally_active s (move_source m)
                     then (sx_revoked s)(move_source m := True) else sx_revoked s)\<rparr>"
    using F by simp
  show "\<not> sx_paused s" using F by simp
qed

end
