(*
  Preservation of state_wf by the typed holding operations of kernel version 3,
  and the results about them that need the well-formedness invariant.

  The effect of a holding operation on the kernel state is a change of
  balances (one balance and the total supply for ISSUE and REDEEM, two
  balances for REKEY), followed by the consumption of the two holding replay
  keys and the write of the receipt hash.  The regulatory structure does not
  read any of those fields, the balance sum follows the total supply, a
  redemption within the ordinary capacity of its account leaves the custody
  backing covered, and the whole balance of a wallet without custody backing
  can move.  The capacity condition of REDEEM and the absent custody backing
  of REKEY are the only state conditions the preservation proof uses.
*)

theory TRUST_Holding_Preservation
  imports TRUST_Release_Preservation "ERC_TRUST.TRUST_Holding_Operations"
begin

section \<open>Regulatory structure is a frame of the holding effect\<close>

lemma chain_issue_frame [simp]:
 "live_freeze_chain (issue_effect st acct n) a c xs = live_freeze_chain st a c xs"
 by (induction xs) (simp_all add: issue_effect_def record_at_def link_at_def)

lemma chain_redeem_frame [simp]:
 "live_freeze_chain (redeem_effect st acct n) a c xs = live_freeze_chain st a c xs"
 by (induction xs) (simp_all add: redeem_effect_def record_at_def link_at_def)

theorem issue_effect_preserves_structure:
 "regulatory_structure_wf (issue_effect st acct n) = regulatory_structure_wf st"
 unfolding structure_defs
 by (simp only: chain_issue_frame; simp add: issue_effect_def record_at_def link_at_def open_case_def cong: option.case_cong trust_case_phase.case_cong trust_case_family.case_cong legal_action_kind.case_cong)

theorem redeem_effect_preserves_structure:
 "regulatory_structure_wf (redeem_effect st acct n) = regulatory_structure_wf st"
 unfolding structure_defs
 by (simp only: chain_redeem_frame; simp add: redeem_effect_def record_at_def link_at_def open_case_def cong: option.case_cong trust_case_phase.case_cong trust_case_family.case_cong legal_action_kind.case_cong)

theorem holding_effect_regulatory_frame:
 "frozen_targets (issue_effect st acct n) = frozen_targets st \<and>
  restriction_flags (issue_effect st acct n) = restriction_flags st \<and>
  custody_backing (issue_effect st acct n) = custody_backing st \<and>
  freeze_heads (issue_effect st acct n) = freeze_heads st \<and>
  restriction_heads (issue_effect st acct n) = restriction_heads st \<and>
  effect_links (issue_effect st acct n) = effect_links st \<and>
  action_records (issue_effect st acct n) = action_records st \<and>
  custody_records (issue_effect st acct n) = custody_records st \<and>
  case_records (issue_effect st acct n) = case_records st \<and>
  consumed_entitlements (issue_effect st acct n) = consumed_entitlements st \<and>
  authorities (issue_effect st acct n) = authorities st \<and>
  compositional_consumed_nonces (issue_effect st acct n) = compositional_consumed_nonces st \<and>
  compositional_bindings (issue_effect st acct n) = compositional_bindings st \<and>
  dependency_root (issue_effect st acct n) = dependency_root st \<and>
  dependency_epoch (issue_effect st acct n) = dependency_epoch st \<and>
  compositional_receipts (issue_effect st acct n) = compositional_receipts st \<and>
  frozen_targets (redeem_effect st acct n) = frozen_targets st \<and>
  restriction_flags (redeem_effect st acct n) = restriction_flags st \<and>
  custody_backing (redeem_effect st acct n) = custody_backing st \<and>
  freeze_heads (redeem_effect st acct n) = freeze_heads st \<and>
  restriction_heads (redeem_effect st acct n) = restriction_heads st \<and>
  effect_links (redeem_effect st acct n) = effect_links st \<and>
  action_records (redeem_effect st acct n) = action_records st \<and>
  custody_records (redeem_effect st acct n) = custody_records st \<and>
  case_records (redeem_effect st acct n) = case_records st \<and>
  consumed_entitlements (redeem_effect st acct n) = consumed_entitlements st \<and>
  authorities (redeem_effect st acct n) = authorities st \<and>
  compositional_consumed_nonces (redeem_effect st acct n) = compositional_consumed_nonces st \<and>
  compositional_bindings (redeem_effect st acct n) = compositional_bindings st \<and>
  dependency_root (redeem_effect st acct n) = dependency_root st \<and>
  dependency_epoch (redeem_effect st acct n) = dependency_epoch st \<and>
  compositional_receipts (redeem_effect st acct n) = compositional_receipts st"
 by (simp add: issue_effect_def redeem_effect_def)

section \<open>Balance sum and custody accounting\<close>

lemma sum_fun_upd_member:
  fixes f :: "'a \<Rightarrow> nat"
  assumes FIN: "finite A" and MEM: "x \<in> A"
  shows "(\<Sum>a\<in>A. (f(x := v)) a) + f x = (\<Sum>a\<in>A. f a) + v"
proof -
  have OLD: "(\<Sum>a\<in>A. f a) = f x + (\<Sum>a\<in>A - {x}. f a)"
    by (rule sum.remove[OF FIN MEM])
  have NEW: "(\<Sum>a\<in>A. (f(x := v)) a) = (f(x := v)) x + (\<Sum>a\<in>A - {x}. (f(x := v)) a)"
    by (rule sum.remove[OF FIN MEM])
  have FRAME: "(\<Sum>a\<in>A - {x}. (f(x := v)) a) = (\<Sum>a\<in>A - {x}. f a)"
    by (rule sum.cong) auto
  show ?thesis using OLD NEW FRAME by simp
qed

lemma issue_effect_preserves_accounting:
  assumes AC: "accounting_state_wf A C st"
  shows "accounting_state_wf (A \<union> {acct}) C (issue_effect st acct n)"
proof -
  let ?A = "A \<union> {acct}"
  let ?post = "issue_effect st acct n"
  have FIN_A: "finite A" using AC by (simp add: accounting_state_wf_def balance_wf_def)
  have FIN_C: "finite C" using AC by (simp add: accounting_state_wf_def case_scope_def)
  have EXP: "accounting_state_wf ?A C st"
    by (rule accounting_state_wf_expands_support[OF AC]) (use FIN_A FIN_C in auto)
  have BAL0: "balance_wf ?A st" and SCOPE0: "case_scope C st"
    and CONS0: "custody_consistent C st" and REF0: "custody_case_wf st"
    using EXP unfolding accounting_state_wf_def by blast+
  have FIN: "finite ?A" using FIN_A by simp
  have MEM: "acct \<in> ?A" by simp
  have SUM: "(\<Sum>a\<in>?A. ((physical_balances st)(acct := physical_balances st acct + n)) a) +
               physical_balances st acct =
             (\<Sum>a\<in>?A. physical_balances st a) + (physical_balances st acct + n)"
    by (rule sum_fun_upd_member[OF FIN MEM])
  have TOTAL: "(\<Sum>a\<in>?A. physical_balances st a) = compositional_total_supply st"
    using BAL0 by (simp add: balance_wf_def)
  have NEWSUM: "(\<Sum>a\<in>?A. ((physical_balances st)(acct := physical_balances st acct + n)) a) =
                compositional_total_supply st + n"
    using SUM TOTAL by arith
  have OUTSIDE: "\<forall>a. a \<notin> ?A \<longrightarrow> physical_balances ?post a = 0"
    using BAL0 by (auto simp: balance_wf_def issue_effect_def)
  have BAL: "balance_wf ?A ?post"
    using FIN OUTSIDE NEWSUM by (simp add: balance_wf_def issue_effect_def)
  have SCOPE: "case_scope C ?post" using SCOPE0 by (simp add: case_scope_def issue_effect_def)
  have REF_EQ: "custody_case_wf ?post = custody_case_wf st"
    by (simp add: custody_case_wf_def issue_effect_def open_case_def)
  have REF: "custody_case_wf ?post" using REF0 REF_EQ by simp
  have BOUND0: "\<forall>a. custody_backing st a \<le> physical_balances st a"
    using CONS0 unfolding custody_consistent_def by blast
  have BOUND: "\<forall>a. custody_backing ?post a \<le> physical_balances ?post a"
  proof (intro allI)
    fix a
    have AT: "custody_backing st a \<le> physical_balances st a" using BOUND0 by blast
    show "custody_backing ?post a \<le> physical_balances ?post a"
      using AT by (auto simp: issue_effect_def)
  qed
  have SUMS: "\<forall>a. custody_backing ?post a = active_custody_sum C ?post a"
    using CONS0 by (simp add: custody_consistent_def active_custody_sum_def issue_effect_def)
  have CONS: "custody_consistent C ?post"
    using FIN_C SUMS BOUND unfolding custody_consistent_def by blast
  show ?thesis using BAL SCOPE CONS REF unfolding accounting_state_wf_def by blast
qed

lemma redeem_effect_preserves_accounting:
  assumes AC: "accounting_state_wf A C st" and CAP: "n \<le> ordinary_available st acct"
  shows "accounting_state_wf (A \<union> {acct}) C (redeem_effect st acct n)"
proof -
  let ?A = "A \<union> {acct}"
  let ?post = "redeem_effect st acct n"
  have FIN_A: "finite A" using AC by (simp add: accounting_state_wf_def balance_wf_def)
  have FIN_C: "finite C" using AC by (simp add: accounting_state_wf_def case_scope_def)
  have EXP: "accounting_state_wf ?A C st"
    by (rule accounting_state_wf_expands_support[OF AC]) (use FIN_A FIN_C in auto)
  have BAL0: "balance_wf ?A st" and SCOPE0: "case_scope C st"
    and CONS0: "custody_consistent C st" and REF0: "custody_case_wf st"
    using EXP unfolding accounting_state_wf_def by blast+
  have FIN: "finite ?A" using FIN_A by simp
  have MEM: "acct \<in> ?A" by simp
  have BOUND0: "\<forall>a. custody_backing st a \<le> physical_balances st a"
    using CONS0 unfolding custody_consistent_def by blast
  have BACK: "custody_backing st acct \<le> physical_balances st acct" using BOUND0 by blast
  have AVAIL: "ordinary_available st acct \<le> physical_balances st acct - custody_backing st acct"
    by (rule ordinary_available_never_spends_custody_backing)
  have ROOM: "n \<le> physical_balances st acct - custody_backing st acct"
    using CAP AVAIL by (rule order_trans)
  have PAY: "n \<le> physical_balances st acct" using ROOM by arith
  have KEEP: "custody_backing st acct \<le> physical_balances st acct - n" using ROOM BACK by arith
  have SUM: "(\<Sum>a\<in>?A. ((physical_balances st)(acct := physical_balances st acct - n)) a) +
               physical_balances st acct =
             (\<Sum>a\<in>?A. physical_balances st a) + (physical_balances st acct - n)"
    by (rule sum_fun_upd_member[OF FIN MEM])
  have TOTAL: "(\<Sum>a\<in>?A. physical_balances st a) = compositional_total_supply st"
    using BAL0 by (simp add: balance_wf_def)
  have SPLIT: "(\<Sum>a\<in>?A. physical_balances st a) =
               physical_balances st acct + (\<Sum>a\<in>?A - {acct}. physical_balances st a)"
    by (rule sum.remove[OF FIN MEM])
  have NEWSUM: "(\<Sum>a\<in>?A. ((physical_balances st)(acct := physical_balances st acct - n)) a) =
                compositional_total_supply st - n"
    using SUM TOTAL SPLIT PAY by arith
  have OUTSIDE: "\<forall>a. a \<notin> ?A \<longrightarrow> physical_balances ?post a = 0"
    using BAL0 by (auto simp: balance_wf_def redeem_effect_def)
  have BAL: "balance_wf ?A ?post"
    using FIN OUTSIDE NEWSUM by (simp add: balance_wf_def redeem_effect_def)
  have SCOPE: "case_scope C ?post" using SCOPE0 by (simp add: case_scope_def redeem_effect_def)
  have REF_EQ: "custody_case_wf ?post = custody_case_wf st"
    by (simp add: custody_case_wf_def redeem_effect_def open_case_def)
  have REF: "custody_case_wf ?post" using REF0 REF_EQ by simp
  have BOUND: "\<forall>a. custody_backing ?post a \<le> physical_balances ?post a"
  proof (intro allI)
    fix a
    have AT: "custody_backing st a \<le> physical_balances st a" using BOUND0 by blast
    show "custody_backing ?post a \<le> physical_balances ?post a"
      using AT KEEP by (simp add: redeem_effect_def)
  qed
  have SUMS: "\<forall>a. custody_backing ?post a = active_custody_sum C ?post a"
    using CONS0 by (simp add: custody_consistent_def active_custody_sum_def redeem_effect_def)
  have CONS: "custody_consistent C ?post"
    using FIN_C SUMS BOUND unfolding custody_consistent_def by blast
  show ?thesis using BAL SCOPE CONS REF unfolding accounting_state_wf_def by blast
qed

section \<open>\<^verbatim>\<open>state_wf\<close> preservation\<close>

theorem issue_effect_preserves_state_wf:
  assumes WF: "state_wf A C st"
  shows "state_wf (A \<union> {acct}) C (issue_effect st acct n)"
  using WF issue_effect_preserves_accounting[of A C st acct n]
    issue_effect_preserves_structure[of st acct n]
  unfolding state_wf_def by blast

theorem redeem_effect_preserves_state_wf:
  assumes WF: "state_wf A C st" and CAP: "n \<le> ordinary_available st acct"
  shows "state_wf (A \<union> {acct}) C (redeem_effect st acct n)"
  using WF CAP redeem_effect_preserves_accounting[of A C st n acct]
    redeem_effect_preserves_structure[of st acct n]
  unfolding state_wf_def by blast

theorem holding_effect_keeps_balances_equal_to_supply:
  assumes WF: "state_wf A C st"
  shows "(\<Sum>a\<in>A \<union> {acct}. physical_balances (issue_effect st acct n) a) =
           compositional_total_supply (issue_effect st acct n)"
    and "n \<le> ordinary_available st acct \<Longrightarrow>
         (\<Sum>a\<in>A \<union> {acct}. physical_balances (redeem_effect st acct n) a) =
           compositional_total_supply (redeem_effect st acct n)"
  using issue_effect_preserves_state_wf[OF WF, of acct n]
    redeem_effect_preserves_state_wf[OF WF, of n acct]
  by (simp_all add: state_wf_def accounting_state_wf_def balance_wf_def)

section \<open>A redemption within capacity cannot spend custody backing or frozen tokens\<close>

theorem redeem_within_capacity_keeps_frozen_floor:
  assumes CAP: "n \<le> ordinary_available st acct"
      and BACK: "custody_backing st acct \<le> physical_balances st acct"
  shows "own_frozen_floor (redeem_effect st acct n) acct = own_frozen_floor st acct"
proof -
  let ?b = "physical_balances st acct"
  let ?k = "custody_backing st acct"
  let ?t = "frozen_targets st acct"
  have N: "n \<le> ?b - (?k + min ?t (?b - ?k))"
    using CAP by (simp add: ordinary_available_def required_floor_def own_frozen_floor_def own_physical_def)
  have FLOOR: "min ?t ((?b - n) - ?k) = min ?t (?b - ?k)" using N BACK by arith
  show ?thesis using FLOOR by (simp add: own_frozen_floor_def own_physical_def redeem_effect_def)
qed

section \<open>The holding registers are a frame of \<^verbatim>\<open>state_wf\<close>\<close>

lemma chain_holding_register_frame [simp]:
 "live_freeze_chain (st\<lparr>holding_consumed_nonces := n, holding_receipt_hashes := h\<rparr>) a c xs =
  live_freeze_chain st a c xs"
 by (induction xs) (simp_all add: record_at_def link_at_def)

theorem holding_register_update_preserves_state_wf:
 "state_wf A C (st\<lparr>holding_consumed_nonces := n, holding_receipt_hashes := h\<rparr>) = state_wf A C st"
proof -
 have AC: "accounting_state_wf A C (st\<lparr>holding_consumed_nonces := n, holding_receipt_hashes := h\<rparr>) =
           accounting_state_wf A C st"
   by (simp add: accounting_state_wf_def balance_wf_def case_scope_def custody_consistent_def
       active_custody_sum_def custody_case_wf_def open_case_def)
 have REG: "regulatory_structure_wf (st\<lparr>holding_consumed_nonces := n, holding_receipt_hashes := h\<rparr>) =
            regulatory_structure_wf st"
   unfolding structure_defs
   by (simp only: chain_holding_register_frame; simp add: record_at_def link_at_def open_case_def cong: option.case_cong trust_case_phase.case_cong trust_case_family.case_cong legal_action_kind.case_cong)
 show ?thesis using AC REG by (simp add: state_wf_def)
qed

lemma chain_issuer_authority_frame [simp]:
 "live_freeze_chain (rotate_issuer_authority st ref account active) a c xs = live_freeze_chain st a c xs"
 by (induction xs) (simp_all add: rotate_issuer_authority_def record_at_def link_at_def)

theorem issuer_authority_rotation_preserves_state_wf:
 "state_wf A C (rotate_issuer_authority st ref account active) = state_wf A C st"
proof -
 have AC: "accounting_state_wf A C (rotate_issuer_authority st ref account active) =
           accounting_state_wf A C st"
   by (simp add: accounting_state_wf_def balance_wf_def case_scope_def custody_consistent_def
       active_custody_sum_def custody_case_wf_def open_case_def rotate_issuer_authority_def)
 have REG: "regulatory_structure_wf (rotate_issuer_authority st ref account active) =
            regulatory_structure_wf st"
   unfolding structure_defs
   by (simp only: chain_issuer_authority_frame; simp add: rotate_issuer_authority_def record_at_def link_at_def open_case_def cong: option.case_cong trust_case_phase.case_cong trust_case_family.case_cong legal_action_kind.case_cong)
 show ?thesis using AC REG by (simp add: state_wf_def)
qed

section \<open>The whole balance of an account without custody backing can move\<close>

lemma chain_balance_frame [simp]:
 "live_freeze_chain (st\<lparr>physical_balances := b\<rparr>) a c xs = live_freeze_chain st a c xs"
 by (induction xs) (simp_all add: record_at_def link_at_def)

theorem balance_update_preserves_structure:
 "regulatory_structure_wf (st\<lparr>physical_balances := b\<rparr>) = regulatory_structure_wf st"
 unfolding structure_defs
 by (simp only: chain_balance_frame; simp add: record_at_def link_at_def open_case_def cong: option.case_cong trust_case_phase.case_cong trust_case_family.case_cong legal_action_kind.case_cong)

lemma covered_move_preserves_accounting:
  assumes AC: "accounting_state_wf S D st"
      and ROOM: "custody_backing st h + n \<le> physical_balances st h"
      and NE: "h \<noteq> d" and MEM: "h \<in> S"
  shows "accounting_state_wf (S \<union> {d}) D
           (st\<lparr>physical_balances := move_balance (physical_balances st) h d n\<rparr>)"
proof -
  let ?S = "S \<union> {d}"
  let ?post = "st\<lparr>physical_balances := move_balance (physical_balances st) h d n\<rparr>"
  have FIN_S: "finite S" using AC by (simp add: accounting_state_wf_def balance_wf_def)
  have FIN_D: "finite D" using AC by (simp add: accounting_state_wf_def case_scope_def)
  have EXP: "accounting_state_wf ?S D st"
    by (rule accounting_state_wf_expands_support[OF AC]) (use FIN_S FIN_D in auto)
  have BAL0: "balance_wf ?S st" and SCOPE0: "case_scope D st"
    and CONS0: "custody_consistent D st" and REF0: "custody_case_wf st"
    using EXP unfolding accounting_state_wf_def by blast+
  have PAY: "n \<le> physical_balances st h" using ROOM by arith
  have IN_H: "h \<in> ?S" using MEM by simp
  have IN_D: "d \<in> ?S" by simp
  have BAL: "balance_wf ?S ?post"
    by (rule move_balance_preserves_balance_wf[OF BAL0 IN_H IN_D PAY])
  have SCOPE: "case_scope D ?post" using SCOPE0 by (simp add: case_scope_def)
  have REF_EQ: "custody_case_wf ?post = custody_case_wf st"
    by (simp add: custody_case_wf_def open_case_def)
  have REF: "custody_case_wf ?post" using REF0 REF_EQ by simp
  have BOUND0: "\<forall>a. custody_backing st a \<le> physical_balances st a"
    using CONS0 unfolding custody_consistent_def by blast
  have BOUND: "\<forall>a. custody_backing ?post a \<le> physical_balances ?post a"
  proof (intro allI)
    fix a
    have AT: "custody_backing st a \<le> physical_balances st a" using BOUND0 by blast
    show "custody_backing ?post a \<le> physical_balances ?post a"
      using AT ROOM NE by (cases "a = h"; cases "a = d"; auto simp: move_balance_def)
  qed
  have SUMS: "\<forall>a. custody_backing ?post a = active_custody_sum D ?post a"
    using CONS0 by (simp add: custody_consistent_def active_custody_sum_def)
  have CONS: "custody_consistent D ?post"
    using FIN_D SUMS BOUND unfolding custody_consistent_def by blast
  show ?thesis using BAL SCOPE CONS REF unfolding accounting_state_wf_def by blast
qed

theorem rekey_effect_preserves_state_wf:
  assumes WF: "state_wf A C st" and CLEAR: "custody_backing st acct = 0" and NE: "acct \<noteq> other"
  shows "state_wf (A \<union> {acct, other}) C (rekey_effect st acct other)"
proof -
  have AC: "accounting_state_wf A C st" and REG: "regulatory_structure_wf st"
    using WF unfolding state_wf_def by blast+
  have FIN_A: "finite A" using AC by (simp add: accounting_state_wf_def balance_wf_def)
  have FIN_C: "finite C" using AC by (simp add: accounting_state_wf_def case_scope_def)
  have EXP: "accounting_state_wf (A \<union> {acct}) C st"
    by (rule accounting_state_wf_expands_support[OF AC]) (use FIN_A FIN_C in auto)
  have ROOM: "custody_backing st acct + physical_balances st acct \<le> physical_balances st acct"
    using CLEAR by simp
  have MEM: "acct \<in> A \<union> {acct}" by simp
  have MOVED: "accounting_state_wf ((A \<union> {acct}) \<union> {other}) C
      (st\<lparr>physical_balances :=
         move_balance (physical_balances st) acct other (physical_balances st acct)\<rparr>)"
    by (rule covered_move_preserves_accounting[OF EXP ROOM NE MEM])
  have SETS: "(A \<union> {acct}) \<union> {other} = A \<union> {acct, other}" by auto
  have AC_POST: "accounting_state_wf (A \<union> {acct, other}) C (rekey_effect st acct other)"
    using MOVED SETS by (simp add: rekey_effect_def)
  have REG_POST: "regulatory_structure_wf (rekey_effect st acct other)"
    using REG by (simp add: rekey_effect_def balance_update_preserves_structure)
  show ?thesis using AC_POST REG_POST unfolding state_wf_def by blast
qed

section \<open>An admitted holding operation preserves \<^verbatim>\<open>state_wf\<close>\<close>

theorem holding_preserves_state_wf:
  assumes WF: "state_wf A C st" and AD: "holding_admitted endpoint answers st sender time command"
  shows "state_wf (A \<union> holding_support command) C (holding_success_state st command witness)"
proof -
  let ?acct = "holding_account command"
  let ?n = "holding_amount command"
  have EFFECT: "state_wf (A \<union> holding_support command) C (holding_balance_effect st command)"
  proof (cases "holding_operation command")
    case TRUST_ISSUE
    show ?thesis using issue_effect_preserves_state_wf[OF WF, of ?acct ?n] TRUST_ISSUE
      by (simp add: holding_balance_effect_def holding_support_def)
  next
    case TRUST_REDEEM
    have CAP: "?n \<le> ordinary_available st ?acct"
      by (rule redeem_stops_at_the_ordinary_capacity[OF AD TRUST_REDEEM])
    show ?thesis using redeem_effect_preserves_state_wf[OF WF CAP] TRUST_REDEEM
      by (simp add: holding_balance_effect_def holding_support_def)
  next
    case TRUST_REKEY
    have CLEAR: "custody_backing st ?acct = 0"
      and NE: "?acct \<noteq> holding_counterparty command"
      using rekey_requires_a_clear_account[OF AD TRUST_REKEY] by auto
    show ?thesis
      using rekey_effect_preserves_state_wf[OF WF CLEAR NE] TRUST_REKEY
      by (simp add: holding_balance_effect_def holding_support_def)
  qed
  show ?thesis using EFFECT
    by (simp add: holding_success_state_def holding_register_update_preserves_state_wf)
qed

theorem holding_keeps_balances_equal_to_total_supply:
  assumes WF: "state_wf A C st" and AD: "holding_admitted endpoint answers st sender time command"
  shows "(\<Sum>a\<in>A \<union> holding_support command.
            physical_balances (holding_success_state st command witness) a) =
         compositional_total_supply (holding_success_state st command witness)"
  using holding_preserves_state_wf[OF WF AD, of witness]
  by (simp add: state_wf_def accounting_state_wf_def balance_wf_def)

theorem holding_preserves_custody_consistency:
  assumes WF: "state_wf A C st" and AD: "holding_admitted endpoint answers st sender time command"
  shows "custody_consistent C (holding_success_state st command witness)"
  using holding_preserves_state_wf[OF WF AD, of witness]
  by (simp add: state_wf_def accounting_state_wf_def)

theorem redeem_keeps_custody_backing_and_frozen_floor:
  assumes WF: "state_wf A C st" and AD: "holding_admitted endpoint answers st sender time command"
      and KIND: "holding_operation command = TRUST_REDEEM"
  shows "custody_backing (holding_success_state st command witness) = custody_backing st \<and>
         own_frozen_floor (holding_success_state st command witness) (holding_account command) =
           own_frozen_floor st (holding_account command)"
proof -
  let ?acct = "holding_account command"
  let ?n = "holding_amount command"
  have CAP: "?n \<le> ordinary_available st ?acct"
    by (rule redeem_stops_at_the_ordinary_capacity[OF AD KIND])
  have BACK: "custody_backing st ?acct \<le> physical_balances st ?acct"
    using WF by (auto simp: state_wf_def accounting_state_wf_def custody_consistent_def)
  have FLOOR: "own_frozen_floor (redeem_effect st ?acct ?n) ?acct = own_frozen_floor st ?acct"
    by (rule redeem_within_capacity_keeps_frozen_floor[OF CAP BACK])
  have SAME: "own_frozen_floor (holding_success_state st command witness) ?acct =
              own_frozen_floor (redeem_effect st ?acct ?n) ?acct"
    using KIND
    by (simp add: own_frozen_floor_def own_physical_def holding_success_state_def
        holding_balance_effect_def)
  show ?thesis using FLOOR SAME holding_success_regulatory_frame[of st command witness] by simp
qed


section \<open>Balances are bounded by the total supply\<close>

theorem balances_bounded_by_supply:
  assumes "balance_wf accounts st"
  shows "physical_balances st account \<le> compositional_total_supply st"
proof (cases "account \<in> accounts")
  case True
  have FIN: "finite accounts" using assms by (simp add: balance_wf_def)
  have "physical_balances st account \<le> (\<Sum>a\<in>accounts. physical_balances st a)"
    by (rule member_le_sum[OF True _ FIN]) simp
  then show ?thesis using assms by (simp add: balance_wf_def)
next
  case False
  then have "physical_balances st account = 0" using assms by (simp add: balance_wf_def)
  then show ?thesis by simp
qed

theorem well_formed_balances_are_within_uint256_when_the_supply_is:
  assumes WF: "state_wf A C st"
      and BOUND: "compositional_total_supply st \<le> uint256_limit"
  shows "physical_balances st account \<le> uint256_limit"
proof -
  have "balance_wf A st" using WF by (simp add: state_wf_def accounting_state_wf_def)
  then have "physical_balances st account \<le> compositional_total_supply st"
    by (rule balances_bounded_by_supply)
  then show ?thesis using BOUND by simp
qed

section \<open>The custodian role and the custody backing\<close>

text \<open>The custodian of an active record with a positive amount has custody backing, so
  for such a record the state rule "no custody backing" already refuses a REKEY of the
  custodian.  In a well-formed state every active record has a positive amount.  The role
  rule is stated on its own and does not rest on this overlap.\<close>

theorem active_custodian_of_a_positive_amount_has_custody_backing:
  assumes CONS: "custody_consistent cases st" and SCOPE: "case_scope cases st"
      and REC: "custody_records st case_id = Some custody"
      and ACTIVE: "custody_active custody" and WHO: "custody_custodian custody = account"
      and POS: "0 < custody_amount custody"
  shows "0 < custody_backing st account"
proof -
  have FIN: "finite cases" using CONS unfolding custody_consistent_def by blast
  have MEM: "case_id \<in> cases"
  proof (rule ccontr)
    assume "case_id \<notin> cases"
    then have "custody_records st case_id = None" using SCOPE unfolding case_scope_def by blast
    then show False using REC by simp
  qed
  let ?term = "\<lambda>c. case custody_records st c of
                      Some r \<Rightarrow> if custody_active r \<and> custody_custodian r = account
                                then custody_amount r else 0
                    | None \<Rightarrow> 0"
  have AT: "?term case_id = custody_amount custody" using REC ACTIVE WHO by simp
  have LE: "?term case_id \<le> (\<Sum>c\<in>cases. ?term c)"
    by (rule member_le_sum[OF MEM _ FIN]) simp
  have BACK: "custody_backing st account = (\<Sum>c\<in>cases. ?term c)"
    using CONS unfolding custody_consistent_def active_custody_sum_def by blast
  show ?thesis using AT LE BACK POS by simp
qed

theorem active_custodian_has_custody_backing_in_a_well_formed_state:
  assumes WF: "state_wf A C st" and ROLE: "active_custodian st account"
  shows "0 < custody_backing st account"
proof -
  obtain case_id custody where REC: "custody_records st case_id = Some custody"
    and ACTIVE: "custody_active custody" and WHO: "custody_custodian custody = account"
    using ROLE unfolding active_custodian_def by blast
  have CONS: "custody_consistent C st" and SCOPE: "case_scope C st" and CU: "custody_case_wf st"
    using WF by (simp_all add: state_wf_def accounting_state_wf_def)
  have POS: "0 < custody_amount custody"
    using CU REC ACTIVE unfolding custody_case_wf_def by fastforce
  show ?thesis
    by (rule active_custodian_of_a_positive_amount_has_custody_backing[OF CONS SCOPE REC ACTIVE WHO POS])
qed

text \<open>
  In a well-formed state the wallet conditions of a REKEY overlap in pairs: a
  wallet has a live FREEZE head exactly when it has a frozen target, a live
  RESTRICT head exactly when it has the restriction flag, and custody backing
  exactly when it is the custodian of an active custody record.  The rules
  state all six because they are separate facts of the endpoint state; three
  of them decide the others only where the invariant holds.
\<close>

theorem rekey_wallet_conditions_overlap_in_a_well_formed_state:
  assumes WF: "state_wf A C st"
  shows "head_action (freeze_heads st account) = None \<longleftrightarrow> frozen_targets st account = 0"
    and "head_action (restriction_heads st account) = None \<longleftrightarrow> \<not> restriction_flags st account"
    and "custody_backing st account = 0 \<longleftrightarrow> \<not> active_custodian st account"
proof -
  have REG: "regulatory_structure_wf st" using WF by (simp add: state_wf_def)
  have FREEZE: "freeze_structure_wf st" and RESTRICT: "restriction_structure_wf st"
    using REG by (simp_all add: regulatory_structure_wf_def)
  note FREEZE_AT = FREEZE[unfolded freeze_structure_wf_def, rule_format, of account]
  note RESTRICT_AT = RESTRICT[unfolded restriction_structure_wf_def, rule_format, of account]
  show "head_action (freeze_heads st account) = None \<longleftrightarrow> frozen_targets st account = 0"
  proof (cases "head_action (freeze_heads st account)")
    case None
    then show ?thesis using FREEZE_AT by simp
  next
    case (Some i)
    have HEAD: "abstract_prior_amount (record_at st i) < abstract_amount (record_at st i) \<and>
                frozen_targets st account = abstract_amount (record_at st i)"
      using FREEZE_AT Some by auto
    then have "frozen_targets st account \<noteq> 0" by simp
    then show ?thesis using Some by simp
  qed
  show "head_action (restriction_heads st account) = None \<longleftrightarrow> \<not> restriction_flags st account"
  proof (cases "head_action (restriction_heads st account)")
    case None
    then show ?thesis using RESTRICT_AT by simp
  next
    case (Some i)
    have "restriction_flags st account" using RESTRICT_AT Some by simp
    then show ?thesis using Some by simp
  qed
  show "custody_backing st account = 0 \<longleftrightarrow> \<not> active_custodian st account"
  proof
    assume ZERO: "custody_backing st account = 0"
    show "\<not> active_custodian st account"
      using active_custodian_has_custody_backing_in_a_well_formed_state[OF WF, of account] ZERO
      by auto
  next
    assume NOROLE: "\<not> active_custodian st account"
    have CONS: "custody_consistent C st" using WF by (simp add: state_wf_def accounting_state_wf_def)
    have EACH: "\<And>c. (case custody_records st c of
          Some r \<Rightarrow> if custody_active r \<and> custody_custodian r = account then custody_amount r else 0
        | None \<Rightarrow> 0) = 0"
      using NOROLE by (auto simp: active_custodian_def split: option.splits)
    have "custody_backing st account = active_custody_sum C st account"
      using CONS unfolding custody_consistent_def by blast
    also have "\<dots> = 0" unfolding active_custody_sum_def using EACH by simp
    finally show "custody_backing st account = 0" .
  qed
qed

section \<open>Lifting the effects on a wallet before a replacement\<close>

text \<open>
  The steps that precede a REKEY of a wallet a regulatory effect holds.  In a
  state with a well-formed regulatory structure the live FREEZE head of a
  wallet can always be lifted: the UNFREEZE that names it is admissible by the
  endpoint rules.  Lifting it exposes its parent as the head and restores the
  target the parent set, and when it had no parent the wallet has no head and
  a zero frozen target.  The live RESTRICT head of a wallet can be lifted in
  the same way.  A wallet with no live head that is not the custodian of an
  active custody record meets every state rule of a REKEY about the wallet.
  These statements are about single steps; they do not compose the steps of a
  wallet with several heads into one run.
\<close>

theorem live_freeze_head_can_be_lifted:
  assumes WF: "regulatory_structure_wf st"
      and HEAD: "head_action (freeze_heads st account) = Some action_id"
      and KIND: "reversal_kind cmd = TRUST_UNFREEZE"
      and ORIGINAL: "reversal_original_action_id cmd = action_id"
      and ID: "reversal_id cmd \<noteq> 0"
      and PROVENANCE: "reversal_provenance_commitment cmd \<noteq> 0"
      and DEST: "reversal_destination cmd = 0"
  shows "reversal_admissible st cmd"
proof -
  have F: "freeze_structure_wf st" using WF unfolding regulatory_structure_wf_def by blast
  note FA = F[unfolded freeze_structure_wf_def, rule_format, of account]
  have FACTS: "action_records st action_id \<noteq> None \<and> effect_links st action_id \<noteq> None \<and>
      abstract_action (record_at st action_id) = Legal_Freeze \<and>
      abstract_lifecycle (record_at st action_id) = Record_Applied \<and>
      abstract_subject (record_at st action_id) = account \<and>
      frozen_targets st account = abstract_amount (record_at st action_id) \<and>
      open_case st (abstract_case (record_at st action_id))"
    using FA HEAD by auto
  obtain r where REC: "action_records st action_id = Some r" using FACTS by auto
  have R: "record_at st action_id = r" using REC by (simp add: record_at_def)
  show ?thesis
    using REC R FACTS HEAD KIND ORIGINAL ID PROVENANCE DEST
    by (auto simp: reversal_admissible_def reversal_original_def reversal_pairs_def
        reversal_current_effect_def reversal_destination_rule_def Let_def
        open_case_def terminal_case_def)
qed

theorem lifting_a_freeze_head_exposes_its_parent:
  assumes WF: "regulatory_structure_wf st"
      and HEAD: "head_action (freeze_heads st account) = Some action_id"
      and KIND: "reversal_kind cmd = TRUST_UNFREEZE"
      and ORIGINAL: "reversal_original_action_id cmd = action_id"
  shows "head_action (freeze_heads (reversal_success_state st cmd w) account) =
           link_parent st action_id"
    and "frozen_targets (reversal_success_state st cmd w) account =
           abstract_prior_amount (record_at st action_id)"
    and "link_parent st action_id = None \<Longrightarrow>
           frozen_targets (reversal_success_state st cmd w) account = 0"
    and "physical_balances (reversal_success_state st cmd w) = physical_balances st \<and>
         restriction_flags (reversal_success_state st cmd w) = restriction_flags st \<and>
         restriction_heads (reversal_success_state st cmd w) = restriction_heads st \<and>
         custody_backing (reversal_success_state st cmd w) = custody_backing st \<and>
         custody_records (reversal_success_state st cmd w) = custody_records st"
    and "other \<noteq> account \<Longrightarrow>
           freeze_heads (reversal_success_state st cmd w) other = freeze_heads st other \<and>
           frozen_targets (reversal_success_state st cmd w) other = frozen_targets st other"
proof -
  have F: "freeze_structure_wf st" using WF unfolding regulatory_structure_wf_def by blast
  note FA = F[unfolded freeze_structure_wf_def, rule_format, of account]
  have FACTS: "action_records st action_id \<noteq> None \<and>
      abstract_subject (record_at st action_id) = account"
    using FA HEAD by auto
  obtain r where REC0: "action_records st action_id = Some r" using FACTS by auto
  have R: "record_at st action_id = r" using REC0 by (simp add: record_at_def)
  have SUBJECT: "abstract_subject r = account" using FACTS R by simp
  have REC: "action_records st (reversal_original_action_id cmd) = Some r"
    using REC0 ORIGINAL by simp
  note VIEW = unfreeze_state_view[OF REC KIND, of w]
  show "head_action (freeze_heads (reversal_success_state st cmd w) account) =
          link_parent st action_id"
    using SUBJECT ORIGINAL by (simp add: VIEW popped_head_def)
  show TARGET: "frozen_targets (reversal_success_state st cmd w) account =
          abstract_prior_amount (record_at st action_id)"
    using SUBJECT R by (simp add: VIEW)
  show "link_parent st action_id = None \<Longrightarrow>
          frozen_targets (reversal_success_state st cmd w) account = 0"
  proof -
    assume ROOT: "link_parent st action_id = None"
    have HD: "head_action (freeze_heads st (abstract_subject r)) = Some action_id"
      using HEAD SUBJECT by simp
    obtain xs where PARENT: "link_parent st action_id = (case xs of [] \<Rightarrow> None | j # _ \<Rightarrow> Some j)"
      and PRIOR: "abstract_prior_amount r =
        (case xs of [] \<Rightarrow> 0 | j # _ \<Rightarrow> abstract_amount (record_at st j))"
      using unfreeze_pop_context[OF WF REC0 HD] by blast
    have "xs = []" using PARENT ROOT by (cases xs) simp_all
    then have "abstract_prior_amount r = 0" using PRIOR by simp
    then show ?thesis using TARGET R by simp
  qed
  show "physical_balances (reversal_success_state st cmd w) = physical_balances st \<and>
        restriction_flags (reversal_success_state st cmd w) = restriction_flags st \<and>
        restriction_heads (reversal_success_state st cmd w) = restriction_heads st \<and>
        custody_backing (reversal_success_state st cmd w) = custody_backing st \<and>
        custody_records (reversal_success_state st cmd w) = custody_records st"
    by (simp add: VIEW)
  show "other \<noteq> account \<Longrightarrow>
          freeze_heads (reversal_success_state st cmd w) other = freeze_heads st other \<and>
          frozen_targets (reversal_success_state st cmd w) other = frozen_targets st other"
    using SUBJECT by (simp add: VIEW)
qed

theorem live_restriction_head_can_be_lifted:
  assumes WF: "regulatory_structure_wf st"
      and HEAD: "head_action (restriction_heads st account) = Some action_id"
      and KIND: "reversal_kind cmd = TRUST_UNRESTRICT"
      and ORIGINAL: "reversal_original_action_id cmd = action_id"
      and ID: "reversal_id cmd \<noteq> 0"
      and PROVENANCE: "reversal_provenance_commitment cmd \<noteq> 0"
      and DEST: "reversal_destination cmd = 0"
  shows "reversal_admissible st cmd"
proof -
  have F: "restriction_structure_wf st" using WF unfolding regulatory_structure_wf_def by blast
  note FA = F[unfolded restriction_structure_wf_def, rule_format, of account]
  have FACTS: "restriction_flags st account \<and> action_records st action_id \<noteq> None \<and>
      effect_links st action_id \<noteq> None \<and>
      abstract_action (record_at st action_id) = Legal_Restrict \<and>
      abstract_lifecycle (record_at st action_id) = Record_Applied \<and>
      abstract_subject (record_at st action_id) = account \<and>
      open_case st (abstract_case (record_at st action_id))"
    using FA HEAD by auto
  obtain r where REC: "action_records st action_id = Some r" using FACTS by auto
  have R: "record_at st action_id = r" using REC by (simp add: record_at_def)
  show ?thesis
    using REC R FACTS HEAD KIND ORIGINAL ID PROVENANCE DEST
    by (auto simp: reversal_admissible_def reversal_original_def reversal_pairs_def
        reversal_current_effect_def reversal_destination_rule_def Let_def
        open_case_def terminal_case_def)
qed

theorem wallet_without_live_heads_meets_the_wallet_rules_of_a_replacement:
  assumes WF: "state_wf A C st"
      and FREEZE: "head_action (freeze_heads st account) = None"
      and RESTRICT: "head_action (restriction_heads st account) = None"
      and ROLE: "\<not> active_custodian st account"
  shows "\<not> restriction_flags st account \<and> frozen_targets st account = 0 \<and>
         custody_backing st account = 0"
  using rekey_wallet_conditions_overlap_in_a_well_formed_state[OF WF, of account]
    FREEZE RESTRICT ROLE
  by simp

text \<open>After a REKEY in a well-formed state the new wallet carries no restriction flag and
  no live RESTRICT head, so a RESTRICT of the new wallet is never held back by a head the
  new wallet already carries.\<close>

theorem new_wallet_carries_no_restriction_after_a_replacement:
  assumes WF: "state_wf A C st"
      and AD: "holding_admitted endpoint answers st sender time rekey"
      and KIND: "holding_operation rekey = TRUST_REKEY"
  shows "\<not> restriction_flags (holding_success_state st rekey witness) (holding_counterparty rekey) \<and>
         head_action (restriction_heads (holding_success_state st rekey witness)
           (holding_counterparty rekey)) = None"
proof -
  have CLEAR: "\<not> restriction_flags st (holding_counterparty rekey)"
    using rekey_requires_a_clear_account[OF AD KIND] by simp
  have HEAD: "head_action (restriction_heads st (holding_counterparty rekey)) = None"
    using rekey_wallet_conditions_overlap_in_a_well_formed_state(2)[OF WF,
        of "holding_counterparty rekey"] CLEAR
    by simp
  show ?thesis
    using CLEAR HEAD holding_success_regulatory_frame[of st rekey witness] by simp
qed

section \<open>Replacing a wallet that a regulatory effect holds, as one run\<close>

text \<open>
  A lifting run is a list of UNFREEZE and UNRESTRICT requests with their
  receipts that one account sends at one time.  Each request names the FREEZE
  or RESTRICT head of the wallet that is live when the request is submitted
  and meets the conditions of its own preparation there: a nonzero identifier
  and provenance commitment, a zero destination, a fresh identifier and nonce,
  the registered authority, the current dependency root, the validity window,
  and a matching receipt.  The run has any length, so it covers a wallet with
  any number of FREEZE heads and with a restriction beside them.
\<close>

fun lifted_state ::
  "trust_compositional_state \<Rightarrow> (trust_reversal_command \<times> trust_reversal_witness) list \<Rightarrow>
   trust_compositional_state"
where
  "lifted_state st [] = st"
| "lifted_state st (step # rest) =
     lifted_state (reversal_success_state st (fst step) (snd step)) rest"

fun lifting_run ::
  "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow>
   (trust_reversal_command \<times> trust_reversal_witness) list \<Rightarrow> bool"
where
  "lifting_run st account sender time [] = True"
| "lifting_run st account sender time (step # rest) =
     (((reversal_kind (fst step) = TRUST_UNFREEZE \<and>
          head_action (freeze_heads st account) = Some (reversal_original_action_id (fst step))) \<or>
       (reversal_kind (fst step) = TRUST_UNRESTRICT \<and>
          head_action (restriction_heads st account) =
            Some (reversal_original_action_id (fst step)))) \<and>
      reversal_id (fst step) \<noteq> 0 \<and> reversal_provenance_commitment (fst step) \<noteq> 0 \<and>
      reversal_destination (fst step) = 0 \<and>
      reversal_fresh st (fst step) \<and> reversal_authorized st sender (fst step) \<and>
      reversal_current_dependency st (fst step) \<and> reversal_in_window time (fst step) \<and>
      receipt_matches_reversal (fst step)
        (record_at st (reversal_original_action_id (fst step))) (snd step) \<and>
      lifting_run (reversal_success_state st (fst step) (snd step)) account sender time rest)"

fun admitted_in_turn ::
  "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow>
   (trust_reversal_command \<times> trust_reversal_witness) list \<Rightarrow> bool"
where
  "admitted_in_turn st sender time [] = True"
| "admitted_in_turn st sender time (step # rest) =
     (reversal_admitted st sender time (fst step) (snd step) \<and>
      admitted_in_turn (reversal_success_state st (fst step) (snd step)) sender time rest)"

text \<open>Every request of a lifting run is admitted in its turn, and the state stays
  well-formed over the same accounts and cases.\<close>

theorem lifting_run_is_admitted_in_turn:
  assumes WF: "state_wf A C st"
      and RUN: "lifting_run st account sender time steps"
  shows "admitted_in_turn st sender time steps \<and> state_wf A C (lifted_state st steps)"
  using WF RUN
proof (induction steps arbitrary: st)
  case Nil
  then show ?case by simp
next
  case (Cons step rest)
  let ?cmd = "fst step"
  let ?w = "snd step"
  have WF0: "state_wf A C st" by (rule Cons.prems(1))
  have REG: "regulatory_structure_wf st" using WF0 by (simp add: state_wf_def)
  have HEADS: "(reversal_kind ?cmd = TRUST_UNFREEZE \<and>
        head_action (freeze_heads st account) = Some (reversal_original_action_id ?cmd)) \<or>
      (reversal_kind ?cmd = TRUST_UNRESTRICT \<and>
        head_action (restriction_heads st account) = Some (reversal_original_action_id ?cmd))"
    using Cons.prems(2) by simp
  have ID: "reversal_id ?cmd \<noteq> 0" using Cons.prems(2) by simp
  have PROVENANCE: "reversal_provenance_commitment ?cmd \<noteq> 0" using Cons.prems(2) by simp
  have DEST: "reversal_destination ?cmd = 0" using Cons.prems(2) by simp
  have PREPARED: "reversal_fresh st ?cmd \<and> reversal_authorized st sender ?cmd \<and>
      reversal_current_dependency st ?cmd \<and> reversal_in_window time ?cmd"
    using Cons.prems(2) by simp
  have RECEIPT: "receipt_matches_reversal ?cmd
      (record_at st (reversal_original_action_id ?cmd)) ?w"
    using Cons.prems(2) by simp
  have REST: "lifting_run (reversal_success_state st ?cmd ?w) account sender time rest"
    using Cons.prems(2) by simp
  have ADMISSIBLE: "reversal_admissible st ?cmd"
    using HEADS
  proof
    assume F: "reversal_kind ?cmd = TRUST_UNFREEZE \<and>
        head_action (freeze_heads st account) = Some (reversal_original_action_id ?cmd)"
    show ?thesis
      by (rule live_freeze_head_can_be_lifted[OF REG conjunct2[OF F] conjunct1[OF F] refl
          ID PROVENANCE DEST])
  next
    assume R: "reversal_kind ?cmd = TRUST_UNRESTRICT \<and>
        head_action (restriction_heads st account) = Some (reversal_original_action_id ?cmd)"
    show ?thesis
      by (rule live_restriction_head_can_be_lifted[OF REG conjunct2[OF R] conjunct1[OF R] refl
          ID PROVENANCE DEST])
  qed
  have REC: "reversal_original st ?cmd = Some (record_at st (reversal_original_action_id ?cmd))"
    using ADMISSIBLE
    by (auto simp: reversal_admissible_def reversal_original_def record_at_def
        split: option.splits)
  have AD: "reversal_admitted st sender time ?cmd ?w"
    using ADMISSIBLE PREPARED RECEIPT REC by (simp add: reversal_admitted_def)
  have WF1: "state_wf A C (reversal_success_state st ?cmd ?w)"
    using HEADS
  proof
    assume F: "reversal_kind ?cmd = TRUST_UNFREEZE \<and>
        head_action (freeze_heads st account) = Some (reversal_original_action_id ?cmd)"
    show ?thesis by (rule unfreeze_preserves_state_wf[OF WF0 AD conjunct1[OF F]])
  next
    assume R: "reversal_kind ?cmd = TRUST_UNRESTRICT \<and>
        head_action (restriction_heads st account) = Some (reversal_original_action_id ?cmd)"
    show ?thesis by (rule unrestrict_preserves_state_wf[OF WF0 AD conjunct1[OF R]])
  qed
  note IH = Cons.IH[OF WF1 REST]
  show ?case using AD IH by simp
qed

text \<open>When a lifting run leaves the wallet without a live head, and the new wallet carries
  no live head either, the state rules of a REKEY about the two wallets hold in the state
  the run reaches, so the request is admitted when its remaining conditions hold there.\<close>

theorem replacement_after_a_lifting_run_is_admitted:
  assumes WF: "state_wf A C st"
      and RUN: "lifting_run st account sender time steps"
      and LIFTED: "head_action (freeze_heads (lifted_state st steps) account) = None"
                  "head_action (restriction_heads (lifted_state st steps) account) = None"
      and KIND: "holding_operation rekey = TRUST_REKEY"
      and ACCOUNT: "holding_account rekey = account"
      and IDENTIFIED: "holding_request_identified endpoint rekey"
      and FIELDS: "holding_field_rules endpoint (lifted_state st steps) rekey"
      and NEW: "head_action (freeze_heads (lifted_state st steps) (holding_counterparty rekey)) = None"
               "head_action (restriction_heads (lifted_state st steps) (holding_counterparty rekey)) =
                  None"
      and AMOUNT: "holding_amount rekey \<le> physical_balances (lifted_state st steps) account"
      and PREPARED: "holding_fresh (lifted_state st steps) rekey"
                    "holding_authorized (lifted_state st steps) sender rekey"
                    "holding_current_dependency (lifted_state st steps) rekey"
                    "holding_in_window time rekey"
      and ANSWER: "consultation_applicable answers
                     (rekey_consultation (lifted_state st steps) rekey)"
  shows "holding_admitted endpoint answers (lifted_state st steps) sender time rekey"
proof -
  let ?lifted = "lifted_state st steps"
  have WFL: "state_wf A C ?lifted" using lifting_run_is_admitted_in_turn[OF WF RUN] by simp
  have ROLE: "\<not> active_custodian ?lifted account"
    using FIELDS KIND ACCOUNT by (simp add: holding_field_rules_def)
  have CLEAR: "\<not> restriction_flags ?lifted account \<and> frozen_targets ?lifted account = 0 \<and>
               custody_backing ?lifted account = 0"
    by (rule wallet_without_live_heads_meets_the_wallet_rules_of_a_replacement[OF WFL LIFTED ROLE])
  have NEWCLEAR: "\<not> restriction_flags ?lifted (holding_counterparty rekey) \<and>
                  frozen_targets ?lifted (holding_counterparty rekey) = 0"
    using rekey_wallet_conditions_overlap_in_a_well_formed_state(1,2)[OF WFL,
        of "holding_counterparty rekey"] NEW
    by simp
  have STATE: "holding_state_rules ?lifted rekey"
    using KIND ACCOUNT CLEAR LIFTED NEW NEWCLEAR AMOUNT by (simp add: holding_state_rules_def)
  have CONSULT: "list_all (consultation_applicable answers) (holding_consultations ?lifted rekey)"
    using KIND ANSWER by (simp add: holding_consultations_def)
  show ?thesis
    using IDENTIFIED FIELDS STATE PREPARED CONSULT by (simp add: holding_admitted_def)
qed

text \<open>A FREEZE or a RESTRICT is admitted after a holding operation exactly when it was
  admitted before it: a holding operation writes nothing the admission of an overlay command
  reads.\<close>

theorem holding_operation_keeps_overlay_admission:
  assumes OVERLAY: "forward_action forward = Legal_Freeze \<or> forward_action forward = Legal_Restrict"
  shows "forward_admitted (holding_success_state st command witness) sender time forward w =
         forward_admitted st sender time forward w"
proof -
  note FRAME = holding_success_regulatory_frame[of st command witness]
  have SHAPE: "forward_shape_wf (holding_success_state st command witness) forward =
               forward_shape_wf st forward"
    using OVERLAY FRAME
    by (auto simp: forward_shape_wf_def terminal_case_def restrict_would_not_change_state_def)
  have FRESH: "forward_fresh (holding_success_state st command witness) forward =
               forward_fresh st forward"
    using FRAME by (simp add: forward_fresh_def)
  have REST: "forward_authorized (holding_success_state st command witness) sender forward =
                forward_authorized st sender forward \<and>
              forward_current_dependency (holding_success_state st command witness) forward =
                forward_current_dependency st forward"
    using FRAME
    by (simp add: forward_authorized_def authority_admits_def forward_current_dependency_def)
  show ?thesis using SHAPE FRESH REST by (simp add: forward_admitted_def)
qed

text \<open>
  The steps in their order.  After a lifting run that leaves the old wallet
  without a live head, the REKEY into a new wallet without a live head is
  admitted when its own conditions hold, and a FREEZE or a RESTRICT of the new
  wallet that the state reached by the run admits is still admitted after the
  REKEY.  That command opens a new case, because the new wallet carries no
  live head.  In the end state the new wallet carries the frozen target of
  that command or the restriction flag and both balances, and the old wallet
  carries no balance, no frozen target, and no restriction flag.
\<close>

theorem encumbered_wallet_replacement_is_admitted_in_turn:
  assumes WF: "state_wf A C st"
      and RUN: "lifting_run st account sender time steps"
      and LIFTED: "head_action (freeze_heads (lifted_state st steps) account) = None"
                  "head_action (restriction_heads (lifted_state st steps) account) = None"
      and KIND: "holding_operation rekey = TRUST_REKEY"
      and ACCOUNT: "holding_account rekey = account"
      and IDENTIFIED: "holding_request_identified endpoint rekey"
      and FIELDS: "holding_field_rules endpoint (lifted_state st steps) rekey"
      and NEW: "head_action (freeze_heads (lifted_state st steps) (holding_counterparty rekey)) = None"
               "head_action (restriction_heads (lifted_state st steps) (holding_counterparty rekey)) =
                  None"
      and AMOUNT: "holding_amount rekey \<le> physical_balances (lifted_state st steps) account"
      and PREPARED: "holding_fresh (lifted_state st steps) rekey"
                    "holding_authorized (lifted_state st steps) sender rekey"
                    "holding_current_dependency (lifted_state st steps) rekey"
                    "holding_in_window time rekey"
      and ANSWER: "consultation_applicable answers
                     (rekey_consultation (lifted_state st steps) rekey)"
      and OVERLAY: "forward_action again = Legal_Freeze \<or> forward_action again = Legal_Restrict"
      and SUBJECT: "forward_subject again = holding_counterparty rekey"
      and READY: "forward_admitted (lifted_state st steps) sender time again again_witness"
  shows "admitted_in_turn st sender time steps"
    and "holding_admitted endpoint answers (lifted_state st steps) sender time rekey"
    and "forward_admitted (holding_success_state (lifted_state st steps) rekey witness)
           sender time again again_witness"
    and "case_phase (case_records (lifted_state st steps) (forward_case again)) = Case_None"
    and "forward_action again = Legal_Freeze \<Longrightarrow>
           frozen_targets
             (forward_success_state (holding_success_state (lifted_state st steps) rekey witness)
                again again_witness) (holding_counterparty rekey) = forward_amount again"
    and "forward_action again = Legal_Restrict \<Longrightarrow>
           restriction_flags
             (forward_success_state (holding_success_state (lifted_state st steps) rekey witness)
                again again_witness) (holding_counterparty rekey)"
    and "physical_balances
           (forward_success_state (holding_success_state (lifted_state st steps) rekey witness)
              again again_witness) (holding_counterparty rekey) =
         physical_balances (lifted_state st steps) (holding_counterparty rekey) +
           physical_balances (lifted_state st steps) account"
    and "physical_balances
           (forward_success_state (holding_success_state (lifted_state st steps) rekey witness)
              again again_witness) account = 0 \<and>
         frozen_targets
           (forward_success_state (holding_success_state (lifted_state st steps) rekey witness)
              again again_witness) account = 0 \<and>
         \<not> restriction_flags
           (forward_success_state (holding_success_state (lifted_state st steps) rekey witness)
              again again_witness) account"
proof -
  let ?lifted = "lifted_state st steps"
  let ?mid = "holding_success_state ?lifted rekey witness"
  let ?final = "forward_success_state ?mid again again_witness"
  note TURN = lifting_run_is_admitted_in_turn[OF WF RUN]
  have WFL: "state_wf A C ?lifted" using TURN by simp
  show "admitted_in_turn st sender time steps" using TURN by simp
  show AD: "holding_admitted endpoint answers ?lifted sender time rekey"
    by (rule replacement_after_a_lifting_run_is_admitted[OF WF RUN LIFTED KIND ACCOUNT IDENTIFIED
        FIELDS NEW AMOUNT PREPARED ANSWER])
  have SAME: "forward_admitted ?mid sender time again again_witness =
              forward_admitted ?lifted sender time again again_witness"
    by (rule holding_operation_keeps_overlay_admission[OF OVERLAY])
  show AGAIN: "forward_admitted ?mid sender time again again_witness" using SAME READY by simp
  have SHAPE: "forward_shape_wf ?mid again" using AGAIN by (simp add: forward_admitted_def)
  show "case_phase (case_records ?lifted (forward_case again)) = Case_None"
    by (rule overlay_on_the_new_wallet_after_an_admitted_replacement_opens_a_new_case[OF AD KIND
        SHAPE OVERLAY SUBJECT])
  have NE: "holding_counterparty rekey \<noteq> holding_account rekey"
    using FIELDS KIND by (simp add: holding_field_rules_def)
  show "forward_action again = Legal_Freeze \<Longrightarrow>
        frozen_targets ?final (holding_counterparty rekey) = forward_amount again"
    by (rule effects_applied_after_a_replacement_reach_the_new_wallet(1)[OF KIND NE SUBJECT OVERLAY])
  show "forward_action again = Legal_Restrict \<Longrightarrow>
        restriction_flags ?final (holding_counterparty rekey)"
    by (rule effects_applied_after_a_replacement_reach_the_new_wallet(2)[OF KIND NE SUBJECT OVERLAY])
  have NEWBAL: "physical_balances ?final (holding_counterparty rekey) =
      physical_balances ?lifted (holding_counterparty rekey) +
        physical_balances ?lifted (holding_account rekey)"
    by (rule effects_applied_after_a_replacement_reach_the_new_wallet(3)[OF KIND NE SUBJECT OVERLAY])
  show "physical_balances ?final (holding_counterparty rekey) =
        physical_balances ?lifted (holding_counterparty rekey) + physical_balances ?lifted account"
    using NEWBAL ACCOUNT by simp
  have OLDBAL: "physical_balances ?final (holding_account rekey) = 0"
    by (rule effects_applied_after_a_replacement_reach_the_new_wallet(4)[OF KIND NE SUBJECT OVERLAY])
  have OLDTARGET: "frozen_targets ?final (holding_account rekey) =
      frozen_targets ?lifted (holding_account rekey)"
    by (rule effects_applied_after_a_replacement_reach_the_new_wallet(5)[OF KIND NE SUBJECT OVERLAY])
  have OLDFLAG: "restriction_flags ?final (holding_account rekey) =
      restriction_flags ?lifted (holding_account rekey)"
    by (rule effects_applied_after_a_replacement_reach_the_new_wallet(6)[OF KIND NE SUBJECT OVERLAY])
  have ROLE: "\<not> active_custodian ?lifted account"
    using FIELDS KIND ACCOUNT by (simp add: holding_field_rules_def)
  have CLEAR: "\<not> restriction_flags ?lifted account \<and> frozen_targets ?lifted account = 0 \<and>
               custody_backing ?lifted account = 0"
    by (rule wallet_without_live_heads_meets_the_wallet_rules_of_a_replacement[OF WFL LIFTED ROLE])
  show "physical_balances ?final account = 0 \<and> frozen_targets ?final account = 0 \<and>
        \<not> restriction_flags ?final account"
    using OLDBAL OLDTARGET OLDFLAG CLEAR ACCOUNT by simp
qed

section \<open>Imposing several effects again on the new wallet, request by request\<close>

text \<open>
  A wallet that a freeze and a restriction both hold needs a FREEZE and a
  RESTRICT of the new wallet after the replacement.  The two chains are apart:
  a FREEZE or a RESTRICT writes its own action record, nonce key, receipt,
  effect link, and case, and for its subject the head of its own chain and the
  frozen target or the restriction flag.  The admission of a command of the
  other chain with another identifier, nonce key, and case reads none of these.
\<close>

theorem overlay_of_the_other_chain_keeps_overlay_admission:
  assumes KINDS: "forward_action first = Legal_Freeze \<and> forward_action second = Legal_Restrict \<or>
                  forward_action first = Legal_Restrict \<and> forward_action second = Legal_Freeze"
      and ID: "forward_action_id second \<noteq> forward_action_id first"
      and NONCE: "forward_nonce_key second \<noteq> forward_nonce_key first"
      and CASE: "forward_case second \<noteq> forward_case first"
  shows "forward_admitted (forward_success_state st first first_witness) sender time second
           second_witness =
         forward_admitted st sender time second second_witness"
proof -
  let ?post = "forward_success_state st first first_witness"
  have SHAPE: "forward_shape_wf ?post second = forward_shape_wf st second"
    using KINDS CASE
    by (auto simp: forward_shape_wf_def forward_success_state_def base_forward_success_def Let_def
        terminal_case_def restrict_would_not_change_state_def)
  have FRESH: "forward_fresh ?post second = forward_fresh st second"
    using KINDS ID NONCE
    by (auto simp: forward_fresh_def forward_success_state_def base_forward_success_def Let_def)
  have REST: "forward_authorized ?post sender second = forward_authorized st sender second \<and>
              forward_current_dependency ?post second = forward_current_dependency st second"
    using KINDS
    by (auto simp: forward_authorized_def authority_admits_def forward_current_dependency_def
        forward_success_state_def base_forward_success_def Let_def)
  show ?thesis using SHAPE FRESH REST by (simp add: forward_admitted_def)
qed

text \<open>A list of FREEZE and RESTRICT requests with their receipts, applied one after the
  other, and the condition that its requests are apart: no two of them share a kind, an
  identifier, a nonce key, or a case.  So the list has at most one request of each chain.\<close>

fun overlaid_state ::
  "trust_compositional_state \<Rightarrow> (trust_forward_command \<times> trust_success_witness) list \<Rightarrow>
   trust_compositional_state"
where
  "overlaid_state st [] = st"
| "overlaid_state st (step # rest) =
     overlaid_state (forward_success_state st (fst step) (snd step)) rest"

fun forward_admitted_in_turn ::
  "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow>
   (trust_forward_command \<times> trust_success_witness) list \<Rightarrow> bool"
where
  "forward_admitted_in_turn st sender time [] = True"
| "forward_admitted_in_turn st sender time (step # rest) =
     (forward_admitted st sender time (fst step) (snd step) \<and>
      forward_admitted_in_turn (forward_success_state st (fst step) (snd step)) sender time rest)"

fun overlays_apart :: "(trust_forward_command \<times> trust_success_witness) list \<Rightarrow> bool" where
  "overlays_apart [] = True"
| "overlays_apart (step # rest) =
     ((\<forall>other \<in> set rest.
         forward_action (fst other) \<noteq> forward_action (fst step) \<and>
         forward_action_id (fst other) \<noteq> forward_action_id (fst step) \<and>
         forward_nonce_key (fst other) \<noteq> forward_nonce_key (fst step) \<and>
         forward_case (fst other) \<noteq> forward_case (fst step)) \<and>
      overlays_apart rest)"

text \<open>Requests of such a list that are each admitted in one state are admitted one after the
  other from that state.\<close>

theorem overlays_admitted_alone_are_admitted_in_turn:
  assumes APART: "overlays_apart agains"
      and OVERLAYS: "\<forall>again \<in> set agains.
                       forward_action (fst again) = Legal_Freeze \<or>
                       forward_action (fst again) = Legal_Restrict"
      and READY: "\<forall>again \<in> set agains. forward_admitted st sender time (fst again) (snd again)"
  shows "forward_admitted_in_turn st sender time agains"
  using APART OVERLAYS READY
proof (induction agains arbitrary: st)
  case Nil
  then show ?case by simp
next
  case (Cons step rest)
  let ?post = "forward_success_state st (fst step) (snd step)"
  have HEAD: "forward_admitted st sender time (fst step) (snd step)" using Cons.prems(3) by simp
  have APART_REST: "overlays_apart rest" using Cons.prems(1) by simp
  have OVERLAYS_REST: "\<forall>again \<in> set rest.
      forward_action (fst again) = Legal_Freeze \<or> forward_action (fst again) = Legal_Restrict"
    using Cons.prems(2) by simp
  have READY_REST: "\<forall>again \<in> set rest. forward_admitted ?post sender time (fst again) (snd again)"
  proof
    fix again
    assume IN: "again \<in> set rest"
    have KIND: "forward_action (fst again) \<noteq> forward_action (fst step)"
      and ID: "forward_action_id (fst again) \<noteq> forward_action_id (fst step)"
      and NONCE: "forward_nonce_key (fst again) \<noteq> forward_nonce_key (fst step)"
      and CASE: "forward_case (fst again) \<noteq> forward_case (fst step)"
      using Cons.prems(1) IN by auto
    have KINDS: "forward_action (fst step) = Legal_Freeze \<and>
                   forward_action (fst again) = Legal_Restrict \<or>
                 forward_action (fst step) = Legal_Restrict \<and>
                   forward_action (fst again) = Legal_Freeze"
      using Cons.prems(2) IN KIND by auto
    have SAME: "forward_admitted ?post sender time (fst again) (snd again) =
                forward_admitted st sender time (fst again) (snd again)"
      by (rule overlay_of_the_other_chain_keeps_overlay_admission[OF KINDS ID NONCE CASE])
    show "forward_admitted ?post sender time (fst again) (snd again)"
      using SAME Cons.prems(3) IN by simp
  qed
  have TAIL: "forward_admitted_in_turn ?post sender time rest"
    by (rule Cons.IH[OF APART_REST OVERLAYS_REST READY_REST])
  show ?case using HEAD TAIL by simp
qed

lemma overlay_success_keeps_the_balances:
  assumes "forward_action command = Legal_Freeze \<or> forward_action command = Legal_Restrict"
  shows "physical_balances (forward_success_state st command witness) = physical_balances st"
  using assms by (auto simp: forward_success_state_def base_forward_success_def Let_def)

lemma overlay_success_keeps_other_subjects:
  assumes "forward_action command = Legal_Freeze \<or> forward_action command = Legal_Restrict"
      and "account \<noteq> forward_subject command"
  shows "frozen_targets (forward_success_state st command witness) account =
           frozen_targets st account \<and>
         restriction_flags (forward_success_state st command witness) account =
           restriction_flags st account"
  using assms by (auto simp: forward_success_state_def base_forward_success_def Let_def)

lemma overlay_success_keeps_a_restriction:
  assumes "forward_action command = Legal_Freeze \<or> forward_action command = Legal_Restrict"
      and "restriction_flags st account"
  shows "restriction_flags (forward_success_state st command witness) account"
  using assms by (auto simp: forward_success_state_def base_forward_success_def Let_def)

lemma overlaid_state_keeps_the_balances:
  assumes "\<forall>again \<in> set agains.
             forward_action (fst again) = Legal_Freeze \<or> forward_action (fst again) = Legal_Restrict"
  shows "physical_balances (overlaid_state st agains) = physical_balances st"
  using assms
  by (induction agains arbitrary: st) (simp_all add: overlay_success_keeps_the_balances)

lemma overlaid_state_keeps_other_subjects:
  assumes "\<forall>again \<in> set agains.
             (forward_action (fst again) = Legal_Freeze \<or>
              forward_action (fst again) = Legal_Restrict) \<and>
             account \<noteq> forward_subject (fst again)"
  shows "frozen_targets (overlaid_state st agains) account = frozen_targets st account \<and>
         restriction_flags (overlaid_state st agains) account = restriction_flags st account"
  using assms
  by (induction agains arbitrary: st) (simp_all add: overlay_success_keeps_other_subjects)

lemma overlaid_state_keeps_a_restriction:
  assumes "\<forall>again \<in> set agains.
             forward_action (fst again) = Legal_Freeze \<or> forward_action (fst again) = Legal_Restrict"
      and "restriction_flags st account"
  shows "restriction_flags (overlaid_state st agains) account"
  using assms
proof (induction agains arbitrary: st)
  case Nil
  then show ?case by simp
next
  case (Cons step rest)
  have STEP: "restriction_flags (forward_success_state st (fst step) (snd step)) account"
    using overlay_success_keeps_a_restriction Cons.prems by simp
  show ?case using Cons.IH[OF _ STEP] Cons.prems(1) by simp
qed

lemma overlaid_state_of_restrictions_keeps_the_frozen_targets:
  assumes "\<forall>again \<in> set agains. forward_action (fst again) = Legal_Restrict"
  shows "frozen_targets (overlaid_state st agains) = frozen_targets st"
  using assms
  by (induction agains arbitrary: st)
     (simp_all add: forward_success_state_def base_forward_success_def Let_def)

lemma overlaid_state_sets_the_restriction:
  assumes "\<forall>again \<in> set agains.
             forward_action (fst again) = Legal_Freeze \<or> forward_action (fst again) = Legal_Restrict"
      and "again \<in> set agains"
      and "forward_action (fst again) = Legal_Restrict"
  shows "restriction_flags (overlaid_state st agains) (forward_subject (fst again))"
  using assms
proof (induction agains arbitrary: st)
  case Nil
  then show ?case by simp
next
  case (Cons step rest)
  have REST: "\<forall>other \<in> set rest.
      forward_action (fst other) = Legal_Freeze \<or> forward_action (fst other) = Legal_Restrict"
    using Cons.prems(1) by simp
  show ?case
  proof (cases "again = step")
    case True
    have SET: "restriction_flags (forward_success_state st (fst step) (snd step))
                 (forward_subject (fst again))"
      using restrict_success_sets_flag[of "fst step" st "snd step"] Cons.prems(3) True by simp
    show ?thesis using overlaid_state_keeps_a_restriction[OF REST SET] by simp
  next
    case False
    then have IN: "again \<in> set rest" using Cons.prems(2) by simp
    show ?thesis using Cons.IH[OF REST IN Cons.prems(3)] by simp
  qed
qed

lemma overlaid_state_sets_the_frozen_target:
  assumes "overlays_apart agains"
      and "\<forall>again \<in> set agains.
             forward_action (fst again) = Legal_Freeze \<or> forward_action (fst again) = Legal_Restrict"
      and "again \<in> set agains"
      and "forward_action (fst again) = Legal_Freeze"
  shows "frozen_targets (overlaid_state st agains) (forward_subject (fst again)) =
         forward_amount (fst again)"
  using assms
proof (induction agains arbitrary: st)
  case Nil
  then show ?case by simp
next
  case (Cons step rest)
  have APART_REST: "overlays_apart rest" using Cons.prems(1) by simp
  have REST: "\<forall>other \<in> set rest.
      forward_action (fst other) = Legal_Freeze \<or> forward_action (fst other) = Legal_Restrict"
    using Cons.prems(2) by simp
  show ?case
  proof (cases "again = step")
    case True
    have SET: "frozen_targets (forward_success_state st (fst step) (snd step))
                 (forward_subject (fst again)) = forward_amount (fst again)"
      using freeze_success_sets_absolute_target[of "fst step" st "snd step"] Cons.prems(4) True
      by simp
    have ONLY: "\<forall>other \<in> set rest. forward_action (fst other) = Legal_Restrict"
      using Cons.prems(1,2,4) True by auto
    show ?thesis
      using overlaid_state_of_restrictions_keeps_the_frozen_targets[OF ONLY,
          of "forward_success_state st (fst step) (snd step)"] SET
      by simp
  next
    case False
    then have IN: "again \<in> set rest" using Cons.prems(3) by simp
    show ?thesis using Cons.IH[OF APART_REST REST IN Cons.prems(4)] by simp
  qed
qed

text \<open>
  The steps in their order, with any effects imposed again.  After a lifting
  run that leaves the old wallet without a live head, the REKEY into a new
  wallet without a live head is admitted when its own conditions hold.  FREEZE
  and RESTRICT requests of the new wallet that are apart, and that the state
  reached by the run admits each on its own, are then admitted one after the
  other after the REKEY, and each opens a new case.  In the end state the new
  wallet carries the frozen target of the FREEZE, the restriction of the
  RESTRICT, and both balances, and the old wallet carries no balance, no
  frozen target, and no restriction flag.
\<close>

theorem encumbered_wallet_replacement_imposes_the_effects_again_in_turn:
  assumes WF: "state_wf A C st"
      and RUN: "lifting_run st account sender time steps"
      and LIFTED: "head_action (freeze_heads (lifted_state st steps) account) = None"
                  "head_action (restriction_heads (lifted_state st steps) account) = None"
      and KIND: "holding_operation rekey = TRUST_REKEY"
      and ACCOUNT: "holding_account rekey = account"
      and IDENTIFIED: "holding_request_identified endpoint rekey"
      and FIELDS: "holding_field_rules endpoint (lifted_state st steps) rekey"
      and NEW: "head_action (freeze_heads (lifted_state st steps) (holding_counterparty rekey)) = None"
               "head_action (restriction_heads (lifted_state st steps) (holding_counterparty rekey)) =
                  None"
      and AMOUNT: "holding_amount rekey \<le> physical_balances (lifted_state st steps) account"
      and PREPARED: "holding_fresh (lifted_state st steps) rekey"
                    "holding_authorized (lifted_state st steps) sender rekey"
                    "holding_current_dependency (lifted_state st steps) rekey"
                    "holding_in_window time rekey"
      and ANSWER: "consultation_applicable answers
                     (rekey_consultation (lifted_state st steps) rekey)"
      and OVERLAYS: "\<forall>again \<in> set agains.
                       (forward_action (fst again) = Legal_Freeze \<or>
                        forward_action (fst again) = Legal_Restrict) \<and>
                       forward_subject (fst again) = holding_counterparty rekey"
      and APART: "overlays_apart agains"
      and READY: "\<forall>again \<in> set agains.
                    forward_admitted (lifted_state st steps) sender time (fst again) (snd again)"
  shows "admitted_in_turn st sender time steps"
    and "holding_admitted endpoint answers (lifted_state st steps) sender time rekey"
    and "forward_admitted_in_turn (holding_success_state (lifted_state st steps) rekey witness)
           sender time agains"
    and "\<forall>again \<in> set agains.
           case_phase (case_records (lifted_state st steps) (forward_case (fst again))) = Case_None"
    and "\<forall>again \<in> set agains. forward_action (fst again) = Legal_Freeze \<longrightarrow>
           frozen_targets
             (overlaid_state (holding_success_state (lifted_state st steps) rekey witness) agains)
             (holding_counterparty rekey) = forward_amount (fst again)"
    and "\<forall>again \<in> set agains. forward_action (fst again) = Legal_Restrict \<longrightarrow>
           restriction_flags
             (overlaid_state (holding_success_state (lifted_state st steps) rekey witness) agains)
             (holding_counterparty rekey)"
    and "physical_balances
           (overlaid_state (holding_success_state (lifted_state st steps) rekey witness) agains)
           (holding_counterparty rekey) =
         physical_balances (lifted_state st steps) (holding_counterparty rekey) +
           physical_balances (lifted_state st steps) account"
    and "physical_balances
           (overlaid_state (holding_success_state (lifted_state st steps) rekey witness) agains)
           account = 0 \<and>
         frozen_targets
           (overlaid_state (holding_success_state (lifted_state st steps) rekey witness) agains)
           account = 0 \<and>
         \<not> restriction_flags
           (overlaid_state (holding_success_state (lifted_state st steps) rekey witness) agains)
           account"
proof -
  let ?lifted = "lifted_state st steps"
  let ?mid = "holding_success_state ?lifted rekey witness"
  let ?final = "overlaid_state ?mid agains"
  note TURN = lifting_run_is_admitted_in_turn[OF WF RUN]
  have WFL: "state_wf A C ?lifted" using TURN by simp
  show "admitted_in_turn st sender time steps" using TURN by simp
  show "holding_admitted endpoint answers ?lifted sender time rekey"
    by (rule replacement_after_a_lifting_run_is_admitted[OF WF RUN LIFTED KIND ACCOUNT IDENTIFIED
        FIELDS NEW AMOUNT PREPARED ANSWER])
  have KINDS: "\<forall>again \<in> set agains.
      forward_action (fst again) = Legal_Freeze \<or> forward_action (fst again) = Legal_Restrict"
    using OVERLAYS by blast
  have READY_MID: "\<forall>again \<in> set agains. forward_admitted ?mid sender time (fst again) (snd again)"
  proof
    fix again
    assume IN: "again \<in> set agains"
    have OVERLAY: "forward_action (fst again) = Legal_Freeze \<or>
                   forward_action (fst again) = Legal_Restrict"
      using KINDS IN by blast
    have SAME: "forward_admitted ?mid sender time (fst again) (snd again) =
                forward_admitted ?lifted sender time (fst again) (snd again)"
      by (rule holding_operation_keeps_overlay_admission[OF OVERLAY])
    show "forward_admitted ?mid sender time (fst again) (snd again)"
      using SAME READY IN by simp
  qed
  show "forward_admitted_in_turn ?mid sender time agains"
    by (rule overlays_admitted_alone_are_admitted_in_turn[OF APART KINDS READY_MID])
  show "\<forall>again \<in> set agains.
          case_phase (case_records ?lifted (forward_case (fst again))) = Case_None"
  proof
    fix again
    assume IN: "again \<in> set agains"
    have SHAPE: "forward_shape_wf ?lifted (fst again)"
      using READY IN by (simp add: forward_admitted_def)
    show "case_phase (case_records ?lifted (forward_case (fst again))) = Case_None"
      using SHAPE OVERLAYS IN NEW by (auto simp: forward_shape_wf_def overlay_admissible_def)
  qed
  have NE: "holding_counterparty rekey \<noteq> holding_account rekey"
    using FIELDS KIND by (simp add: holding_field_rules_def)
  have MOVED: "physical_balances ?mid (holding_account rekey) = 0 \<and>
               physical_balances ?mid (holding_counterparty rekey) =
                 physical_balances ?lifted (holding_counterparty rekey) +
                 physical_balances ?lifted (holding_account rekey)"
    by (rule rekey_moves_the_whole_balance[OF KIND NE])
  have BALANCES: "physical_balances ?final = physical_balances ?mid"
    by (rule overlaid_state_keeps_the_balances[OF KINDS])
  show "physical_balances ?final (holding_counterparty rekey) =
        physical_balances ?lifted (holding_counterparty rekey) + physical_balances ?lifted account"
    using BALANCES MOVED ACCOUNT by simp
  have OTHER: "\<forall>again \<in> set agains.
      (forward_action (fst again) = Legal_Freeze \<or> forward_action (fst again) = Legal_Restrict) \<and>
      account \<noteq> forward_subject (fst again)"
    using OVERLAYS NE ACCOUNT by auto
  have OLDKEPT: "frozen_targets ?final account = frozen_targets ?mid account \<and>
                 restriction_flags ?final account = restriction_flags ?mid account"
    by (rule overlaid_state_keeps_other_subjects[OF OTHER])
  have FRAME: "frozen_targets ?mid = frozen_targets ?lifted \<and>
               restriction_flags ?mid = restriction_flags ?lifted"
    using holding_success_regulatory_frame[of ?lifted rekey witness] by simp
  have ROLE: "\<not> active_custodian ?lifted account"
    using FIELDS KIND ACCOUNT by (simp add: holding_field_rules_def)
  have CLEAR: "\<not> restriction_flags ?lifted account \<and> frozen_targets ?lifted account = 0 \<and>
               custody_backing ?lifted account = 0"
    by (rule wallet_without_live_heads_meets_the_wallet_rules_of_a_replacement[OF WFL LIFTED ROLE])
  show "physical_balances ?final account = 0 \<and> frozen_targets ?final account = 0 \<and>
        \<not> restriction_flags ?final account"
    using BALANCES MOVED ACCOUNT OLDKEPT FRAME CLEAR by simp
  show "\<forall>again \<in> set agains. forward_action (fst again) = Legal_Freeze \<longrightarrow>
          frozen_targets ?final (holding_counterparty rekey) = forward_amount (fst again)"
  proof (intro ballI impI)
    fix again
    assume IN: "again \<in> set agains" and FREEZE: "forward_action (fst again) = Legal_Freeze"
    have SUBJECT: "forward_subject (fst again) = holding_counterparty rekey" using OVERLAYS IN by blast
    show "frozen_targets ?final (holding_counterparty rekey) = forward_amount (fst again)"
      using overlaid_state_sets_the_frozen_target[OF APART KINDS IN FREEZE, of ?mid] SUBJECT by simp
  qed
  show "\<forall>again \<in> set agains. forward_action (fst again) = Legal_Restrict \<longrightarrow>
          restriction_flags ?final (holding_counterparty rekey)"
  proof (intro ballI impI)
    fix again
    assume IN: "again \<in> set agains" and RESTRICT: "forward_action (fst again) = Legal_Restrict"
    have SUBJECT: "forward_subject (fst again) = holding_counterparty rekey" using OVERLAYS IN by blast
    show "restriction_flags ?final (holding_counterparty rekey)"
      using overlaid_state_sets_the_restriction[OF KINDS IN RESTRICT, of ?mid] SUBJECT by simp
  qed
qed

section \<open>Ownership under the holder judgment in a well-formed state\<close>

text \<open>In a well-formed state the subject of the reversed SEIZE is the declared prior holder
  of its custody record.  A RELEASE that the endpoint rules admit and that the bound
  dependencies answer as applicable credits an account of the holder of the declared prior
  holder, under the soundness of the holder judgment.\<close>

theorem release_destination_keeps_ownership_in_a_well_formed_state:
  assumes WF: "state_wf A C st"
      and ADM: "reversal_admissible st command"
      and KIND: "reversal_kind command = TRUST_RELEASE"
      and CONSULTED: "release_consulted answers st command"
      and SOUND: "identity_judges_holders st \<Longrightarrow>
                  identity_holder_judgment_sound holder_of answers"
  shows "\<exists>original custody.
           reversal_original st command = Some original \<and>
           custody_records st (abstract_case original) = Some custody \<and>
           custody_active custody \<and>
           holder_of (release_effective_destination command custody) =
             holder_of (custody_prior_holder custody)"
proof -
  have CU: "custody_case_wf st" using WF by (simp add: state_wf_def accounting_state_wf_def)
  obtain original custody where REC0: "action_records st (reversal_original_action_id command) = Some original"
    and CUREC: "custody_records st (abstract_case original) = Some custody"
    and ACTIVE: "custody_active custody"
    and SUBJECT: "abstract_subject original = custody_prior_holder custody"
    using release_context[OF CU ADM KIND] by auto
  have REC: "reversal_original st command = Some original"
    using REC0 by (simp add: reversal_original_def)
  have HOLDER: "custody_prior_holder custody = abstract_subject original" using SUBJECT by simp
  have SAME: "holder_of (release_effective_destination command custody) =
              holder_of (custody_prior_holder custody)"
    by (rule consulted_release_keeps_ownership[OF ADM KIND REC CUREC HOLDER CONSULTED SOUND])
  show ?thesis using REC CUREC ACTIVE SAME by blast
qed

section \<open>A RELEASE to the new wallet after a REKEY\<close>

text \<open>
  A REKEY of the declared prior holder of an open custody case does not
  disturb the case.  When the case can be released to the declared prior
  holder, the RELEASE whose destination is the new wallet is admissible by the
  endpoint rules after the REKEY, the IDENTITY binding answers its
  consultation as applicable under the completeness of the holder judgment,
  and when the RELEASE applies the seized amount reaches the new wallet while
  the replaced wallet stays empty.  The new wallet is not the custodian of the
  case: an admitted REKEY names no custodian of an active custody record as
  its new wallet, and the custody record of a releasable case is active.
\<close>

theorem rekey_then_release_reaches_new_wallet:
  assumes WF: "state_wf A C st"
      and AD: "holding_admitted endpoint answers st sender time rekey"
      and KIND: "holding_operation rekey = TRUST_REKEY"
      and RELEASE: "reversal_kind release = TRUST_RELEASE"
      and DEST: "reversal_destination release = holding_counterparty rekey"
      and REC: "reversal_original st release = Some original"
      and CUREC: "custody_records st (abstract_case original) = Some custody"
      and PRIOR: "custody_prior_holder custody = holding_account rekey"
      and BASE: "reversal_admissible st (release\<lparr>reversal_destination := 0\<rparr>)"
      and SOUND: "identity_judges_holders st \<Longrightarrow>
                  identity_holder_judgment_sound holder_of answers"
      and COMPLETE: "identity_holder_judgment_keeps_retired holder_of receivable later_answers
                       (holding_account rekey)"
      and RECEIVABLE: "receivable (holding_counterparty rekey)"
  shows "reversal_admissible (holding_success_state st rekey witness) release"
    and "consultation_applicable later_answers
           (release_consultation TRUST_IDENTITY release original custody)"
    and "physical_balances
           (reversal_success_state (holding_success_state st rekey witness) release release_witness)
           (holding_counterparty rekey) =
         physical_balances st (holding_counterparty rekey) +
           physical_balances st (holding_account rekey) + custody_amount custody"
    and "physical_balances
           (reversal_success_state (holding_success_state st rekey witness) release release_witness)
           (holding_account rekey) = 0"
proof -
  let ?old = "holding_account rekey"
  let ?new = "holding_counterparty rekey"
  let ?mid = "holding_success_state st rekey witness"
  let ?base = "release\<lparr>reversal_destination := 0\<rparr>"
  have CU: "custody_case_wf st" using WF by (simp add: state_wf_def accounting_state_wf_def)
  have BASEKIND: "reversal_kind ?base = TRUST_RELEASE" using RELEASE by simp
  obtain r cu where REC': "action_records st (reversal_original_action_id ?base) = Some r"
    and CUREC': "custody_records st (abstract_case r) = Some cu"
    and ACTIVE': "custody_active cu"
    and SUBJECT': "abstract_subject r = custody_prior_holder cu"
    and DISTINCT': "custody_custodian cu \<noteq> custody_prior_holder cu"
    using release_context[OF CU BASE BASEKIND] by auto
  have SAME_R: "r = original" using REC REC' by (simp add: reversal_original_def)
  have SAME_CU: "cu = custody" using CUREC CUREC' SAME_R by simp
  have SUBJECT: "abstract_subject original = ?old" using SUBJECT' SAME_R SAME_CU PRIOR by simp
  have DISTINCT: "custody_custodian custody \<noteq> custody_prior_holder custody"
    using DISTINCT' SAME_CU by simp
  have NONZERO: "?new \<noteq> 0" and NE: "?new \<noteq> ?old"
    using rekey_requires_a_clear_account[OF AD KIND] by auto
  have AWAY: "?new \<noteq> custody_custodian custody"
  proof
    assume CUSTODIAN: "?new = custody_custodian custody"
    have RECORD: "custody_records st (abstract_case original) = Some custody \<and>
                  custody_active custody \<and> custody_custodian custody = ?new"
      using CUREC ACTIVE' SAME_CU CUSTODIAN by simp
    have "active_custodian st ?new"
      unfolding active_custodian_def
      by (rule exI[of _ "abstract_case original"], rule exI[of _ custody], rule RECORD)
    then show False using rekey_requires_the_role_rules[OF AD KIND] by simp
  qed
  have JUDGES: "identity_judges_holders st"
    using AD KIND by (simp add: holding_admitted_def holding_field_rules_def)
  have DESTNZ: "reversal_destination release \<noteq> 0" using DEST NONZERO by simp
  have ADM: "reversal_admissible st release"
    using release_destination_rule_is_exact[OF RELEASE REC CUREC] BASE DEST AWAY NE PRIOR JUDGES
    by simp
  have NOTPRIOR: "reversal_destination release \<noteq> custody_prior_holder custody"
    using DEST NE PRIOR by simp
  have EFFECTIVE: "release_effective_destination release custody = ?new"
    using DEST NONZERO by (simp add: release_effective_destination_def)
  show ADM_MID: "reversal_admissible ?mid release"
    using ADM by (simp add: holding_operation_keeps_reversal_admissibility)
  let ?c = "release_consultation TRUST_IDENTITY release original custody"
  have SAME: "holder_of ?new = holder_of ?old"
    by (rule rekey_same_holder_under_identity_guarantee[OF AD KIND SOUND])
  have PREMISE: "consultation_kind ?c = TRUST_IDENTITY \<and>
                 holder_judgment_operation (consultation_operation ?c) \<and>
                 consultation_subject ?c = ?old \<and>
                 holder_of (consultation_destination ?c) = holder_of ?old \<and>
                 receivable (consultation_destination ?c)"
    using SAME SUBJECT EFFECTIVE RECEIVABLE
    by (simp add: release_consultation_def reversal_operation_code_def
        holder_judgment_operation_def)
  show "consultation_applicable later_answers ?c"
    using COMPLETE PREMISE unfolding identity_holder_judgment_keeps_retired_def by blast
  have REC_MID: "reversal_original ?mid release = Some original"
    using REC by (simp add: reversal_original_def holding_success_regulatory_frame)
  have CUREC_MID: "custody_records ?mid (abstract_case original) = Some custody"
    using CUREC by (simp add: holding_success_regulatory_frame)
  have AWAY_EFF: "custody_custodian custody \<noteq> release_effective_destination release custody"
    using AWAY EFFECTIVE by auto
  have MOVED: "physical_balances ?mid ?old = 0 \<and>
               physical_balances ?mid ?new = physical_balances st ?new + physical_balances st ?old"
    using rekey_moves_the_whole_balance[OF KIND NE, of st witness] by simp
  have CREDIT: "physical_balances (reversal_success_state ?mid release release_witness)
                  (release_effective_destination release custody) =
                physical_balances ?mid (release_effective_destination release custody) +
                  custody_amount custody"
    using release_success_moves_custody_to_effective_destination[OF REC_MID RELEASE CUREC_MID AWAY_EFF,
      of release_witness] by simp
  show "physical_balances (reversal_success_state ?mid release release_witness) ?new =
        physical_balances st ?new + physical_balances st ?old + custody_amount custody"
    using CREDIT EFFECTIVE MOVED by simp
  have KEPT: "physical_balances (reversal_success_state ?mid release release_witness)
                (custody_prior_holder custody) =
              physical_balances ?mid (custody_prior_holder custody)"
    by (rule release_to_another_account_keeps_the_prior_holder_balance[OF REC_MID RELEASE CUREC_MID
        DESTNZ NOTPRIOR DISTINCT])
  show "physical_balances (reversal_success_state ?mid release release_witness) ?old = 0"
    using KEPT PRIOR MOVED by simp
qed

text \<open>Why the role rule on the new wallet is needed: no RELEASE of a case names the
  custodian of the case as its destination, so a replacement into that custodian would leave
  the seized tokens no way to the new wallet.\<close>

theorem release_to_a_new_wallet_that_is_the_custodian_is_not_admissible:
  assumes "reversal_kind release = TRUST_RELEASE"
      and "reversal_original st release = Some original"
      and "custody_records st (abstract_case original) = Some custody"
      and "reversal_destination release = custody_custodian custody"
      and "reversal_destination release \<noteq> 0"
  shows "\<not> reversal_admissible (holding_success_state st rekey witness) release"
proof -
  have "\<not> reversal_admissible st release"
    using release_destination_rule_is_exact[OF assms(1,2,3)] assms(4,5) by simp
  then show ?thesis by (simp add: holding_operation_keeps_reversal_admissibility)
qed

section \<open>A redemption followed by an issuance reaches the balances of a replacement\<close>

text \<open>
  The same-holder condition of a REKEY does not restrain the issuer authority.
  Wherever the endpoint rules admit a REKEY, a REDEEM of the whole balance of
  the old wallet and then an ISSUE of the same amount to the new wallet, sent
  under the same issuer authority with their own derived identifiers that are
  not yet applied and their own unused nonces, are admitted when the total
  supply is within the uint256 range and the bound dependencies approve the
  two consultations of the ISSUE.  The pair reaches the same balances and the
  same total supply as the REKEY.  The pair consults no same-holder judgment, so
  answers that are a sound holder judgment and refuse the REKEY between
  accounts of two holders can approve the pair.  The model does not bound what
  a sequence of holding operations reaches; the pair writes two operation
  identifiers, two nonces, and two receipts where the REKEY writes one.
\<close>

theorem redeem_then_issue_reaches_the_balances_of_a_rekey:
  assumes WF: "state_wf A C st"
      and BOUND: "compositional_total_supply st \<le> uint256_limit"
      and AD: "holding_admitted endpoint answers st sender time rekey"
      and KIND: "holding_operation rekey = TRUST_REKEY"
      and REDEEM: "redeem = rekey\<lparr>holding_operation_id := redeem_id,
                     holding_operation := TRUST_REDEEM, holding_counterparty := 0,
                     holding_amount := physical_balances st (holding_account rekey),
                     holding_nonce := redeem_nonce\<rparr>"
      and ISSUE: "issue = rekey\<lparr>holding_operation_id := issue_id,
                    holding_operation := TRUST_ISSUE,
                    holding_account := holding_counterparty rekey, holding_counterparty := 0,
                    holding_amount := physical_balances st (holding_account rekey),
                    holding_nonce := issue_nonce\<rparr>"
      and IDS: "\<exists>chain. redeem_id = holding_operation_id_derivation endpoint chain redeem"
               "\<exists>chain. issue_id = holding_operation_id_derivation endpoint chain issue"
               "holding_receipt_hashes st redeem_id = None"
               "holding_receipt_hashes st issue_id = None"
      and NONCES: "issue_nonce \<noteq> redeem_nonce"
               "(holding_authority_ref rekey, holding_authority_epoch rekey, redeem_nonce) \<notin>
                  holding_consumed_nonces st"
               "(holding_authority_ref rekey, holding_authority_epoch rekey, issue_nonce) \<notin>
                  holding_consumed_nonces st"
      and APPROVED: "consultation_applicable other_answers (holding_consultation TRUST_POLICY issue)"
               "consultation_applicable other_answers (holding_consultation TRUST_IDENTITY issue)"
  shows "holding_admitted endpoint other_answers st sender time redeem"
    and "holding_admitted endpoint other_answers (holding_success_state st redeem redeem_witness)
           sender time issue"
    and "physical_balances
           (holding_success_state (holding_success_state st redeem redeem_witness) issue
              issue_witness) =
         physical_balances (holding_success_state st rekey witness)"
    and "compositional_total_supply
           (holding_success_state (holding_success_state st redeem redeem_witness) issue
              issue_witness) =
         compositional_total_supply (holding_success_state st rekey witness)"
proof -
  let ?old = "holding_account rekey"
  let ?new = "holding_counterparty rekey"
  let ?b = "physical_balances st ?old"
  let ?mid = "holding_success_state st redeem redeem_witness"
  have CLEAR: "\<not> restriction_flags st ?old \<and> \<not> restriction_flags st ?new \<and>
               ?new \<noteq> 0 \<and> ?new \<noteq> ?old \<and> holding_amount rekey \<le> ?b"
    using rekey_requires_a_clear_account[OF AD KIND] by simp
  have CAP: "ordinary_available st ?old = ?b"
    using rekey_moves_only_ordinary_capacity[OF AD KIND] by simp
  have FIELDS: "holding_reference_commitment rekey \<noteq> 0 \<and> ?old \<noteq> 0 \<and> 0 < holding_amount rekey"
    using AD by (simp add: holding_admitted_def holding_field_rules_def)
  have POS: "0 < ?b" using CLEAR FIELDS by simp
  have REST: "holding_authorized st sender rekey \<and> holding_current_dependency st rekey \<and>
              holding_in_window time rekey"
    using AD by (simp add: holding_admitted_def)
  have BAL: "balance_wf A st" using WF by (simp add: state_wf_def accounting_state_wf_def)
  have WITHIN: "?b \<le> compositional_total_supply st" by (rule balances_bounded_by_supply[OF BAL])
  have DOMAIN: "holding_domain rekey = trust_domain_v3"
    using admitted_holding_carries_the_domain_and_a_derived_identifier[OF AD] by simp
  have REDEEM_IDENTIFIED: "holding_request_identified endpoint redeem"
    using IDS(1) DOMAIN REDEEM by (simp add: holding_request_identified_def)
  have ISSUE_IDENTIFIED: "holding_request_identified endpoint issue"
    using IDS(2) DOMAIN ISSUE by (simp add: holding_request_identified_def)
  have APART: "issue_id \<noteq> redeem_id"
  proof
    assume SAME: "issue_id = redeem_id"
    obtain redeem_chain where C1:
        "redeem_id = holding_operation_id_derivation endpoint redeem_chain redeem"
      using IDS(1) by blast
    obtain issue_chain where C2:
        "issue_id = holding_operation_id_derivation endpoint issue_chain issue"
      using IDS(2) by blast
    have "holding_request_words (issue\<lparr>holding_operation_id := 0\<rparr>) =
          holding_request_words (redeem\<lparr>holding_operation_id := 0\<rparr>)"
      using C1 C2 SAME
        holding_operation_id_derivation_eq_iff[of endpoint issue_chain issue endpoint redeem_chain redeem]
      by simp
    then show False using ISSUE REDEEM by (simp add: holding_request_words_def)
  qed
  show FIRST: "holding_admitted endpoint other_answers st sender time redeem"
    using REDEEM_IDENTIFIED REDEEM CLEAR CAP FIELDS POS REST IDS(3,4) NONCES
    by (simp add: holding_admitted_def holding_field_rules_def holding_state_rules_def
        holding_fresh_def holding_nonce_key_def holding_authorized_def
        holding_current_dependency_def holding_in_window_def holding_consultations_def)
  have MIDBAL: "physical_balances ?mid = (physical_balances st)(?old := 0)"
    and MIDSUPPLY: "compositional_total_supply ?mid = compositional_total_supply st - ?b"
    using REDEEM by (simp_all add: holding_success_exact_effects)
  have MIDFRAME: "restriction_flags ?mid = restriction_flags st \<and>
                  issuer_authorities ?mid = issuer_authorities st \<and>
                  dependency_root ?mid = dependency_root st \<and>
                  dependency_epoch ?mid = dependency_epoch st"
    using holding_success_regulatory_frame[of st redeem redeem_witness] by simp
  have MIDKEYS: "holding_receipt_hashes ?mid issue_id = None \<and>
                 (holding_authority_ref rekey, holding_authority_epoch rekey, issue_nonce) \<notin>
                   holding_consumed_nonces ?mid"
    using REDEEM APART IDS(4) NONCES
    by (simp add: holding_success_exact_effects holding_nonce_key_def)
  show SECOND: "holding_admitted endpoint other_answers ?mid sender time issue"
    using ISSUE_IDENTIFIED ISSUE CLEAR FIELDS POS REST MIDFRAME MIDKEYS MIDSUPPLY WITHIN BOUND
      APPROVED
    by (simp add: holding_admitted_def holding_field_rules_def holding_state_rules_def
        holding_fresh_def holding_nonce_key_def holding_authorized_def
        issuer_authority_admits_def holding_current_dependency_def holding_in_window_def
        holding_consultations_def)
  show "physical_balances (holding_success_state ?mid issue issue_witness) =
        physical_balances (holding_success_state st rekey witness)"
    using ISSUE KIND CLEAR MIDBAL
    by (auto simp: holding_success_exact_effects move_balance_def fun_eq_iff)
  show "compositional_total_supply (holding_success_state ?mid issue issue_witness) =
        compositional_total_supply (holding_success_state st rekey witness)"
    using ISSUE KIND MIDSUPPLY WITHIN by (simp add: holding_success_exact_effects)
qed

text \<open>The strict answers of a holder map are a sound holder judgment.  They refuse a
  REKEY between accounts of two holders, and they approve both consultations of an ISSUE,
  which are not same-holder judgments.\<close>

theorem sound_holder_judgment_refuses_the_rekey_and_approves_the_issue:
  assumes KIND: "holding_operation rekey = TRUST_REKEY"
      and OTHER: "holder_of (holding_counterparty rekey) \<noteq> holder_of (holding_account rekey)"
      and ISSUE: "holding_operation issue = TRUST_ISSUE"
  shows "identity_holder_judgment_sound holder_of (strict_holder_answers holder_of)"
    and "\<not> holding_admitted endpoint (strict_holder_answers holder_of) st sender time rekey"
    and "consultation_applicable (strict_holder_answers holder_of)
           (holding_consultation TRUST_POLICY issue)"
    and "consultation_applicable (strict_holder_answers holder_of)
           (holding_consultation TRUST_IDENTITY issue)"
proof -
  show SOUND: "identity_holder_judgment_sound holder_of (strict_holder_answers holder_of)"
    using strict_holder_answers_are_sound_and_complete[of holder_of "\<lambda>_. True"] by simp
  show "\<not> holding_admitted endpoint (strict_holder_answers holder_of) st sender time rekey"
  proof
    assume AD: "holding_admitted endpoint (strict_holder_answers holder_of) st sender time rekey"
    have "holder_of (holding_counterparty rekey) = holder_of (holding_account rekey)"
      by (rule rekey_same_holder_under_identity_guarantee[OF AD KIND SOUND])
    then show False using OTHER by simp
  qed
  show "consultation_applicable (strict_holder_answers holder_of)
          (holding_consultation TRUST_POLICY issue)"
    by (rule strict_holder_answers_approve_every_other_consultation)
       (simp add: holding_consultation_def)
  show "consultation_applicable (strict_holder_answers holder_of)
          (holding_consultation TRUST_IDENTITY issue)"
    by (rule strict_holder_answers_approve_every_other_consultation)
       (simp add: holding_consultation_def ISSUE holding_operation_code_def
          holder_judgment_operation_def)
qed

end
