(*
  Composed runs of an ERC-3643 conformance unit and the kernel invariant.

  A run is a sequence of successful top-level calls of the unit: typed
  commands, holding operations and resynchronisations through the adapter,
  operations of the issuer gate and of the authority registers, ordinary
  transfers, and calls of other accounts to the functions of the token suite.

  Every step taken where both TRUST modules are bound projects to a kernel
  transition, an ordinary transfer the kernel allows, a change of a binding or
  of an authority register, the credit of a holding recalled from another
  chain, or no change of the view.  Each of these preserves the kernel's state
  invariant, so the invariant holds along every such run.  A run that starts
  in a sealed unit stays sealed, so the condition on the modules holds at
  every step of it.

  The view counts the supply on this chain.  The total supply a token with a
  cross-chain route reports is that supply and the holdings on other chains.
*)

theory TRUST_ERC3643_Unit_Run
  imports TRUST_Rekey_Controls TRUST_Holding_Preservation "ERC_TRUST.TRUST_ERC3643_Applied_Operations"
begin

section \<open>A projected step preserves the state invariant\<close>

lemma state_wf_in_larger_supports:
  assumes "state_wf B D st" and "A \<subseteq> B" and "C \<subseteq> D"
  shows "\<exists>B D. A \<subseteq> B \<and> C \<subseteq> D \<and> state_wf B D st"
  using assms by blast

lemma unit_rebind_preserves_state_wf:
  "state_wf A C (unit_rebound_kernel st kind binding) = state_wf A C st"
proof -
  let ?post = "unit_rebound_kernel st kind binding"
  have CHAIN: "live_freeze_chain ?post wallet case_id chain = live_freeze_chain st wallet case_id chain"
    for wallet case_id chain
    by (induction chain) (simp_all add: unit_rebound_kernel_def bind_with_judgment_def record_at_def link_at_def)
  have STRUCTURE: "regulatory_structure_wf ?post = regulatory_structure_wf st"
    unfolding structure_defs
    by (simp only: CHAIN;
        simp add: unit_rebound_kernel_def bind_with_judgment_def record_at_def link_at_def open_case_def
          cong: option.case_cong trust_case_phase.case_cong trust_case_family.case_cong legal_action_kind.case_cong)
  have ACCOUNTING: "accounting_state_wf A C ?post = accounting_state_wf A C st"
    by (simp add: unit_rebound_kernel_def bind_with_judgment_def accounting_state_wf_def
        balance_wf_def case_scope_def custody_consistent_def active_custody_sum_def
        custody_case_wf_def open_case_def)
  show ?thesis by (simp only: state_wf_def STRUCTURE ACCOUNTING)
qed

theorem kernel_projection_preserves_state_wf:
  assumes WF: "state_wf A C k" and P: "kernel_projection endpoint k k'"
  shows "\<exists>B D. A \<subseteq> B \<and> C \<subseteq> D \<and> state_wf B D k'"
  using P unfolding kernel_projection_def
proof (elim disjE exE conjE, goal_cases)
  case 1
  then show ?case using WF by blast
next
  case (2 sender time command witness)
  note R = forward_preserves_state_wf[OF WF 2(1)]
  show ?case unfolding 2(2) by (rule state_wf_in_larger_supports[OF R]) auto
next
  case (3 sender time command witness)
  note R = reversal_preserves_state_wf[OF WF 3(1)]
  show ?case unfolding 3(2) by (rule state_wf_in_larger_supports[OF R]) auto
next
  case (4 answers sender time command witness)
  show ?case
  proof (cases "holding_admitted endpoint answers k sender time command")
    case True
    have WF': "state_wf (A \<union> holding_support command) C (holding_success_state k command witness)"
      by (rule holding_preserves_state_wf[OF WF True])
    have "k' = holding_success_state k command witness"
      using 4 True by (simp add: holding_transition_def)
    then show ?thesis using WF' by blast
  next
    case False
    have "k' = k"
      using 4 False by (simp add: holding_transition_def)
    then show ?thesis using WF by blast
  qed
next
  case (5 src dst amount)
  note R = ordinary_transfer_preserves_state_wf[OF WF 5(1)]
  show ?case unfolding 5(2) by (rule state_wf_in_larger_supports[OF R]) auto
next
  case (6 kind binding)
  have "state_wf A C k'" using WF 6 by (simp add: unit_rebind_preserves_state_wf)
  then show ?case by blast
next
  case (7 ref account active)
  have "state_wf A C k'" using WF 7 by (simp add: authority_rotation_preserves_state_wf)
  then show ?case by blast
next
  case (8 ref account active)
  have "state_wf A C k'" using WF 8 by (simp add: issuer_authority_rotation_preserves_state_wf)
  then show ?case by blast
next
  case (9 account amount)
  note R = issue_effect_preserves_state_wf[OF WF, of account amount]
  show ?case unfolding 9 by (rule state_wf_in_larger_supports[OF R]) auto
qed

section \<open>Row 3: an ordinary transfer that the rule module admits preserves the invariant\<close>

theorem rule_admitted_transfer_preserves_state_wf:
  assumes WF: "state_wf A C (unit_view ad s)"
      and BOUND: "unit_rule_module U \<in> sx_modules s"
      and OK: "trex_transfer (unit_hooks U env) src dst amount s ad = Some (s', ad')"
  shows "\<exists>B. A \<subseteq> B \<and> state_wf B C (unit_view ad' s')"
proof (cases "0 < amount")
  case True
  note T = ordinary_transfer_through_the_rule_module[OF BOUND OK]
  note R = ordinary_transfer_preserves_state_wf[OF WF T(2)[OF True]]
  have "A \<subseteq> A \<union> {src, dst} \<and> state_wf (A \<union> {src, dst}) C (unit_view ad' s')"
    using R T(3) by auto
  then show ?thesis by blast
next
  case False
  note T = ordinary_transfer_through_the_rule_module[OF BOUND OK]
  have "unit_view ad' s' = unit_view ad s"
    using False T(4,5) by (simp add: unit_view_def zero_transfer_changes_no_balance)
  then show ?thesis using WF by auto
qed

section \<open>Row 17: runs\<close>

fun unit_run ::
  "erc3643_unit \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> unit_call list \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> bool"
where
  "unit_run U start [] final = (start = final)"
| "unit_run U start (call # rest) final =
     (case unit_step U call start of
        None \<Rightarrow> False
      | Some middle \<Rightarrow> unit_run U middle rest final)"

theorem unit_atomic_steps_matches_unit_run:
  "unit_atomic_steps U calls start = Some final \<longleftrightarrow> unit_run U start calls final"
  by (induction calls arbitrary: start) (simp_all split: option.splits)

text \<open>A run on which both TRUST modules are bound before every step.  A Partial adapter
  reverts where they are not; what other accounts do there is outside this model.\<close>

fun bound_run ::
  "erc3643_unit \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> unit_call list \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> bool"
where
  "bound_run U start [] final = (start = final)"
| "bound_run U start (call # rest) final =
     (unit_rule_module U \<in> sx_modules (snd start) \<and> unit_tracker_module U \<in> sx_modules (snd start) \<and>
      (case unit_step U call start of
         None \<Rightarrow> False
       | Some middle \<Rightarrow> bound_run U middle rest final))"

theorem guarded_step_preserves_state_wf:
  assumes GUARDED: "unit_guarded U (ad, s)"
      and WF: "state_wf A C (unit_view ad s)"
      and STEP: "unit_step U call (ad, s) = Some (ad', s')"
  shows "\<exists>B D. A \<subseteq> B \<and> C \<subseteq> D \<and> state_wf B D (unit_view ad' s')"
  by (rule kernel_projection_preserves_state_wf[OF WF
        unit_step_projects_to_the_kernel(1)[OF GUARDED STEP]])

theorem bound_run_preserves_state_wf:
  assumes RUN: "bound_run U start calls final"
      and BOUNDARY: "ad_recorded (fst start) = None"
      and CONFINED: "custody_confined (unit_adapter U) (ad_kernel (fst start))"
      and WF: "state_wf A C (unit_view (fst start) (snd start))"
  shows "ad_recorded (fst final) = None \<and>
         custody_confined (unit_adapter U) (ad_kernel (fst final)) \<and>
         (\<exists>B D. A \<subseteq> B \<and> C \<subseteq> D \<and> state_wf B D (unit_view (fst final) (snd final)))"
  using RUN BOUNDARY CONFINED WF
proof (induction calls arbitrary: start A C)
  case Nil
  then show ?case by auto
next
  case (Cons call rest)
  obtain ad s where START: "start = (ad, s)" by (cases start)
  have RULE: "unit_rule_module U \<in> sx_modules s" and TRACKER: "unit_tracker_module U \<in> sx_modules s"
    using Cons.prems(1) START by simp_all
  obtain middle where STEP: "unit_step U call (ad, s) = Some middle"
      and REST: "bound_run U middle rest final"
    using Cons.prems(1) START by (auto split: option.splits)
  obtain ad' s' where MIDDLE: "middle = (ad', s')" by (cases middle)
  have GUARDED: "unit_guarded U (ad, s)"
    using RULE TRACKER Cons.prems(2,3) START by (simp add: unit_guarded_def)
  note P = unit_step_projects_to_the_kernel[OF GUARDED STEP[unfolded MIDDLE]]
  have WF0: "state_wf A C (unit_view ad s)" using Cons.prems(4) START by simp
  obtain B D where SUP: "A \<subseteq> B" "C \<subseteq> D" and WF': "state_wf B D (unit_view ad' s')"
    using kernel_projection_preserves_state_wf[OF WF0 P(1)] by blast
  have MIDDLE_RECORD_CLEAR: "ad_recorded (fst middle) = None" using P(2) MIDDLE by simp
  have MIDDLE_CUSTODY_CONFINED: "custody_confined (unit_adapter U) (ad_kernel (fst middle))" using P(3) MIDDLE by simp
  have MIDDLE_WELL_FORMED: "state_wf B D (unit_view (fst middle) (snd middle))" using WF' MIDDLE by simp
  note IH = Cons.IH[OF REST MIDDLE_RECORD_CLEAR MIDDLE_CUSTODY_CONFINED MIDDLE_WELL_FORMED]
  obtain B' D' where LAST: "B \<subseteq> B'" "D \<subseteq> D'"
      "state_wf B' D' (unit_view (fst final) (snd final))"
    using IH by blast
  have "A \<subseteq> B' \<and> C \<subseteq> D' \<and> state_wf B' D' (unit_view (fst final) (snd final))"
    using SUP LAST by blast
  then show ?case using IH by blast
qed

text \<open>Verified Full: a run from a sealed state stays sealed and keeps the invariant.\<close>

theorem sealed_run_preserves_state_wf:
  assumes RUN: "unit_run U start calls final"
      and SEALED: "unit_sealed U start"
      and WF: "state_wf A C (unit_view (fst start) (snd start))"
  shows "unit_sealed U final \<and>
         (\<exists>B D. A \<subseteq> B \<and> C \<subseteq> D \<and> state_wf B D (unit_view (fst final) (snd final)))"
  using RUN SEALED WF
proof (induction calls arbitrary: start A C)
  case Nil
  then show ?case by auto
next
  case (Cons call rest)
  obtain ad s where START: "start = (ad, s)" by (cases start)
  obtain middle where STEP: "unit_step U call (ad, s) = Some middle"
      and REST: "unit_run U middle rest final"
    using Cons.prems(1) START by (auto split: option.splits)
  obtain ad' s' where MIDDLE: "middle = (ad', s')" by (cases middle)
  have SEALED0: "unit_sealed U (ad, s)" using Cons.prems(2) START by simp
  note KEPT = sealed_permissions_fixed(1)[OF SEALED0 STEP[unfolded MIDDLE]]
  note P = unit_step_projects_to_the_kernel[OF sealed_unit_is_guarded[OF SEALED0] STEP[unfolded MIDDLE]]
  have WF0: "state_wf A C (unit_view ad s)" using Cons.prems(3) START by simp
  obtain B D where SUP: "A \<subseteq> B" "C \<subseteq> D" and WF': "state_wf B D (unit_view ad' s')"
    using kernel_projection_preserves_state_wf[OF WF0 P(1)] by blast
  have MIDDLE_SEALED: "unit_sealed U middle" using KEPT MIDDLE by simp
  have MIDDLE_WELL_FORMED: "state_wf B D (unit_view (fst middle) (snd middle))" using WF' MIDDLE by simp
  note IH = Cons.IH[OF REST MIDDLE_SEALED MIDDLE_WELL_FORMED]
  obtain B' D' where LAST: "B \<subseteq> B'" "D \<subseteq> D'"
      "state_wf B' D' (unit_view (fst final) (snd final))"
    using IH by blast
  have "A \<subseteq> B' \<and> C \<subseteq> D' \<and> state_wf B' D' (unit_view (fst final) (snd final))"
    using SUP LAST by blast
  then show ?case using IH by blast
qed

theorem bound_run_preserves_mirror_upper_bound:
  assumes RUN: "bound_run U start calls final"
      and BOUNDARY: "ad_recorded (fst start) = None"
      and CONFINED: "custody_confined (unit_adapter U) (ad_kernel (fst start))"
      and UPPER: "mirror_upper_bound (fst start) (snd start)"
  shows "mirror_upper_bound (fst final) (snd final)"
  using RUN BOUNDARY CONFINED UPPER
proof (induction calls arbitrary: start)
  case Nil
  then show ?case by simp
next
  case (Cons call rest)
  obtain ad s where START: "start = (ad, s)" by (cases start)
  have RULE: "unit_rule_module U \<in> sx_modules s" and TRACKER: "unit_tracker_module U \<in> sx_modules s"
    using Cons.prems(1) START by simp_all
  obtain middle where STEP: "unit_step U call (ad, s) = Some middle"
      and REST: "bound_run U middle rest final"
    using Cons.prems(1) START by (auto split: option.splits)
  obtain ad' s' where MIDDLE: "middle = (ad', s')" by (cases middle)
  have GUARDED: "unit_guarded U (ad, s)"
    using RULE TRACKER Cons.prems(2,3) START by (simp add: unit_guarded_def)
  have UPPER0: "mirror_upper_bound ad s" using Cons.prems(4) START by simp
  note NEXT = STEP[unfolded MIDDLE]
  note PROJECTED = unit_step_projects_to_the_kernel[OF GUARDED NEXT]
  have BOUNDARY1: "ad_recorded (fst middle) = None" using PROJECTED(2) MIDDLE by simp
  have CONFINED1: "custody_confined (unit_adapter U) (ad_kernel (fst middle))" using PROJECTED(3) MIDDLE by simp
  have UPPER1: "mirror_upper_bound (fst middle) (snd middle)"
    using unit_step_preserves_mirror_bound(1)[OF GUARDED UPPER0 NEXT] MIDDLE by simp
  show ?case by (rule Cons.IH[OF REST BOUNDARY1 CONFINED1 UPPER1])
qed

theorem sealed_run_preserves_mirror:
  assumes RUN: "unit_run U start calls final"
      and SEALED: "unit_sealed U start"
      and UPPER: "mirror_upper_bound (fst start) (snd start)"
      and OWNED: "\<forall>wallet. adapter_owned (fst start) (snd start) wallet"
  shows "mirror_upper_bound (fst final) (snd final) \<and>
         (\<forall>wallet. adapter_owned (fst final) (snd final) wallet)"
  using RUN SEALED UPPER OWNED
proof (induction calls arbitrary: start)
  case Nil
  then show ?case by simp
next
  case (Cons call rest)
  obtain ad s where START: "start = (ad, s)" by (cases start)
  obtain middle where STEP: "unit_step U call (ad, s) = Some middle"
      and REST: "unit_run U middle rest final"
    using Cons.prems(1) START by (auto split: option.splits)
  obtain ad' s' where MIDDLE: "middle = (ad', s')" by (cases middle)
  have SEALED0: "unit_sealed U (ad, s)" using Cons.prems(2) START by simp
  have UPPER0: "mirror_upper_bound ad s" using Cons.prems(3) START by simp
  have OWNED0: "\<forall>wallet. adapter_owned ad s wallet" using Cons.prems(4) START by simp
  note NEXT = STEP[unfolded MIDDLE]
  note MIRROR = unit_step_preserves_mirror_bound[OF sealed_unit_is_guarded[OF SEALED0] UPPER0 NEXT]
  have SEALED1: "unit_sealed U middle"
    using sealed_permissions_fixed(1)[OF SEALED0 NEXT] MIDDLE by simp
  have UPPER1: "mirror_upper_bound (fst middle) (snd middle)" using MIRROR(1) MIDDLE by simp
  have OWNED1: "\<forall>wallet. adapter_owned (fst middle) (snd middle) wallet"
    using MIRROR(2)[OF SEALED0 OWNED0] MIDDLE by simp
  show ?case by (rule Cons.IH[OF REST SEALED1 UPPER1 OWNED1])
qed

theorem sealed_run_keeps_registry_attribution:
  assumes RUN: "unit_run U start calls final"
      and SEALED: "unit_sealed U start"
      and KNOWN: "trex_identity_of (snd start) wallet \<noteq> 0"
  shows "trex_identity_of (snd final) wallet = trex_identity_of (snd start) wallet"
  using RUN SEALED KNOWN
proof (induction calls arbitrary: start)
  case Nil
  then show ?case by simp
next
  case (Cons call rest)
  obtain ad s where START: "start = (ad, s)" by (cases start)
  obtain middle where STEP: "unit_step U call (ad, s) = Some middle"
      and REST: "unit_run U middle rest final"
    using Cons.prems(1) START by (auto split: option.splits)
  obtain ad' s' where MIDDLE: "middle = (ad', s')" by (cases middle)
  have SEALED0: "unit_sealed U (ad, s)" using Cons.prems(2) START by simp
  have KNOWN0: "trex_identity_of s wallet \<noteq> 0" using Cons.prems(3) START by simp
  note NEXT = STEP[unfolded MIDDLE]
  have IDENTITY: "trex_identity_of (snd middle) wallet = trex_identity_of (snd start) wallet"
    using sealed_registry_attribution_is_stable[OF SEALED0 NEXT KNOWN0] START MIDDLE by simp
  have SEALED1: "unit_sealed U middle" using sealed_permissions_fixed(1)[OF SEALED0 NEXT] MIDDLE by simp
  have KNOWN1: "trex_identity_of (snd middle) wallet \<noteq> 0" using IDENTITY Cons.prems(3) by simp
  show ?case using Cons.IH[OF REST SEALED1 KNOWN1] IDENTITY by simp
qed

text \<open>The privileged surface along a run: the antecedent is the seal at the start of the
  run, which the sealing transaction establishes.\<close>

theorem sealed_run_privileged_surface:
  assumes RUN: "unit_run U start calls (ad, s)"
      and SEALED: "unit_sealed U start"
      and STEP: "unit_step U call (ad, s) = Some (ad', s')"
      and CHANGED: "sx_balance s' \<noteq> sx_balance s \<or> sx_frozen s' \<noteq> sx_frozen s \<or>
                    sx_address_frozen s' \<noteq> sx_address_frozen s"
  shows "adapter_call call \<or>
         (\<exists>env src dst amount.
            call = Unit_Transfer env src dst amount \<and> 0 < amount \<and>
            amount_within amount
              (trust_rule_limit (unit_view ad s)
                 \<lparr>move_source = src, move_destination = dst, move_amount = amount,
                  move_kind = Move_Transfer\<rparr>) \<and>
            ordinary_transfer_allowed (unit_view ad s) src dst amount)"
proof -
  have HERE: "unit_sealed U (ad, s)"
    using RUN SEALED
  proof (induction calls arbitrary: start)
    case Nil
    then show ?case by simp
  next
    case (Cons first rest)
    obtain ad0 s0 where START: "start = (ad0, s0)" by (cases start)
    obtain middle where FIRST: "unit_step U first (ad0, s0) = Some middle"
        and REST: "unit_run U middle rest (ad, s)"
      using Cons.prems(1) START by (auto split: option.splits)
    obtain ad1 s1 where MIDDLE: "middle = (ad1, s1)" by (cases middle)
    have "unit_sealed U (ad1, s1)"
      by (rule sealed_permissions_fixed(1)[OF _ FIRST[unfolded MIDDLE]])
         (use Cons.prems(2) START in simp)
    then show ?case using Cons.IH[OF REST] MIDDLE by simp
  qed
  show ?thesis by (rule verified_full_privileged_surface[OF HERE STEP CHANGED])
qed

section \<open>The supply of a token with a cross-chain route\<close>

text \<open>The invariant equates the balances on this chain with the supply of the view, which is
  the supply on this chain.  The total supply the token reports adds the holdings on other
  chains.\<close>

theorem reported_supply_counts_holdings_on_other_chains:
  assumes "state_wf A C (unit_view ad s)"
  shows "trex_total_supply s = (\<Sum>account\<in>A. sx_balance s account) + sx_bridged s"
  using assms
  by (simp add: state_wf_def accounting_state_wf_def balance_wf_def unit_view_fields
      U12_reported_total_supply)

end
