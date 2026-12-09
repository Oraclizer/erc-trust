(*
  Typed controls of the wallet replacement (REKEY) of kernel version 3.

  A clean wallet is replaced by one operation.  A wallet that a regulatory
  effect holds is replaced by typed steps that one account sends: the effects
  are lifted, the wallet is replaced, and the effects are applied to the new
  wallet.  The controls are model statements; they do not decode a deployed
  contract, and the all-or-nothing execution of the steps in one transaction
  is a property of the calling account, not of this model.
*)

theory TRUST_Rekey_Controls
  imports TRUST_Kernel_V3_Controls
begin

section \<open>Replacement of a clean wallet, also when it is a declared prior holder\<close>

definition rekey_initial :: trust_compositional_state where
  "rekey_initial = rotate_issuer_authority (native_initial_state 1 2 1 1 v3_binding 0) 7 9 True"

definition rekey_seized :: trust_compositional_state where
  "rekey_seized =
     forward_success_state rekey_initial obstruction_seize (obstruction_witness obstruction_seize)"

definition rekey_request ::
  "nat \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command"
where
  "rekey_request n account counterparty amount =
     control_complete
       ((holding_request_body n TRUST_REKEY account amount)\<lparr>holding_counterparty := counterparty\<rparr>)"

definition rekey_done :: trust_compositional_state where
  "rekey_done =
     holding_success_state rekey_seized (rekey_request 31 1 3 1) (holding_receipt_witness 31)"

definition rekey_released :: trust_compositional_state where
  "rekey_released =
     reversal_success_state rekey_done (v3_release 3)
       (sc_reversal_witness rekey_done (v3_release 3))"

lemmas rekey_compute = rekey_initial_def rekey_seized_def rekey_request_def rekey_done_def
  rekey_released_def holding_compute

lemmas rekey_admission = holding_admission rekey_consultation_def holding_operation_code_def
  v3_identity_answers_def v3_holder_of_def holder_judgment_operation_def active_custodian_def

theorem rekey_initial_state_wf:
  "state_wf {1} {} rekey_initial"
  unfolding rekey_initial_def
  using native_initial_state_wf[of 1 2 1 1 v3_binding 0]
  by (simp add: issuer_authority_rotation_preserves_state_wf)

theorem rekey_seize_admitted:
 "forward_admitted rekey_initial 1 1 obstruction_seize (obstruction_witness obstruction_seize)"
 by (simp add: forward_admitted_def forward_shape_wf_def forward_fresh_def forward_nonce_key_def
   forward_authorized_def authority_admits_def forward_current_dependency_def forward_in_window_def
   within_window_def receipt_matches_forward_def transfer_shape_def no_disposition_commitments_def
   terminal_case_def open_case_def unbacked_available_def forward_external_commitment_def
   rekey_compute)

theorem rekey_seized_state_wf:
 "state_wf {1,2} {1} rekey_seized"
proof -
 note RESULT = seize_preserves_state_wf[OF rekey_initial_state_wf rekey_seize_admitted]
 show ?thesis using RESULT
   by (simp add: obstruction_seize_def rekey_seized_def insert_commute)
qed

text \<open>In the seized state account 2 is the custodian of the one active custody record and
  account 1 is its declared prior holder.\<close>

theorem rekey_seized_custodian_roles:
  "active_custodian rekey_seized 2 \<and> \<not> active_custodian rekey_seized 1 \<and>
   \<not> active_custodian rekey_seized 3 \<and> \<not> active_custodian rekey_seized 4 \<and>
   \<not> active_custodian rekey_seized 77"
  by (auto simp: active_custodian_def rekey_compute split: if_splits)

theorem rekey_control_admitted:
  "holding_admitted control_endpoint v3_identity_answers rekey_seized 9 1 (rekey_request 31 1 3 1)"
  using rekey_seized_custodian_roles
  by (simp add: holding_admission rekey_consultation_def holding_operation_code_def
      v3_identity_answers_def v3_holder_of_def holder_judgment_operation_def rekey_compute)

theorem rekey_control_values:
  "physical_balances rekey_seized 1 = 1 \<and> physical_balances rekey_seized 3 = 0 \<and>
   physical_balances rekey_done 1 = 0 \<and> physical_balances rekey_done 3 = 1 \<and>
   physical_balances rekey_done 2 = 1 \<and> custody_backing rekey_done 2 = 1 \<and>
   compositional_total_supply rekey_seized = 2 \<and> compositional_total_supply rekey_done = 2 \<and>
   holding_receipt_hashes rekey_done (holding_operation_id (rekey_request 31 1 3 1)) \<noteq> None \<and>
   custody_records rekey_done = custody_records rekey_seized \<and>
   case_records rekey_done = case_records rekey_seized \<and>
   action_records rekey_done = action_records rekey_seized \<and>
   frozen_targets rekey_done = frozen_targets rekey_seized \<and>
   restriction_flags rekey_done = restriction_flags rekey_seized \<and>
   compositional_receipts rekey_done = compositional_receipts rekey_seized \<and>
   compositional_consumed_nonces rekey_done = compositional_consumed_nonces rekey_seized"
  by (simp add: rekey_compute)

theorem rekey_control_state_wf:
  "state_wf {1,2,3} {1} rekey_done"
proof -
  note P = holding_preserves_state_wf[OF rekey_seized_state_wf rekey_control_admitted,
      of "holding_receipt_witness 31"]
  show ?thesis unfolding rekey_done_def
    by (rule state_wf_expands_support[OF P])
       (simp_all add: rekey_request_def holding_request_compute holding_support_def)
qed

theorem rekey_control_keeps_ownership:
  "v3_holder_of (holding_counterparty (rekey_request 31 1 3 1)) =
   v3_holder_of (holding_account (rekey_request 31 1 3 1))"
proof -
  have KIND: "holding_operation (rekey_request 31 1 3 1) = TRUST_REKEY"
    by (simp add: rekey_request_def holding_request_compute)
  show ?thesis
    by (rule rekey_same_holder_under_identity_guarantee[OF rekey_control_admitted KIND])
       (rule v3_identity_answers_are_a_sound_holder_judgment)
qed

text \<open>The theorem about one holding operation applies to the control replacement: the
  replacement lowers the balance of account 1 and raises the balance of account 3, and under
  the sound answers of the control the two accounts have one holder.\<close>

theorem rekey_control_moves_no_tokens_between_holders:
  "physical_balances rekey_done 1 < physical_balances rekey_seized 1 \<and>
   physical_balances rekey_seized 3 < physical_balances rekey_done 3 \<and>
   v3_holder_of 3 = v3_holder_of 1"
proof -
  have DOWN: "physical_balances
      (holding_success_state rekey_seized (rekey_request 31 1 3 1) (holding_receipt_witness 31)) 1 <
    physical_balances rekey_seized 1"
    using rekey_control_values by (simp add: rekey_done_def)
  have UP: "physical_balances rekey_seized 3 <
    physical_balances
      (holding_success_state rekey_seized (rekey_request 31 1 3 1) (holding_receipt_witness 31)) 3"
    using rekey_control_values by (simp add: rekey_done_def)
  have SAME: "v3_holder_of 3 = v3_holder_of 1"
    by (rule holding_moves_no_tokens_between_holders[where holder_of = v3_holder_of,
          OF rekey_control_admitted _ DOWN UP])
       (rule v3_identity_answers_are_a_sound_holder_judgment)
  show ?thesis using DOWN UP SAME by (simp add: rekey_done_def)
qed

text \<open>Account 1 is the declared prior holder of the open custody case.  Its replacement is
  admitted, the case and its custody record stay as they were, and the seized token reaches
  the new wallet through a RELEASE whose destination is the new wallet.\<close>

theorem release_after_rekey_control_admitted:
  "reversal_admitted rekey_done 1 1 (v3_release 3) (sc_reversal_witness rekey_done (v3_release 3))"
  by (simp add: reversal_control_admission rekey_compute record_at_def)

theorem linked_seize_rekey_release_control:
  "linked_run control_endpoint rekey_initial
     [sc_forward_step rekey_initial obstruction_seize,
      sc_holding_step rekey_seized (rekey_request 31 1 3 1) (holding_receipt_witness 31),
      sc_reverse_step rekey_done (v3_release 3)] rekey_released"
  using forward_control_is_model_step[OF rekey_seize_admitted]
    holding_control_is_model_step[OF rekey_control_admitted, of "holding_receipt_witness 31"]
    reversal_control_is_model_step[OF release_after_rekey_control_admitted]
  by (simp add: sc_forward_step_def sc_holding_step_def sc_reverse_step_def rekey_seized_def
      rekey_done_def rekey_released_def)

theorem rekey_then_release_control_values:
  "physical_balances rekey_released 3 = 2 \<and> physical_balances rekey_released 1 = 0 \<and>
   physical_balances rekey_released 2 = 0 \<and> custody_backing rekey_released 2 = 0 \<and>
   compositional_total_supply rekey_released = 2 \<and>
   abstract_subject (record_at rekey_released 1) = 1 \<and> terminal_case rekey_released 1"
  by (simp add: rekey_compute record_at_def terminal_case_def)

theorem rekey_then_release_control_state_wf:
  "\<exists>A C. {1} \<subseteq> A \<and> state_wf A C rekey_released"
  using linked_run_preserves_state_wf[OF rekey_initial_state_wf linked_seize_rekey_release_control]
  by blast

section \<open>The whole balance moves, and the receipt names the amount moved\<close>

text \<open>The wallet holds two tokens and the request names one: the request amount is a lower
  bound.  Both tokens move, and the receipt carries two as its amount, the two balances
  before and after, and an unchanged total supply.\<close>

definition rekey_whole_balance_done :: trust_compositional_state where
  "rekey_whole_balance_done =
     holding_success_state rekey_initial (rekey_request 33 1 3 1) (holding_receipt_witness 33)"

definition rekey_whole_balance_receipt :: trust_holding_receipt where
  "rekey_whole_balance_receipt =
     holding_receipt_of rekey_initial (rekey_request 33 1 3 1) (holding_receipt_witness 33)"

theorem whole_balance_replacement_control:
  "physical_balances rekey_initial 1 = 2 \<and> holding_amount (rekey_request 33 1 3 1) = 1 \<and>
   holding_admitted control_endpoint v3_identity_answers rekey_initial 9 1 (rekey_request 33 1 3 1) \<and>
   \<not> holding_admitted control_endpoint v3_identity_answers rekey_initial 9 1 (rekey_request 33 1 3 3) \<and>
   physical_balances rekey_whole_balance_done 1 = 0 \<and>
   physical_balances rekey_whole_balance_done 3 = 2 \<and>
   compositional_total_supply rekey_whole_balance_done = 2"
  by (simp add: rekey_admission rekey_whole_balance_done_def rekey_compute)

theorem whole_balance_replacement_receipt_values:
  "holding_receipt_operation rekey_whole_balance_receipt = 2 \<and>
   holding_receipt_account rekey_whole_balance_receipt = 1 \<and>
   holding_receipt_counterparty rekey_whole_balance_receipt = 3 \<and>
   holding_receipt_amount rekey_whole_balance_receipt = 2 \<and>
   holding_receipt_assessment_evidence rekey_whole_balance_receipt = 33 \<and>
   holding_receipt_account_balance_before rekey_whole_balance_receipt = 2 \<and>
   holding_receipt_account_balance_after rekey_whole_balance_receipt = 0 \<and>
   holding_receipt_counterparty_balance_before rekey_whole_balance_receipt = 0 \<and>
   holding_receipt_counterparty_balance_after rekey_whole_balance_receipt = 2 \<and>
   holding_receipt_total_supply_before rekey_whole_balance_receipt = 2 \<and>
   holding_receipt_total_supply_after rekey_whole_balance_receipt = 2 \<and>
   holding_receipt_hashes rekey_whole_balance_done (holding_operation_id (rekey_request 33 1 3 1)) =
     Some (holding_receipt_hash rekey_whole_balance_receipt)"
  by (simp add: rekey_whole_balance_receipt_def rekey_whole_balance_done_def holding_receipt_of_def
      holding_moved_amount_def holding_counterparty_balance_def Let_def rekey_compute)

section \<open>Requests the rules refuse\<close>

text \<open>Every refused request stands next to an admitted one that differs from it in one
  respect: the counterparty, the amount, the answer of the IDENTITY dependency, the
  counterparty field of an ISSUE, or the holding nonce.\<close>

theorem rekey_rejection_controls:
  "holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 31 1 3 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 31 1 0 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 31 1 1 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 31 1 3 2) \<and>
   holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 31 1 4 1) \<and>
   \<not> holding_admitted control_endpoint v3_identity_answers rekey_seized 9 1 (rekey_request 31 1 4 1) \<and>
   holding_admitted control_endpoint v3_identity_answers rekey_seized 9 1
     (holding_request 37 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint v3_identity_answers rekey_seized 9 1
       (control_complete ((holding_request_body 37 TRUST_ISSUE 3 5)\<lparr>holding_counterparty := 4\<rparr>))"
  using rekey_seized_custodian_roles
  by (simp add: holding_admission rekey_consultation_def holding_operation_code_def
      v3_identity_answers_def v3_holder_of_def holder_judgment_operation_def rekey_compute)

text \<open>After the replacement the new wallet can be replaced in turn under a fresh nonce; the
  same replacement under the consumed nonce is refused.\<close>

theorem rekey_replay_control_rejected:
  "holding_admitted control_endpoint v3_identity_answers rekey_done 9 1 (rekey_request 39 3 1 1) \<and>
   \<not> holding_admitted control_endpoint v3_identity_answers rekey_done 9 1 (rekey_request 31 3 1 1)"
proof -
  have ROLE: "\<not> active_custodian rekey_done 3 \<and> \<not> active_custodian rekey_done 1"
    unfolding rekey_done_def
    using rekey_seized_custodian_roles by (simp add: holding_operation_keeps_the_custodian_role)
  show ?thesis
    using ROLE
    by (simp add: holding_admission rekey_consultation_def holding_operation_code_def
        v3_identity_answers_def v3_holder_of_def holder_judgment_operation_def rekey_compute)
qed

section \<open>The role rules\<close>

text \<open>The account of a REKEY is not the endpoint: the same request, completed for each
  endpoint, is admitted on an endpoint at another address and refused on the endpoint whose
  address is the account.\<close>

theorem rekey_of_the_endpoint_account_control_rejected:
  "holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 31 1 3 1) \<and>
   \<not> holding_admitted 1 approving_answers rekey_seized 9 1
       (complete_holding_request 1 1
          ((holding_request_body 31 TRUST_REKEY 1 1)\<lparr>holding_counterparty := 3\<rparr>))"
  using rekey_seized_custodian_roles
  by (simp add: holding_admission rekey_consultation_def holding_operation_code_def rekey_compute)

text \<open>Account 2 is the custodian of the open case; its whole balance is custody backing.
  Its replacement is refused.  It stays refused when only the custody backing is cleared,
  because the account is still the custodian of an active custody record, and when only
  the custody record is removed, because the account still carries custody backing.  It is
  admitted when both are cleared: the role rule and the state rule are separate rules.\<close>

definition rekey_seized_without_backing :: trust_compositional_state where
  "rekey_seized_without_backing =
     rekey_seized\<lparr>custody_backing := (custody_backing rekey_seized)(2 := 0)\<rparr>"

definition rekey_seized_without_record :: trust_compositional_state where
  "rekey_seized_without_record = rekey_seized\<lparr>custody_records := (\<lambda>_. None)\<rparr>"

definition rekey_seized_without_either :: trust_compositional_state where
  "rekey_seized_without_either =
     rekey_seized\<lparr>custody_backing := (custody_backing rekey_seized)(2 := 0),
       custody_records := (\<lambda>_. None)\<rparr>"

theorem rekey_of_a_custodian_control_rejected:
  "custody_backing rekey_seized 2 = 1 \<and> physical_balances rekey_seized 2 = 1 \<and>
   \<not> holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 32 2 3 1) \<and>
   custody_backing rekey_seized_without_backing 2 = 0 \<and>
   active_custodian rekey_seized_without_backing 2 \<and>
   \<not> holding_admitted control_endpoint approving_answers rekey_seized_without_backing 9 1
       (rekey_request 32 2 3 1) \<and>
   \<not> active_custodian rekey_seized_without_record 2 \<and>
   \<not> holding_admitted control_endpoint approving_answers rekey_seized_without_record 9 1
       (rekey_request 32 2 3 1) \<and>
   holding_admitted control_endpoint approving_answers rekey_seized_without_either 9 1
     (rekey_request 32 2 3 1)"
proof -
  have ROLE1: "active_custodian rekey_seized_without_backing 2"
    using rekey_seized_custodian_roles
    by (simp add: active_custodian_def rekey_seized_without_backing_def)
  have ROLE2: "\<not> active_custodian rekey_seized_without_record 2"
    by (simp add: active_custodian_def rekey_seized_without_record_def)
  have ROLE3: "\<not> active_custodian rekey_seized_without_either 2"
    by (simp add: active_custodian_def rekey_seized_without_either_def)
  have NEWROLE: "\<not> active_custodian rekey_seized_without_backing 3 \<and>
                 \<not> active_custodian rekey_seized_without_record 3 \<and>
                 \<not> active_custodian rekey_seized_without_either 3"
    using rekey_seized_custodian_roles
    by (simp add: active_custodian_def rekey_seized_without_backing_def
        rekey_seized_without_record_def rekey_seized_without_either_def)
  show ?thesis
    using rekey_seized_custodian_roles ROLE1 ROLE2 ROLE3 NEWROLE
    by (simp add: holding_admission rekey_consultation_def holding_operation_code_def
        rekey_seized_without_backing_def rekey_seized_without_record_def
        rekey_seized_without_either_def rekey_compute)
qed

text \<open>In a well-formed state the two rules overlap: the custodian of the control case has
  custody backing, as the general theorem says.\<close>

theorem rekey_seized_custodian_has_custody_backing:
  "0 < custody_backing rekey_seized 2"
  using active_custodian_has_custody_backing_in_a_well_formed_state[OF rekey_seized_state_wf]
    rekey_seized_custodian_roles
  by blast

definition unjudged_initial :: trust_compositional_state where
  "unjudged_initial = rotate_issuer_authority obstruction_initial 7 9 True"

definition judged_initial :: trust_compositional_state where
  "judged_initial = rotate_issuer_authority v3_initial 7 9 True"

text \<open>The same request on two endpoints that differ only in whether the IDENTITY binding
  recorded that its dependency judges holders; the answers approve everything on both.\<close>

theorem rekey_needs_a_holder_judging_binding_control:
  "\<not> holding_admitted control_endpoint approving_answers unjudged_initial 9 1 (rekey_request 38 1 3 1) \<and>
   holding_admitted control_endpoint approving_answers judged_initial 9 1 (rekey_request 38 1 3 1)"
  by (simp add: holding_admission rekey_consultation_def holding_operation_code_def
      active_custodian_def unjudged_initial_def judged_initial_def rekey_compute)

section \<open>The completeness of the holder judgment and the release after a replacement\<close>

text \<open>The control answers are a sound holder judgment and complete about the replaced
  wallet 1, and the RELEASE of the control run is approved by them after the REKEY.\<close>

theorem v3_identity_answers_keep_the_retired_wallet:
  "identity_holder_judgment_keeps_retired v3_holder_of (\<lambda>_. True) v3_identity_answers 1"
  by (simp add: identity_holder_judgment_keeps_retired_def v3_identity_answers_def
      consultation_applicable_def)

text \<open>The completeness assumption speaks of the replaced wallet only.  Answers that refuse
  the same-holder judgment from account 3 to account 1, two accounts of one holder, are still
  sound, and still complete about the replaced wallet 1.\<close>

definition narrow_identity_answers :: trust_dependency_answers where
  "narrow_identity_answers consultation =
     (if consultation_subject consultation = 3 \<and> consultation_destination consultation = 1
      then Dependency_Rejected else v3_identity_answers consultation)"

theorem completeness_about_the_replaced_wallet_reads_no_other_subject:
  "identity_holder_judgment_sound v3_holder_of narrow_identity_answers \<and>
   identity_holder_judgment_keeps_retired v3_holder_of (\<lambda>_. True) narrow_identity_answers 1 \<and>
   v3_holder_of 3 = v3_holder_of 1 \<and>
   \<not> consultation_applicable narrow_identity_answers
       \<lparr>consultation_kind = TRUST_IDENTITY,
        consultation_operation = reversal_operation_code TRUST_RELEASE,
        consultation_subject = 3, consultation_destination = 1, consultation_amount = 1\<rparr>"
  by (auto simp: identity_holder_judgment_sound_def identity_holder_judgment_keeps_retired_def
      narrow_identity_answers_def v3_identity_answers_def consultation_applicable_def
      v3_holder_of_def reversal_operation_code_def holder_judgment_operation_def
      split: if_splits)

theorem release_after_rekey_control_is_approved_by_identity:
  "consultation_applicable v3_identity_answers
     (release_consultation TRUST_IDENTITY (v3_release 3) (record_at rekey_done 1)
        (the (custody_records rekey_done 1)))"
  by (simp add: consultation_applicable_def v3_identity_answers_def v3_holder_of_def
      release_consultation_def release_effective_destination_def reversal_operation_code_def
      holder_judgment_operation_def rekey_compute record_at_def)

text \<open>The general theorem applied to the control run: its premises hold for the seized
  state, the control replacement, and the control release.\<close>

theorem rekey_then_release_control_follows_from_the_general_theorem:
  "reversal_admissible rekey_done (v3_release 3) \<and>
   consultation_applicable v3_identity_answers
     (release_consultation TRUST_IDENTITY (v3_release 3) (record_at rekey_seized 1)
        (the (custody_records rekey_seized 1))) \<and>
   physical_balances rekey_released 3 =
     physical_balances rekey_seized 3 + physical_balances rekey_seized 1 +
       custody_amount (the (custody_records rekey_seized 1)) \<and>
   physical_balances rekey_released 1 = 0"
proof -
  have KIND: "holding_operation (rekey_request 31 1 3 1) = TRUST_REKEY"
    by (simp add: rekey_request_def holding_request_compute)
  have RELEASE: "reversal_kind (v3_release 3) = TRUST_RELEASE"
    by (simp add: v3_compute)
  have DEST: "reversal_destination (v3_release 3) = holding_counterparty (rekey_request 31 1 3 1)"
    by (simp add: rekey_request_def holding_request_compute v3_compute)
  have REC: "reversal_original rekey_seized (v3_release 3) = Some (record_at rekey_seized 1)"
    by (simp add: reversal_original_def record_at_def rekey_compute)
  have CUREC: "custody_records rekey_seized (abstract_case (record_at rekey_seized 1)) =
               Some (the (custody_records rekey_seized 1))"
    by (simp add: record_at_def rekey_compute)
  have PRIOR: "custody_prior_holder (the (custody_records rekey_seized 1)) =
               holding_account (rekey_request 31 1 3 1)"
    by (simp add: rekey_compute)
  have BASE: "reversal_admissible rekey_seized ((v3_release 3)\<lparr>reversal_destination := 0\<rparr>)"
    by (simp add: reversal_control_admission rekey_compute record_at_def)
  have COMPLETE: "identity_holder_judgment_keeps_retired v3_holder_of (\<lambda>_. True) v3_identity_answers
      (holding_account (rekey_request 31 1 3 1))"
    using v3_identity_answers_keep_the_retired_wallet
    by (simp add: rekey_request_def holding_request_compute)
  note G = rekey_then_release_reaches_new_wallet[OF rekey_seized_state_wf rekey_control_admitted
      KIND RELEASE DEST REC CUREC PRIOR BASE v3_identity_answers_are_a_sound_holder_judgment
      COMPLETE TrueI]
  have A1: "reversal_admissible rekey_done (v3_release 3)"
    unfolding rekey_done_def by (rule G(1))
  have A2: "consultation_applicable v3_identity_answers
     (release_consultation TRUST_IDENTITY (v3_release 3) (record_at rekey_seized 1)
        (the (custody_records rekey_seized 1)))"
    by (rule G(2))
  have NEW: "holding_counterparty (rekey_request 31 1 3 1) = 3"
    and OLD: "holding_account (rekey_request 31 1 3 1) = 1"
    by (simp_all add: rekey_request_def holding_request_compute)
  have A3: "physical_balances rekey_released 3 =
     physical_balances rekey_seized 3 + physical_balances rekey_seized 1 +
       custody_amount (the (custody_records rekey_seized 1))"
    unfolding rekey_released_def rekey_done_def
    using G(3)[of "holding_receipt_witness 31"
        "sc_reversal_witness (holding_success_state rekey_seized (rekey_request 31 1 3 1)
           (holding_receipt_witness 31)) (v3_release 3)"] NEW OLD
    by simp
  have A4: "physical_balances rekey_released 1 = 0"
    unfolding rekey_released_def rekey_done_def
    using G(4)[of "holding_receipt_witness 31"
        "sc_reversal_witness (holding_success_state rekey_seized (rekey_request 31 1 3 1)
           (holding_receipt_witness 31)) (v3_release 3)"] OLD
    by simp
  show ?thesis using A1 A2 A3 A4 by simp
qed

text \<open>The completeness assumption is used: answers that are a sound same-holder judgment
  and forget the replaced wallet are not complete, and they refuse the consultation of the
  release to the new wallet.\<close>

definition forgetful_identity_answers :: trust_dependency_answers where
  "forgetful_identity_answers consultation =
     (if consultation_subject consultation = 1 \<or> consultation_destination consultation = 1
      then Dependency_Rejected else v3_identity_answers consultation)"

theorem sound_judgment_that_forgets_the_retired_wallet_blocks_the_release:
  "identity_holder_judgment_sound v3_holder_of forgetful_identity_answers"
  "\<not> identity_holder_judgment_keeps_retired v3_holder_of (\<lambda>_. True) forgetful_identity_answers 1"
  "\<not> consultation_applicable forgetful_identity_answers
       (release_consultation TRUST_IDENTITY (v3_release 3) (record_at rekey_done 1)
          (the (custody_records rekey_done 1)))"
proof -
  show "identity_holder_judgment_sound v3_holder_of forgetful_identity_answers"
    by (auto simp: identity_holder_judgment_sound_def forgetful_identity_answers_def
        v3_identity_answers_def consultation_applicable_def split: if_splits)
  let ?c = "\<lparr>consultation_kind = TRUST_IDENTITY,
             consultation_operation = reversal_operation_code TRUST_RELEASE,
             consultation_subject = 1, consultation_destination = 3, consultation_amount = 1\<rparr>"
  have PREMISE: "consultation_kind ?c = TRUST_IDENTITY \<and>
                 holder_judgment_operation (consultation_operation ?c) \<and>
                 consultation_subject ?c = 1 \<and>
                 v3_holder_of (consultation_destination ?c) = v3_holder_of 1"
    by (simp add: reversal_operation_code_def holder_judgment_operation_def v3_holder_of_def)
  have DENIED: "\<not> consultation_applicable forgetful_identity_answers ?c"
    by (simp add: consultation_applicable_def forgetful_identity_answers_def)
  show "\<not> identity_holder_judgment_keeps_retired v3_holder_of (\<lambda>_. True) forgetful_identity_answers 1"
    using PREMISE DENIED unfolding identity_holder_judgment_keeps_retired_def by blast
  show "\<not> consultation_applicable forgetful_identity_answers
       (release_consultation TRUST_IDENTITY (v3_release 3) (record_at rekey_done 1)
          (the (custody_records rekey_done 1)))"
    by (simp add: consultation_applicable_def forgetful_identity_answers_def
        release_consultation_def rekey_compute record_at_def)
qed

text \<open>The role rules on the new wallet.  The replacement of account 1 by account 2, the
  custodian of the open case, and by the address of the endpoint are refused even under
  answers that approve every consultation, while the same request into account 3 is
  admitted: a RELEASE names no custodian as its destination, so a new wallet that is the
  custodian could not receive the seized token, and tokens moved into the endpoint could
  not be moved out by a replacement.  After the release to the declared prior holder closes
  the case, account 2 is no longer the custodian of an active custody record, and the
  replacement into it is admitted: the rule reads the active custody records only.\<close>

definition rekey_released_to_the_prior_holder :: trust_compositional_state where
  "rekey_released_to_the_prior_holder =
     reversal_success_state rekey_seized (v3_release 0)
       (sc_reversal_witness rekey_seized (v3_release 0))"

lemmas custodian_wallet_compute = rekey_released_to_the_prior_holder_def rekey_compute

theorem rekey_into_the_endpoint_or_the_custodian_control_rejected:
  "holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 35 1 3 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 35 1 2 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 35 1 77 1)"
  using rekey_seized_custodian_roles
  by (simp add: holding_admission rekey_consultation_def holding_operation_code_def rekey_compute)

theorem rekey_into_the_former_custodian_after_the_release_control:
  "reversal_admitted rekey_seized 1 1 (v3_release 0)
     (sc_reversal_witness rekey_seized (v3_release 0)) \<and>
   custody_backing rekey_released_to_the_prior_holder 2 = 0 \<and>
   physical_balances rekey_released_to_the_prior_holder 1 = 2 \<and>
   \<not> holding_admitted control_endpoint approving_answers rekey_seized 9 1
       (rekey_request 36 1 2 1) \<and>
   holding_admitted control_endpoint approving_answers rekey_released_to_the_prior_holder 9 1
     (rekey_request 36 1 2 1)"
proof -
  have ROLES: "\<not> active_custodian rekey_released_to_the_prior_holder 1 \<and>
               \<not> active_custodian rekey_released_to_the_prior_holder 2"
    by (auto simp: active_custodian_def custodian_wallet_compute record_at_def split: if_splits)
  show ?thesis
    using ROLES rekey_seized_custodian_roles
    by (simp add: holding_admission rekey_consultation_def holding_operation_code_def
        reversal_control_admission custodian_wallet_compute record_at_def)
qed

section \<open>A transfer into the old wallet after the request was prepared\<close>

text \<open>Account 4 holds five tokens and sends one to the old wallet.  The request names two,
  the balance of the old wallet before the transfer.  It is admitted before and after the
  transfer; after it the request amount no longer equals the balance, three tokens move,
  and the receipt carries three.\<close>

definition rekey_funded :: trust_compositional_state where
  "rekey_funded =
     holding_success_state rekey_initial (holding_request 34 TRUST_ISSUE 4 5)
       (holding_receipt_witness 34)"

definition rekey_after_deposit :: trust_compositional_state where
  "rekey_after_deposit = ordinary_transfer_state rekey_funded 4 1 1"

lemmas deposit_compute = rekey_funded_def rekey_after_deposit_def ordinary_transfer_state_def
  ordinary_transfer_allowed_def rekey_compute

theorem rekey_after_a_transfer_into_the_old_wallet_control:
  "holding_admitted control_endpoint v3_identity_answers rekey_initial 9 1
     (holding_request 34 TRUST_ISSUE 4 5) \<and>
   holding_admitted control_endpoint v3_identity_answers rekey_funded 9 1 (rekey_request 33 1 3 2) \<and>
   holding_amount (rekey_request 33 1 3 2) = physical_balances rekey_funded 1 \<and>
   ordinary_transfer_allowed rekey_funded 4 1 1 \<and>
   holding_admitted control_endpoint v3_identity_answers rekey_after_deposit 9 1
     (rekey_request 33 1 3 2) \<and>
   holding_amount (rekey_request 33 1 3 2) \<noteq> physical_balances rekey_after_deposit 1 \<and>
   physical_balances
     (holding_success_state rekey_after_deposit (rekey_request 33 1 3 2)
        (holding_receipt_witness 33)) 3 = 3 \<and>
   holding_receipt_amount
     (holding_receipt_of rekey_after_deposit (rekey_request 33 1 3 2)
        (holding_receipt_witness 33)) = 3"
  by (simp add: rekey_admission deposit_compute holding_receipt_of_def holding_moved_amount_def
      holding_counterparty_balance_def Let_def)

section \<open>A redemption followed by an issuance\<close>

text \<open>Account 4 belongs to another holder than account 1.  The sound answers refuse the
  replacement of account 1 by account 4 and admit the redemption of account 1 followed by
  the issuance to account 4, which reaches the same balances.  The pair leaves two receipt
  hashes where the replacement leaves one.\<close>

definition redeem_then_issue_done :: trust_compositional_state where
  "redeem_then_issue_done =
     holding_success_state
       (holding_success_state rekey_seized (holding_request 71 TRUST_REDEEM 1 1)
          (holding_receipt_witness 71))
       (holding_request 72 TRUST_ISSUE 4 1) (holding_receipt_witness 72)"

theorem redeem_then_issue_control_reaches_another_holder:
  "v3_holder_of 4 \<noteq> v3_holder_of 1 \<and>
   holding_admitted control_endpoint approving_answers rekey_seized 9 1 (rekey_request 31 1 4 1) \<and>
   \<not> holding_admitted control_endpoint v3_identity_answers rekey_seized 9 1 (rekey_request 31 1 4 1) \<and>
   holding_admitted control_endpoint v3_identity_answers rekey_seized 9 1
     (holding_request 71 TRUST_REDEEM 1 1) \<and>
   holding_admitted control_endpoint v3_identity_answers
     (holding_success_state rekey_seized (holding_request 71 TRUST_REDEEM 1 1)
        (holding_receipt_witness 71)) 9 1 (holding_request 72 TRUST_ISSUE 4 1) \<and>
   physical_balances redeem_then_issue_done 4 = 1 \<and> physical_balances redeem_then_issue_done 1 = 0 \<and>
   compositional_total_supply redeem_then_issue_done = compositional_total_supply rekey_seized \<and>
   holding_receipt_hashes redeem_then_issue_done
     (holding_operation_id (holding_request 71 TRUST_REDEEM 1 1)) \<noteq> None \<and>
   holding_receipt_hashes redeem_then_issue_done
     (holding_operation_id (holding_request 72 TRUST_ISSUE 4 1)) \<noteq> None"
  using rekey_seized_custodian_roles
  by (simp add: holding_admission rekey_consultation_def holding_operation_code_def
      v3_identity_answers_def v3_holder_of_def holder_judgment_operation_def
      redeem_then_issue_done_def rekey_compute)

text \<open>The general theorem applied to the control: under the strict answers of the control
  holder map the replacement is refused and the pair is admitted and reaches the balances
  the replacement would have reached.\<close>

theorem redeem_then_issue_control_follows_from_the_general_theorem:
  "\<not> holding_admitted control_endpoint (strict_holder_answers v3_holder_of) rekey_seized 9 1
       (rekey_request 31 1 4 1) \<and>
   holding_admitted control_endpoint (strict_holder_answers v3_holder_of) rekey_seized 9 1
     (holding_request 71 TRUST_REDEEM 1 1) \<and>
   holding_admitted control_endpoint (strict_holder_answers v3_holder_of)
     (holding_success_state rekey_seized (holding_request 71 TRUST_REDEEM 1 1)
        (holding_receipt_witness 71)) 9 1 (holding_request 72 TRUST_ISSUE 4 1) \<and>
   physical_balances redeem_then_issue_done =
     physical_balances
       (holding_success_state rekey_seized (rekey_request 31 1 4 1) (holding_receipt_witness 31))"
proof -
  let ?rekey = "rekey_request 31 1 4 1"
  let ?redeem = "holding_request 71 TRUST_REDEEM 1 1"
  let ?issue = "holding_request 72 TRUST_ISSUE 4 1"
  have KIND: "holding_operation ?rekey = TRUST_REKEY"
    by (simp add: rekey_request_def holding_request_compute)
  have ISSUEKIND: "holding_operation ?issue = TRUST_ISSUE" by (simp add: holding_request_compute)
  have OTHER: "v3_holder_of (holding_counterparty ?rekey) \<noteq> v3_holder_of (holding_account ?rekey)"
    by (simp add: rekey_request_def holding_request_compute v3_holder_of_def)
  note STRICT = sound_holder_judgment_refuses_the_rekey_and_approves_the_issue[OF KIND OTHER ISSUEKIND]
  have AD: "holding_admitted control_endpoint approving_answers rekey_seized 9 1 ?rekey"
    using rekey_rejection_controls by simp
  have BOUND: "compositional_total_supply rekey_seized \<le> uint256_limit"
    by (simp add: rekey_compute uint256_limit_def)
  have REDEEM: "?redeem = ?rekey\<lparr>holding_operation_id := holding_operation_id ?redeem,
      holding_operation := TRUST_REDEEM, holding_counterparty := 0,
      holding_amount := physical_balances rekey_seized (holding_account ?rekey),
      holding_nonce := 71\<rparr>"
    by (simp add: rekey_compute complete_holding_request_def)
  have ISSUE: "?issue = ?rekey\<lparr>holding_operation_id := holding_operation_id ?issue,
      holding_operation := TRUST_ISSUE,
      holding_account := holding_counterparty ?rekey, holding_counterparty := 0,
      holding_amount := physical_balances rekey_seized (holding_account ?rekey),
      holding_nonce := 72\<rparr>"
    by (simp add: rekey_compute complete_holding_request_def)
  have IDS: "\<exists>chain. holding_operation_id ?redeem =
               holding_operation_id_derivation control_endpoint chain ?redeem"
    "\<exists>chain. holding_operation_id ?issue =
               holding_operation_id_derivation control_endpoint chain ?issue"
    "holding_receipt_hashes rekey_seized (holding_operation_id ?redeem) = None"
    "holding_receipt_hashes rekey_seized (holding_operation_id ?issue) = None"
    by (simp_all add: rekey_compute complete_holding_request_def
        holding_operation_id_derivation_ignores_the_identifier)
  have NONCES: "(72::nat) \<noteq> 71"
    "(holding_authority_ref ?rekey, holding_authority_epoch ?rekey, 71) \<notin>
       holding_consumed_nonces rekey_seized"
    "(holding_authority_ref ?rekey, holding_authority_epoch ?rekey, 72) \<notin>
       holding_consumed_nonces rekey_seized"
    by (simp_all add: rekey_compute)
  note G = redeem_then_issue_reaches_the_balances_of_a_rekey[OF rekey_seized_state_wf BOUND AD KIND
      REDEEM ISSUE IDS NONCES STRICT(3) STRICT(4)]
  have A1: "\<not> holding_admitted control_endpoint (strict_holder_answers v3_holder_of) rekey_seized 9 1
       ?rekey"
    by (rule STRICT(2))
  have A2: "holding_admitted control_endpoint (strict_holder_answers v3_holder_of) rekey_seized 9 1
       ?redeem"
    by (rule G(1))
  have A3: "holding_admitted control_endpoint (strict_holder_answers v3_holder_of)
       (holding_success_state rekey_seized ?redeem (holding_receipt_witness 71)) 9 1 ?issue"
    by (rule G(2))
  have A4: "physical_balances redeem_then_issue_done =
       physical_balances (holding_success_state rekey_seized ?rekey (holding_receipt_witness 31))"
    unfolding redeem_then_issue_done_def by (rule G(3))
  show ?thesis using A1 A2 A3 A4 by simp
qed

section \<open>A wallet that a regulatory effect holds\<close>

text \<open>Account 8 holds the regulatory authority and the issuer authority and sends every
  step.  The wallet is account 1 and the new wallet of the same holder is account 3.\<close>

definition composer_initial :: trust_compositional_state where
  "composer_initial = rotate_issuer_authority (native_initial_state 1 1 1 8 v3_binding 0) 7 8 True"

definition composer_step :: "trust_transaction_abstraction \<Rightarrow> trust_transaction_abstraction" where
  "composer_step step = step\<lparr>abstraction_sender := 8\<rparr>"

lemma composer_forward_is_model_step:
  assumes "forward_admitted st 8 1 cmd (obstruction_witness cmd)"
  shows "model_transaction_step endpoint (composer_step (sc_forward_step st cmd))"
  using assms
  by (simp add: composer_step_def sc_forward_step_def model_transaction_step_def
      expected_success_state_def)

lemma composer_reverse_is_model_step:
  assumes "reversal_admitted st 8 1 cmd (sc_reversal_witness st cmd)"
  shows "model_transaction_step endpoint (composer_step (sc_reverse_step st cmd))"
  using assms
  by (simp add: composer_step_def sc_reverse_step_def model_transaction_step_def
      expected_success_state_def)

lemma composer_holding_is_model_step:
  assumes "holding_admitted endpoint answers st 8 1 cmd"
  shows "model_transaction_step endpoint (composer_step (sc_holding_step st cmd w))"
  using assms
  by (auto simp: composer_step_def sc_holding_step_def model_transaction_step_def
      expected_holding_state_def)

theorem composer_initial_state_wf:
  "state_wf {1} {} composer_initial"
  unfolding composer_initial_def
  using native_initial_state_wf[of 1 1 1 8 v3_binding 0]
  by (simp add: issuer_authority_rotation_preserves_state_wf)

theorem composer_holds_both_authorities:
  "map_option authority_account (authorities composer_initial 1) = Some 8 \<and>
   map_option authority_account (issuer_authorities composer_initial 7) = Some 8"
  by (simp add: composer_initial_def native_initial_state_def rotate_issuer_authority_def)

definition procedure_frozen :: trust_compositional_state where
  "procedure_frozen =
     forward_success_state composer_initial (sc_freeze 1 2) (obstruction_witness (sc_freeze 1 2))"

definition procedure_restricted :: trust_compositional_state where
  "procedure_restricted =
     forward_success_state composer_initial (sc_restrict 1) (obstruction_witness (sc_restrict 1))"

definition procedure_unfrozen :: trust_compositional_state where
  "procedure_unfrozen =
     reversal_success_state procedure_frozen (sc_reverse 2 1 TRUST_UNFREEZE)
       (sc_reversal_witness procedure_frozen (sc_reverse 2 1 TRUST_UNFREEZE))"

definition procedure_rekeyed :: trust_compositional_state where
  "procedure_rekeyed =
     holding_success_state procedure_unfrozen (rekey_request 51 1 3 1) (holding_receipt_witness 51)"

definition procedure_refreeze :: trust_forward_command where
  "procedure_refreeze =
     (sc_freeze 3 2)\<lparr>forward_subject := 3, forward_source := 3, forward_case := 2\<rparr>"

definition procedure_done :: trust_compositional_state where
  "procedure_done =
     forward_success_state procedure_rekeyed procedure_refreeze (obstruction_witness procedure_refreeze)"

lemmas procedure_compute = unjudged_initial_def judged_initial_def composer_initial_def
  procedure_frozen_def procedure_restricted_def procedure_unfrozen_def procedure_rekeyed_def
  procedure_refreeze_def procedure_done_def rekey_compute

lemmas forward_overlay_admission = forward_admitted_def forward_shape_wf_def forward_fresh_def
  forward_nonce_key_def forward_authorized_def authority_admits_def forward_current_dependency_def
  forward_in_window_def within_window_def receipt_matches_forward_def overlay_shape_def
  no_disposition_commitments_def overlay_admissible_def terminal_case_def
  forward_external_commitment_def restrict_would_not_change_state_def

lemmas procedure_rekey_admission = holding_admission rekey_consultation_def
  holding_operation_code_def v3_identity_answers_def v3_holder_of_def
  holder_judgment_operation_def active_custodian_def empty_head_def

text \<open>The frozen wallet has a live FREEZE head and a frozen target.  The request stays
  refused when only one of the two is cleared and is admitted when both are; the same
  holds for the restriction flag and the live RESTRICT head of the restricted wallet.\<close>

theorem rekey_of_an_encumbered_wallet_controls_rejected:
  "frozen_targets procedure_frozen 1 = 2 \<and>
   head_action (freeze_heads procedure_frozen 1) \<noteq> None \<and>
   \<not> holding_admitted control_endpoint approving_answers procedure_frozen 8 1 (rekey_request 52 1 3 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers
       (procedure_frozen\<lparr>frozen_targets := (frozen_targets procedure_frozen)(1 := 0)\<rparr>) 8 1
       (rekey_request 52 1 3 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers
       (procedure_frozen\<lparr>freeze_heads := (freeze_heads procedure_frozen)(1 := empty_head)\<rparr>) 8 1
       (rekey_request 52 1 3 1) \<and>
   holding_admitted control_endpoint approving_answers
       (procedure_frozen\<lparr>frozen_targets := (frozen_targets procedure_frozen)(1 := 0),
          freeze_heads := (freeze_heads procedure_frozen)(1 := empty_head)\<rparr>) 8 1
       (rekey_request 52 1 3 1) \<and>
   restriction_flags procedure_restricted 1 \<and>
   head_action (restriction_heads procedure_restricted 1) \<noteq> None \<and>
   \<not> holding_admitted control_endpoint approving_answers procedure_restricted 8 1 (rekey_request 53 1 3 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers
       (procedure_restricted\<lparr>restriction_flags :=
          (restriction_flags procedure_restricted)(1 := False)\<rparr>) 8 1
       (rekey_request 53 1 3 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers
       (procedure_restricted\<lparr>restriction_heads :=
          (restriction_heads procedure_restricted)(1 := empty_head)\<rparr>) 8 1
       (rekey_request 53 1 3 1) \<and>
   holding_admitted control_endpoint approving_answers
       (procedure_restricted\<lparr>restriction_flags :=
          (restriction_flags procedure_restricted)(1 := False),
          restriction_heads := (restriction_heads procedure_restricted)(1 := empty_head)\<rparr>) 8 1
       (rekey_request 53 1 3 1)"
  by (simp add: procedure_rekey_admission procedure_compute)

definition restricted_then_issued :: trust_compositional_state where
  "restricted_then_issued =
     holding_success_state procedure_restricted (holding_request 42 TRUST_ISSUE 3 5)
       (holding_receipt_witness 42)"

text \<open>The new wallet must carry no restriction: the same balance moves to the
  unrestricted account 4 and does not move to the restricted account 1.\<close>

theorem rekey_to_a_restricted_wallet_control_rejected:
  "holding_admitted control_endpoint approving_answers procedure_restricted 8 1
     (holding_request 42 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers restricted_then_issued 8 1
       (rekey_request 43 3 1 5) \<and>
   holding_admitted control_endpoint approving_answers restricted_then_issued 8 1
     (rekey_request 43 3 4 5)"
  by (simp add: procedure_rekey_admission restricted_then_issued_def procedure_compute)

text \<open>The new wallet must also carry no live RESTRICT head.  With only the restriction flag
  of account 1 cleared the replacement into it stays refused, with only its head cleared it
  stays refused, and with both cleared it is admitted.\<close>

theorem rekey_to_a_wallet_with_a_live_restriction_head_controls_rejected:
  "head_action (restriction_heads restricted_then_issued 1) \<noteq> None \<and>
   \<not> holding_admitted control_endpoint approving_answers
       (restricted_then_issued\<lparr>restriction_flags :=
          (restriction_flags restricted_then_issued)(1 := False)\<rparr>) 8 1
       (rekey_request 43 3 1 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers
       (restricted_then_issued\<lparr>restriction_heads :=
          (restriction_heads restricted_then_issued)(1 := empty_head)\<rparr>) 8 1
       (rekey_request 43 3 1 5) \<and>
   holding_admitted control_endpoint approving_answers
       (restricted_then_issued\<lparr>restriction_flags :=
          (restriction_flags restricted_then_issued)(1 := False),
          restriction_heads := (restriction_heads restricted_then_issued)(1 := empty_head)\<rparr>) 8 1
       (rekey_request 43 3 1 5)"
  by (simp add: procedure_rekey_admission restricted_then_issued_def procedure_compute)

subsection \<open>One live FREEZE head\<close>

theorem encumbered_wallet_procedure_steps_admitted:
  "forward_admitted composer_initial 8 1 (sc_freeze 1 2) (obstruction_witness (sc_freeze 1 2))"
  "reversal_admitted procedure_frozen 8 1 (sc_reverse 2 1 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_frozen (sc_reverse 2 1 TRUST_UNFREEZE))"
  "holding_admitted control_endpoint v3_identity_answers procedure_unfrozen 8 1 (rekey_request 51 1 3 1)"
  "forward_admitted procedure_rekeyed 8 1 procedure_refreeze (obstruction_witness procedure_refreeze)"
proof -
  show "forward_admitted composer_initial 8 1 (sc_freeze 1 2) (obstruction_witness (sc_freeze 1 2))"
    by (simp add: forward_overlay_admission procedure_compute)
  show "reversal_admitted procedure_frozen 8 1 (sc_reverse 2 1 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_frozen (sc_reverse 2 1 TRUST_UNFREEZE))"
    by (simp add: reversal_control_admission procedure_compute record_at_def)
  show "holding_admitted control_endpoint v3_identity_answers procedure_unfrozen 8 1 (rekey_request 51 1 3 1)"
    by (simp add: procedure_rekey_admission procedure_compute)
  show "forward_admitted procedure_rekeyed 8 1 procedure_refreeze (obstruction_witness procedure_refreeze)"
    by (simp add: forward_overlay_admission reversal_nonce_key_def procedure_compute)
qed

definition encumbered_wallet_procedure :: "trust_transaction_abstraction list" where
  "encumbered_wallet_procedure =
     [composer_step (sc_forward_step composer_initial (sc_freeze 1 2)),
      composer_step (sc_reverse_step procedure_frozen (sc_reverse 2 1 TRUST_UNFREEZE)),
      composer_step (sc_holding_step procedure_unfrozen (rekey_request 51 1 3 1)
        (holding_receipt_witness 51)),
      composer_step (sc_forward_step procedure_rekeyed procedure_refreeze)]"

theorem linked_encumbered_wallet_procedure_control:
  "linked_run control_endpoint composer_initial encumbered_wallet_procedure procedure_done"
  using composer_forward_is_model_step[OF encumbered_wallet_procedure_steps_admitted(1)]
    composer_reverse_is_model_step[OF encumbered_wallet_procedure_steps_admitted(2)]
    composer_holding_is_model_step[OF encumbered_wallet_procedure_steps_admitted(3),
      of "holding_receipt_witness 51"]
    composer_forward_is_model_step[OF encumbered_wallet_procedure_steps_admitted(4)]
  by (simp add: encumbered_wallet_procedure_def composer_step_def sc_forward_step_def
      sc_reverse_step_def sc_holding_step_def procedure_frozen_def procedure_unfrozen_def
      procedure_rekeyed_def procedure_done_def)

theorem encumbered_wallet_procedure_has_one_sender:
  "list_all (\<lambda>step. abstraction_sender step = 8) encumbered_wallet_procedure"
  by (simp add: encumbered_wallet_procedure_def composer_step_def)

text \<open>After the procedure the new wallet carries the balance, the frozen target, a live
  FREEZE head and the same frozen floor the old wallet had; the old wallet carries
  nothing, its case is closed and the new case is open.\<close>

theorem encumbered_wallet_procedure_control_values:
  "own_frozen_floor procedure_frozen 1 = 1 \<and>
   physical_balances procedure_done 3 = 1 \<and> frozen_targets procedure_done 3 = 2 \<and>
   head_action (freeze_heads procedure_done 3) = Some 3 \<and> own_frozen_floor procedure_done 3 = 1 \<and>
   physical_balances procedure_done 1 = 0 \<and> frozen_targets procedure_done 1 = 0 \<and>
   head_action (freeze_heads procedure_done 1) = None \<and>
   terminal_case procedure_done 1 \<and> open_case procedure_done 2 \<and>
   compositional_total_supply procedure_done = 1"
  by (simp add: procedure_compute record_at_def terminal_case_def open_case_def
      own_frozen_floor_def own_physical_def)

theorem encumbered_wallet_procedure_control_state_wf:
  "\<exists>A C. {1} \<subseteq> A \<and> state_wf A C procedure_done"
  using linked_run_preserves_state_wf[OF composer_initial_state_wf
      linked_encumbered_wallet_procedure_control] by blast

subsection \<open>Two live FREEZE heads\<close>

text \<open>The wallet carries two FREEZE heads of one case, to targets 2 and then 3.  Both heads
  are lifted, the head last applied first; the wallet is replaced; and the new wallet is
  frozen to target 3, the target the old wallet carried.  With one head still live the
  replacement is refused.\<close>

definition procedure_frozen_twice :: trust_compositional_state where
  "procedure_frozen_twice =
     forward_success_state procedure_frozen (sc_freeze 2 3) (obstruction_witness (sc_freeze 2 3))"

definition procedure_one_head_left :: trust_compositional_state where
  "procedure_one_head_left =
     reversal_success_state procedure_frozen_twice (sc_reverse 3 2 TRUST_UNFREEZE)
       (sc_reversal_witness procedure_frozen_twice (sc_reverse 3 2 TRUST_UNFREEZE))"

definition procedure_no_head_left :: trust_compositional_state where
  "procedure_no_head_left =
     reversal_success_state procedure_one_head_left (sc_reverse 4 1 TRUST_UNFREEZE)
       (sc_reversal_witness procedure_one_head_left (sc_reverse 4 1 TRUST_UNFREEZE))"

definition procedure_rekeyed_after_two :: trust_compositional_state where
  "procedure_rekeyed_after_two =
     holding_success_state procedure_no_head_left (rekey_request 54 1 3 1)
       (holding_receipt_witness 54)"

definition procedure_refreeze_to_three :: trust_forward_command where
  "procedure_refreeze_to_three =
     (sc_freeze 5 3)\<lparr>forward_subject := 3, forward_source := 3, forward_case := 2\<rparr>"

definition procedure_done_after_two :: trust_compositional_state where
  "procedure_done_after_two =
     forward_success_state procedure_rekeyed_after_two procedure_refreeze_to_three
       (obstruction_witness procedure_refreeze_to_three)"

lemmas two_head_compute = procedure_frozen_twice_def procedure_one_head_left_def
  procedure_no_head_left_def procedure_rekeyed_after_two_def procedure_refreeze_to_three_def
  procedure_done_after_two_def procedure_compute

theorem two_head_wallet_procedure_steps_admitted:
  "forward_admitted procedure_frozen 8 1 (sc_freeze 2 3) (obstruction_witness (sc_freeze 2 3))"
  "reversal_admitted procedure_frozen_twice 8 1 (sc_reverse 3 2 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_frozen_twice (sc_reverse 3 2 TRUST_UNFREEZE))"
  "reversal_admitted procedure_one_head_left 8 1 (sc_reverse 4 1 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_one_head_left (sc_reverse 4 1 TRUST_UNFREEZE))"
  "holding_admitted control_endpoint v3_identity_answers procedure_no_head_left 8 1
     (rekey_request 54 1 3 1)"
  "forward_admitted procedure_rekeyed_after_two 8 1 procedure_refreeze_to_three
     (obstruction_witness procedure_refreeze_to_three)"
proof -
  show "forward_admitted procedure_frozen 8 1 (sc_freeze 2 3) (obstruction_witness (sc_freeze 2 3))"
    by (simp add: forward_overlay_admission two_head_compute)
  show "reversal_admitted procedure_frozen_twice 8 1 (sc_reverse 3 2 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_frozen_twice (sc_reverse 3 2 TRUST_UNFREEZE))"
    by (simp add: reversal_control_admission two_head_compute record_at_def)
  show "reversal_admitted procedure_one_head_left 8 1 (sc_reverse 4 1 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_one_head_left (sc_reverse 4 1 TRUST_UNFREEZE))"
    by (simp add: reversal_control_admission reversal_nonce_key_def two_head_compute record_at_def)
  show "holding_admitted control_endpoint v3_identity_answers procedure_no_head_left 8 1
     (rekey_request 54 1 3 1)"
    by (simp add: procedure_rekey_admission two_head_compute record_at_def)
  show "forward_admitted procedure_rekeyed_after_two 8 1 procedure_refreeze_to_three
     (obstruction_witness procedure_refreeze_to_three)"
    by (simp add: forward_overlay_admission reversal_nonce_key_def two_head_compute record_at_def)
qed

text \<open>The two UNFREEZE requests of this procedure are a lifting run of the wallet, and the
  state the run reaches is the state with no head left: the premise of the general theorem
  about a lifting run holds for a wallet with two heads.\<close>

theorem two_head_lifting_run_control:
  "lifting_run procedure_frozen_twice 1 8 1
     [(sc_reverse 3 2 TRUST_UNFREEZE,
       sc_reversal_witness procedure_frozen_twice (sc_reverse 3 2 TRUST_UNFREEZE)),
      (sc_reverse 4 1 TRUST_UNFREEZE,
       sc_reversal_witness procedure_one_head_left (sc_reverse 4 1 TRUST_UNFREEZE))] \<and>
   lifted_state procedure_frozen_twice
     [(sc_reverse 3 2 TRUST_UNFREEZE,
       sc_reversal_witness procedure_frozen_twice (sc_reverse 3 2 TRUST_UNFREEZE)),
      (sc_reverse 4 1 TRUST_UNFREEZE,
       sc_reversal_witness procedure_one_head_left (sc_reverse 4 1 TRUST_UNFREEZE))] =
     procedure_no_head_left"
  by (simp add: reversal_control_admission two_head_compute record_at_def)

theorem rekey_with_one_head_left_control_rejected:
  "frozen_targets procedure_frozen_twice 1 = 3 \<and>
   head_action (freeze_heads procedure_frozen_twice 1) = Some 2 \<and>
   frozen_targets procedure_one_head_left 1 = 2 \<and>
   head_action (freeze_heads procedure_one_head_left 1) = Some 1 \<and>
   \<not> holding_admitted control_endpoint v3_identity_answers procedure_one_head_left 8 1
       (rekey_request 54 1 3 1) \<and>
   frozen_targets procedure_no_head_left 1 = 0 \<and>
   head_action (freeze_heads procedure_no_head_left 1) = None"
  by (simp add: procedure_rekey_admission two_head_compute record_at_def)

definition two_head_wallet_procedure :: "trust_transaction_abstraction list" where
  "two_head_wallet_procedure =
     [composer_step (sc_forward_step composer_initial (sc_freeze 1 2)),
      composer_step (sc_forward_step procedure_frozen (sc_freeze 2 3)),
      composer_step (sc_reverse_step procedure_frozen_twice (sc_reverse 3 2 TRUST_UNFREEZE)),
      composer_step (sc_reverse_step procedure_one_head_left (sc_reverse 4 1 TRUST_UNFREEZE)),
      composer_step (sc_holding_step procedure_no_head_left (rekey_request 54 1 3 1)
        (holding_receipt_witness 54)),
      composer_step (sc_forward_step procedure_rekeyed_after_two procedure_refreeze_to_three)]"

theorem linked_two_head_wallet_procedure_control:
  "linked_run control_endpoint composer_initial two_head_wallet_procedure procedure_done_after_two"
  using composer_forward_is_model_step[OF encumbered_wallet_procedure_steps_admitted(1)]
    composer_forward_is_model_step[OF two_head_wallet_procedure_steps_admitted(1)]
    composer_reverse_is_model_step[OF two_head_wallet_procedure_steps_admitted(2)]
    composer_reverse_is_model_step[OF two_head_wallet_procedure_steps_admitted(3)]
    composer_holding_is_model_step[OF two_head_wallet_procedure_steps_admitted(4),
      of "holding_receipt_witness 54"]
    composer_forward_is_model_step[OF two_head_wallet_procedure_steps_admitted(5)]
  by (simp add: two_head_wallet_procedure_def composer_step_def sc_forward_step_def
      sc_reverse_step_def sc_holding_step_def procedure_frozen_def procedure_frozen_twice_def
      procedure_one_head_left_def procedure_no_head_left_def procedure_rekeyed_after_two_def
      procedure_done_after_two_def)

theorem two_head_wallet_procedure_control_values:
  "list_all (\<lambda>step. abstraction_sender step = 8) two_head_wallet_procedure \<and>
   physical_balances procedure_done_after_two 3 = 1 \<and>
   frozen_targets procedure_done_after_two 3 = 3 \<and>
   head_action (freeze_heads procedure_done_after_two 3) = Some 5 \<and>
   physical_balances procedure_done_after_two 1 = 0 \<and>
   frozen_targets procedure_done_after_two 1 = 0 \<and>
   head_action (freeze_heads procedure_done_after_two 1) = None \<and>
   terminal_case procedure_done_after_two 1 \<and> open_case procedure_done_after_two 2 \<and>
   compositional_total_supply procedure_done_after_two = 1"
  by (simp add: two_head_wallet_procedure_def composer_step_def two_head_compute record_at_def
      terminal_case_def open_case_def)

theorem two_head_wallet_procedure_control_state_wf:
  "\<exists>A C. {1} \<subseteq> A \<and> state_wf A C procedure_done_after_two"
  using linked_run_preserves_state_wf[OF composer_initial_state_wf
      linked_two_head_wallet_procedure_control] by blast

subsection \<open>A restriction\<close>

definition procedure_unrestricted :: trust_compositional_state where
  "procedure_unrestricted =
     reversal_success_state procedure_restricted (sc_reverse 2 1 TRUST_UNRESTRICT)
       (sc_reversal_witness procedure_restricted (sc_reverse 2 1 TRUST_UNRESTRICT))"

definition procedure_rekeyed_r :: trust_compositional_state where
  "procedure_rekeyed_r =
     holding_success_state procedure_unrestricted (rekey_request 51 1 3 1)
       (holding_receipt_witness 51)"

definition procedure_rerestrict :: trust_forward_command where
  "procedure_rerestrict =
     (sc_restrict 3)\<lparr>forward_subject := 3, forward_source := 3, forward_case := 2\<rparr>"

definition procedure_done_r :: trust_compositional_state where
  "procedure_done_r =
     forward_success_state procedure_rekeyed_r procedure_rerestrict
       (obstruction_witness procedure_rerestrict)"

lemmas procedure_r_compute = procedure_unrestricted_def procedure_rekeyed_r_def
  procedure_rerestrict_def procedure_done_r_def procedure_compute

theorem restricted_wallet_procedure_steps_admitted:
  "forward_admitted composer_initial 8 1 (sc_restrict 1) (obstruction_witness (sc_restrict 1))"
  "reversal_admitted procedure_restricted 8 1 (sc_reverse 2 1 TRUST_UNRESTRICT)
     (sc_reversal_witness procedure_restricted (sc_reverse 2 1 TRUST_UNRESTRICT))"
  "holding_admitted control_endpoint v3_identity_answers procedure_unrestricted 8 1
     (rekey_request 51 1 3 1)"
  "forward_admitted procedure_rekeyed_r 8 1 procedure_rerestrict
     (obstruction_witness procedure_rerestrict)"
proof -
  show "forward_admitted composer_initial 8 1 (sc_restrict 1) (obstruction_witness (sc_restrict 1))"
    by (simp add: forward_overlay_admission procedure_compute)
  show "reversal_admitted procedure_restricted 8 1 (sc_reverse 2 1 TRUST_UNRESTRICT)
     (sc_reversal_witness procedure_restricted (sc_reverse 2 1 TRUST_UNRESTRICT))"
    by (simp add: reversal_control_admission procedure_compute record_at_def)
  show "holding_admitted control_endpoint v3_identity_answers procedure_unrestricted 8 1
     (rekey_request 51 1 3 1)"
    by (simp add: procedure_rekey_admission procedure_r_compute)
  show "forward_admitted procedure_rekeyed_r 8 1 procedure_rerestrict
     (obstruction_witness procedure_rerestrict)"
    by (simp add: forward_overlay_admission reversal_nonce_key_def procedure_r_compute)
qed

definition restricted_wallet_procedure :: "trust_transaction_abstraction list" where
  "restricted_wallet_procedure =
     [composer_step (sc_forward_step composer_initial (sc_restrict 1)),
      composer_step (sc_reverse_step procedure_restricted (sc_reverse 2 1 TRUST_UNRESTRICT)),
      composer_step (sc_holding_step procedure_unrestricted (rekey_request 51 1 3 1)
        (holding_receipt_witness 51)),
      composer_step (sc_forward_step procedure_rekeyed_r procedure_rerestrict)]"

theorem linked_restricted_wallet_procedure_control:
  "linked_run control_endpoint composer_initial restricted_wallet_procedure procedure_done_r"
  using composer_forward_is_model_step[OF restricted_wallet_procedure_steps_admitted(1)]
    composer_reverse_is_model_step[OF restricted_wallet_procedure_steps_admitted(2)]
    composer_holding_is_model_step[OF restricted_wallet_procedure_steps_admitted(3),
      of "holding_receipt_witness 51"]
    composer_forward_is_model_step[OF restricted_wallet_procedure_steps_admitted(4)]
  by (simp add: restricted_wallet_procedure_def composer_step_def sc_forward_step_def
      sc_reverse_step_def sc_holding_step_def procedure_restricted_def procedure_unrestricted_def
      procedure_rekeyed_r_def procedure_done_r_def)

theorem restricted_wallet_procedure_control_values:
  "list_all (\<lambda>step. abstraction_sender step = 8) restricted_wallet_procedure \<and>
   restriction_flags procedure_restricted 1 \<and>
   restriction_flags procedure_done_r 3 \<and> \<not> restriction_flags procedure_done_r 1 \<and>
   head_action (restriction_heads procedure_done_r 3) = Some 3 \<and>
   head_action (restriction_heads procedure_done_r 1) = None \<and>
   physical_balances procedure_done_r 3 = 1 \<and> physical_balances procedure_done_r 1 = 0 \<and>
   terminal_case procedure_done_r 1 \<and> open_case procedure_done_r 2 \<and>
   compositional_total_supply procedure_done_r = 1"
  by (simp add: restricted_wallet_procedure_def composer_step_def procedure_r_compute
      record_at_def terminal_case_def open_case_def)

theorem restricted_wallet_procedure_control_state_wf:
  "\<exists>A C. {1} \<subseteq> A \<and> state_wf A C procedure_done_r"
  using linked_run_preserves_state_wf[OF composer_initial_state_wf
      linked_restricted_wallet_procedure_control] by blast

subsection \<open>A freeze and a restriction together\<close>

text \<open>The wallet carries a FREEZE to target 2 in case 1 and a RESTRICT in case 3.  Both are
  lifted, the wallet is replaced, and the new wallet is frozen to target 2 in case 4 and
  restricted in case 5.  With the restriction still in place the replacement is refused.\<close>

definition procedure_restrict_too :: trust_forward_command where
  "procedure_restrict_too = (sc_restrict 2)\<lparr>forward_case := 3\<rparr>"

definition procedure_frozen_and_restricted :: trust_compositional_state where
  "procedure_frozen_and_restricted =
     forward_success_state procedure_frozen procedure_restrict_too
       (obstruction_witness procedure_restrict_too)"

definition procedure_only_restricted :: trust_compositional_state where
  "procedure_only_restricted =
     reversal_success_state procedure_frozen_and_restricted (sc_reverse 3 1 TRUST_UNFREEZE)
       (sc_reversal_witness procedure_frozen_and_restricted (sc_reverse 3 1 TRUST_UNFREEZE))"

definition procedure_both_lifted :: trust_compositional_state where
  "procedure_both_lifted =
     reversal_success_state procedure_only_restricted (sc_reverse 4 2 TRUST_UNRESTRICT)
       (sc_reversal_witness procedure_only_restricted (sc_reverse 4 2 TRUST_UNRESTRICT))"

definition procedure_rekeyed_fr :: trust_compositional_state where
  "procedure_rekeyed_fr =
     holding_success_state procedure_both_lifted (rekey_request 55 1 3 1)
       (holding_receipt_witness 55)"

definition procedure_refreeze_fr :: trust_forward_command where
  "procedure_refreeze_fr =
     (sc_freeze 5 2)\<lparr>forward_subject := 3, forward_source := 3, forward_case := 4\<rparr>"

definition procedure_refrozen_fr :: trust_compositional_state where
  "procedure_refrozen_fr =
     forward_success_state procedure_rekeyed_fr procedure_refreeze_fr
       (obstruction_witness procedure_refreeze_fr)"

definition procedure_rerestrict_fr :: trust_forward_command where
  "procedure_rerestrict_fr =
     (sc_restrict 6)\<lparr>forward_subject := 3, forward_source := 3, forward_case := 5\<rparr>"

definition procedure_done_fr :: trust_compositional_state where
  "procedure_done_fr =
     forward_success_state procedure_refrozen_fr procedure_rerestrict_fr
       (obstruction_witness procedure_rerestrict_fr)"

lemmas frozen_restricted_compute = procedure_restrict_too_def procedure_frozen_and_restricted_def
  procedure_only_restricted_def procedure_both_lifted_def procedure_rekeyed_fr_def
  procedure_refreeze_fr_def procedure_refrozen_fr_def procedure_rerestrict_fr_def
  procedure_done_fr_def procedure_compute

theorem frozen_and_restricted_wallet_procedure_steps_admitted:
  "forward_admitted procedure_frozen 8 1 procedure_restrict_too
     (obstruction_witness procedure_restrict_too)"
  "reversal_admitted procedure_frozen_and_restricted 8 1 (sc_reverse 3 1 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_frozen_and_restricted (sc_reverse 3 1 TRUST_UNFREEZE))"
  "reversal_admitted procedure_only_restricted 8 1 (sc_reverse 4 2 TRUST_UNRESTRICT)
     (sc_reversal_witness procedure_only_restricted (sc_reverse 4 2 TRUST_UNRESTRICT))"
  "holding_admitted control_endpoint v3_identity_answers procedure_both_lifted 8 1
     (rekey_request 55 1 3 1)"
  "forward_admitted procedure_rekeyed_fr 8 1 procedure_refreeze_fr
     (obstruction_witness procedure_refreeze_fr)"
  "forward_admitted procedure_refrozen_fr 8 1 procedure_rerestrict_fr
     (obstruction_witness procedure_rerestrict_fr)"
proof -
  show "forward_admitted procedure_frozen 8 1 procedure_restrict_too
     (obstruction_witness procedure_restrict_too)"
    by (simp add: forward_overlay_admission frozen_restricted_compute)
  show "reversal_admitted procedure_frozen_and_restricted 8 1 (sc_reverse 3 1 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_frozen_and_restricted (sc_reverse 3 1 TRUST_UNFREEZE))"
    by (simp add: reversal_control_admission frozen_restricted_compute record_at_def)
  show "reversal_admitted procedure_only_restricted 8 1 (sc_reverse 4 2 TRUST_UNRESTRICT)
     (sc_reversal_witness procedure_only_restricted (sc_reverse 4 2 TRUST_UNRESTRICT))"
    by (simp add: reversal_control_admission reversal_nonce_key_def frozen_restricted_compute
        record_at_def)
  show "holding_admitted control_endpoint v3_identity_answers procedure_both_lifted 8 1
     (rekey_request 55 1 3 1)"
    by (simp add: procedure_rekey_admission frozen_restricted_compute record_at_def)
  show "forward_admitted procedure_rekeyed_fr 8 1 procedure_refreeze_fr
     (obstruction_witness procedure_refreeze_fr)"
    by (simp add: forward_overlay_admission reversal_nonce_key_def frozen_restricted_compute
        record_at_def)
  show "forward_admitted procedure_refrozen_fr 8 1 procedure_rerestrict_fr
     (obstruction_witness procedure_rerestrict_fr)"
    by (simp add: forward_overlay_admission reversal_nonce_key_def frozen_restricted_compute
        record_at_def)
qed

theorem rekey_with_the_restriction_left_control_rejected:
  "frozen_targets procedure_frozen_and_restricted 1 = 2 \<and>
   restriction_flags procedure_frozen_and_restricted 1 \<and>
   frozen_targets procedure_only_restricted 1 = 0 \<and>
   restriction_flags procedure_only_restricted 1 \<and>
   \<not> holding_admitted control_endpoint v3_identity_answers procedure_only_restricted 8 1
       (rekey_request 55 1 3 1) \<and>
   \<not> restriction_flags procedure_both_lifted 1 \<and>
   head_action (freeze_heads procedure_both_lifted 1) = None \<and>
   head_action (restriction_heads procedure_both_lifted 1) = None"
  by (simp add: procedure_rekey_admission frozen_restricted_compute record_at_def)

definition frozen_and_restricted_wallet_procedure :: "trust_transaction_abstraction list" where
  "frozen_and_restricted_wallet_procedure =
     [composer_step (sc_forward_step composer_initial (sc_freeze 1 2)),
      composer_step (sc_forward_step procedure_frozen procedure_restrict_too),
      composer_step (sc_reverse_step procedure_frozen_and_restricted (sc_reverse 3 1 TRUST_UNFREEZE)),
      composer_step (sc_reverse_step procedure_only_restricted (sc_reverse 4 2 TRUST_UNRESTRICT)),
      composer_step (sc_holding_step procedure_both_lifted (rekey_request 55 1 3 1)
        (holding_receipt_witness 55)),
      composer_step (sc_forward_step procedure_rekeyed_fr procedure_refreeze_fr),
      composer_step (sc_forward_step procedure_refrozen_fr procedure_rerestrict_fr)]"

theorem linked_frozen_and_restricted_wallet_procedure_control:
  "linked_run control_endpoint composer_initial frozen_and_restricted_wallet_procedure
     procedure_done_fr"
  using composer_forward_is_model_step[OF encumbered_wallet_procedure_steps_admitted(1)]
    composer_forward_is_model_step[OF frozen_and_restricted_wallet_procedure_steps_admitted(1)]
    composer_reverse_is_model_step[OF frozen_and_restricted_wallet_procedure_steps_admitted(2)]
    composer_reverse_is_model_step[OF frozen_and_restricted_wallet_procedure_steps_admitted(3)]
    composer_holding_is_model_step[OF frozen_and_restricted_wallet_procedure_steps_admitted(4),
      of "holding_receipt_witness 55"]
    composer_forward_is_model_step[OF frozen_and_restricted_wallet_procedure_steps_admitted(5)]
    composer_forward_is_model_step[OF frozen_and_restricted_wallet_procedure_steps_admitted(6)]
  by (simp add: frozen_and_restricted_wallet_procedure_def composer_step_def sc_forward_step_def
      sc_reverse_step_def sc_holding_step_def procedure_frozen_def
      procedure_frozen_and_restricted_def procedure_only_restricted_def procedure_both_lifted_def
      procedure_rekeyed_fr_def procedure_refrozen_fr_def procedure_done_fr_def)

theorem frozen_and_restricted_wallet_procedure_control_values:
  "list_all (\<lambda>step. abstraction_sender step = 8) frozen_and_restricted_wallet_procedure \<and>
   physical_balances procedure_done_fr 3 = 1 \<and> frozen_targets procedure_done_fr 3 = 2 \<and>
   restriction_flags procedure_done_fr 3 \<and>
   head_action (freeze_heads procedure_done_fr 3) = Some 5 \<and>
   head_action (restriction_heads procedure_done_fr 3) = Some 6 \<and>
   physical_balances procedure_done_fr 1 = 0 \<and> frozen_targets procedure_done_fr 1 = 0 \<and>
   \<not> restriction_flags procedure_done_fr 1 \<and>
   head_action (freeze_heads procedure_done_fr 1) = None \<and>
   head_action (restriction_heads procedure_done_fr 1) = None \<and>
   terminal_case procedure_done_fr 1 \<and> terminal_case procedure_done_fr 3 \<and>
   open_case procedure_done_fr 4 \<and> open_case procedure_done_fr 5 \<and>
   compositional_total_supply procedure_done_fr = 1"
  by (simp add: frozen_and_restricted_wallet_procedure_def composer_step_def
      frozen_restricted_compute record_at_def terminal_case_def open_case_def)

theorem frozen_and_restricted_wallet_procedure_control_state_wf:
  "\<exists>A C. {1} \<subseteq> A \<and> state_wf A C procedure_done_fr"
  using linked_run_preserves_state_wf[OF composer_initial_state_wf
      linked_frozen_and_restricted_wallet_procedure_control] by blast

text \<open>The general theorem about effects imposed again, applied to this procedure: the
  UNFREEZE and the UNRESTRICT are a lifting run of the wallet, the FREEZE and the RESTRICT of
  the new wallet are apart and each admitted in the state the run reaches, and the theorem
  gives the admission of each step in its turn and the end state of the procedure.\<close>

definition frozen_and_restricted_lifting_steps ::
  "(trust_reversal_command \<times> trust_reversal_witness) list"
where
  "frozen_and_restricted_lifting_steps =
     [(sc_reverse 3 1 TRUST_UNFREEZE,
       sc_reversal_witness procedure_frozen_and_restricted (sc_reverse 3 1 TRUST_UNFREEZE)),
      (sc_reverse 4 2 TRUST_UNRESTRICT,
       sc_reversal_witness procedure_only_restricted (sc_reverse 4 2 TRUST_UNRESTRICT))]"

definition frozen_and_restricted_effects_again ::
  "(trust_forward_command \<times> trust_success_witness) list"
where
  "frozen_and_restricted_effects_again =
     [(procedure_refreeze_fr, obstruction_witness procedure_refreeze_fr),
      (procedure_rerestrict_fr, obstruction_witness procedure_rerestrict_fr)]"

theorem frozen_and_restricted_replacement_follows_from_the_general_theorem:
  "admitted_in_turn procedure_frozen_and_restricted 8 1 frozen_and_restricted_lifting_steps \<and>
   holding_admitted control_endpoint v3_identity_answers procedure_both_lifted 8 1
     (rekey_request 55 1 3 1) \<and>
   forward_admitted_in_turn procedure_rekeyed_fr 8 1 frozen_and_restricted_effects_again \<and>
   case_phase (case_records procedure_both_lifted 4) = Case_None \<and>
   case_phase (case_records procedure_both_lifted 5) = Case_None \<and>
   frozen_targets procedure_done_fr 3 = 2 \<and> restriction_flags procedure_done_fr 3 \<and>
   physical_balances procedure_done_fr 3 = 1 \<and>
   physical_balances procedure_done_fr 1 = 0 \<and> frozen_targets procedure_done_fr 1 = 0 \<and>
   \<not> restriction_flags procedure_done_fr 1"
proof -
  let ?lift = "frozen_and_restricted_lifting_steps"
  let ?again = "frozen_and_restricted_effects_again"
  let ?rekey = "rekey_request 55 1 3 1"
  let ?lifted = "lifted_state procedure_frozen_and_restricted ?lift"
  have SPLIT: "frozen_and_restricted_wallet_procedure =
      take 2 frozen_and_restricted_wallet_procedure @ drop 2 frozen_and_restricted_wallet_procedure"
    by simp
  have RUNALL: "linked_run control_endpoint composer_initial
      (take 2 frozen_and_restricted_wallet_procedure @ drop 2 frozen_and_restricted_wallet_procedure)
      procedure_done_fr"
    using linked_frozen_and_restricted_wallet_procedure_control SPLIT by simp
  obtain middle B D where PRE: "linked_run control_endpoint composer_initial
        (take 2 frozen_and_restricted_wallet_procedure) middle"
      and WFM: "state_wf B D middle"
    using linked_run_every_prefix_preserves_state_wf[OF composer_initial_state_wf RUNALL] by blast
  have MID: "middle = procedure_frozen_and_restricted"
    using PRE
    by (simp add: frozen_and_restricted_wallet_procedure_def composer_step_def sc_forward_step_def
        procedure_frozen_def procedure_frozen_and_restricted_def)
  have WF: "state_wf B D procedure_frozen_and_restricted" using WFM MID by simp
  have RUN: "lifting_run procedure_frozen_and_restricted 1 8 1 ?lift"
    and LIFTED_EQ: "?lifted = procedure_both_lifted"
    by (simp_all add: frozen_and_restricted_lifting_steps_def reversal_control_admission
        reversal_nonce_key_def frozen_restricted_compute record_at_def)
  have AD0: "holding_admitted control_endpoint v3_identity_answers procedure_both_lifted 8 1 ?rekey"
    by (rule frozen_and_restricted_wallet_procedure_steps_admitted(4))
  have KIND: "holding_operation ?rekey = TRUST_REKEY"
    and ACCOUNT: "holding_account ?rekey = 1"
    and NEWACCOUNT: "holding_counterparty ?rekey = 3"
    by (simp_all add: rekey_request_def holding_request_compute)
  have CLEAR0: "head_action (freeze_heads procedure_both_lifted 1) = None \<and>
      head_action (restriction_heads procedure_both_lifted 1) = None \<and>
      head_action (freeze_heads procedure_both_lifted (holding_counterparty ?rekey)) = None \<and>
      head_action (restriction_heads procedure_both_lifted (holding_counterparty ?rekey)) = None \<and>
      holding_amount ?rekey \<le> physical_balances procedure_both_lifted 1"
    using rekey_requires_a_clear_account[OF AD0 KIND] ACCOUNT by simp
  have PARTS0: "holding_request_identified control_endpoint ?rekey \<and>
      holding_field_rules control_endpoint procedure_both_lifted ?rekey \<and>
      holding_fresh procedure_both_lifted ?rekey \<and>
      holding_authorized procedure_both_lifted 8 ?rekey \<and>
      holding_current_dependency procedure_both_lifted ?rekey \<and> holding_in_window 1 ?rekey"
    using AD0 by (simp add: holding_admitted_def)
  have ANSWER0: "consultation_applicable v3_identity_answers
      (rekey_consultation procedure_both_lifted ?rekey)"
    using rekey_consults_identity_only[OF AD0 KIND] by simp
  have OVERLAYS: "\<forall>again \<in> set ?again.
      (forward_action (fst again) = Legal_Freeze \<or> forward_action (fst again) = Legal_Restrict) \<and>
      forward_subject (fst again) = holding_counterparty ?rekey"
    using NEWACCOUNT
    by (simp add: frozen_and_restricted_effects_again_def frozen_restricted_compute sc_freeze_def
        sc_restrict_def obstruction_freeze_def)
  have APART: "overlays_apart ?again"
    by (simp add: frozen_and_restricted_effects_again_def frozen_restricted_compute sc_freeze_def
        sc_restrict_def obstruction_freeze_def forward_nonce_key_def)
  have READY0: "\<forall>again \<in> set ?again.
      forward_admitted procedure_both_lifted 8 1 (fst again) (snd again)"
    by (simp add: frozen_and_restricted_effects_again_def forward_overlay_admission
        reversal_nonce_key_def frozen_restricted_compute record_at_def)
  have LIFTED: "head_action (freeze_heads ?lifted 1) = None"
               "head_action (restriction_heads ?lifted 1) = None"
    using CLEAR0 LIFTED_EQ by simp_all
  have FIELDS: "holding_field_rules control_endpoint ?lifted ?rekey"
    using PARTS0 LIFTED_EQ by simp
  have NEW: "head_action (freeze_heads ?lifted (holding_counterparty ?rekey)) = None"
            "head_action (restriction_heads ?lifted (holding_counterparty ?rekey)) = None"
    using CLEAR0 LIFTED_EQ by simp_all
  have AMOUNT: "holding_amount ?rekey \<le> physical_balances ?lifted 1"
    using CLEAR0 LIFTED_EQ by simp
  have PREPARED: "holding_fresh ?lifted ?rekey" "holding_authorized ?lifted 8 ?rekey"
                 "holding_current_dependency ?lifted ?rekey" "holding_in_window 1 ?rekey"
    using PARTS0 LIFTED_EQ by simp_all
  have IDENTIFIED: "holding_request_identified control_endpoint ?rekey" using PARTS0 by simp
  have ANSWER: "consultation_applicable v3_identity_answers (rekey_consultation ?lifted ?rekey)"
    using ANSWER0 LIFTED_EQ by simp
  have READY: "\<forall>again \<in> set ?again. forward_admitted ?lifted 8 1 (fst again) (snd again)"
    using READY0 LIFTED_EQ by simp
  note G = encumbered_wallet_replacement_imposes_the_effects_again_in_turn[
      OF WF RUN LIFTED KIND ACCOUNT IDENTIFIED FIELDS NEW AMOUNT PREPARED ANSWER OVERLAYS APART
      READY]
  note W = G(3)[of "holding_receipt_witness 55"] G(5)[of "holding_receipt_witness 55"]
    G(6)[of "holding_receipt_witness 55"] G(7)[of "holding_receipt_witness 55"]
    G(8)[of "holding_receipt_witness 55"]
  have DONE: "procedure_done_fr = overlaid_state procedure_rekeyed_fr ?again"
    by (simp add: frozen_and_restricted_effects_again_def procedure_done_fr_def
        procedure_refrozen_fr_def)
  have REKEYED: "procedure_rekeyed_fr =
      holding_success_state procedure_both_lifted ?rekey (holding_receipt_witness 55)"
    by (simp add: procedure_rekeyed_fr_def)
  have VALUES: "forward_action procedure_refreeze_fr = Legal_Freeze \<and>
      forward_amount procedure_refreeze_fr = 2 \<and>
      forward_action procedure_rerestrict_fr = Legal_Restrict \<and>
      forward_case procedure_refreeze_fr = 4 \<and> forward_case procedure_rerestrict_fr = 5"
    by (simp add: frozen_restricted_compute sc_freeze_def sc_restrict_def obstruction_freeze_def)
  have BALANCES0: "physical_balances procedure_both_lifted 3 = 0 \<and>
      physical_balances procedure_both_lifted 1 = 1"
    by (simp add: frozen_restricted_compute record_at_def)
  show ?thesis
    using G(1,2,4) W LIFTED_EQ DONE REKEYED VALUES NEWACCOUNT BALANCES0
    by (simp add: frozen_and_restricted_effects_again_def)
qed

subsection \<open>A new wallet that already carries a FREEZE\<close>

text \<open>The procedure needs a new wallet that no freeze or restriction holds.  Here the new
  wallet, account 3, holds five tokens under a FREEZE to target 5 in case 5, and the old
  wallet is unfrozen as before.  The replacement of account 1 by account 3 is refused even
  under answers that approve every consultation.  It stays refused when only the frozen
  target or only the live FREEZE head of account 3 is cleared and is admitted when both are,
  and the same request into account 4, which no effect holds, is admitted.  A holder whose
  chosen wallet another matter freezes names another wallet.\<close>

definition procedure_issue_to_new :: trust_compositional_state where
  "procedure_issue_to_new =
     holding_success_state procedure_frozen (holding_request 61 TRUST_ISSUE 3 5)
       (holding_receipt_witness 61)"

definition procedure_freeze_new :: trust_forward_command where
  "procedure_freeze_new =
     (sc_freeze 2 5)\<lparr>forward_subject := 3, forward_source := 3, forward_case := 5\<rparr>"

definition procedure_new_frozen :: trust_compositional_state where
  "procedure_new_frozen =
     forward_success_state procedure_issue_to_new procedure_freeze_new
       (obstruction_witness procedure_freeze_new)"

definition procedure_old_lifted :: trust_compositional_state where
  "procedure_old_lifted =
     reversal_success_state procedure_new_frozen (sc_reverse 3 1 TRUST_UNFREEZE)
       (sc_reversal_witness procedure_new_frozen (sc_reverse 3 1 TRUST_UNFREEZE))"

lemmas frozen_new_wallet_compute = procedure_issue_to_new_def procedure_freeze_new_def
  procedure_new_frozen_def procedure_old_lifted_def procedure_compute

theorem frozen_new_wallet_setup_steps_admitted:
  "holding_admitted control_endpoint approving_answers procedure_frozen 8 1
     (holding_request 61 TRUST_ISSUE 3 5)"
  "forward_admitted procedure_issue_to_new 8 1 procedure_freeze_new
     (obstruction_witness procedure_freeze_new)"
  "reversal_admitted procedure_new_frozen 8 1 (sc_reverse 3 1 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_new_frozen (sc_reverse 3 1 TRUST_UNFREEZE))"
proof -
  show "holding_admitted control_endpoint approving_answers procedure_frozen 8 1
     (holding_request 61 TRUST_ISSUE 3 5)"
    by (simp add: holding_admission procedure_compute)
  show "forward_admitted procedure_issue_to_new 8 1 procedure_freeze_new
     (obstruction_witness procedure_freeze_new)"
    by (simp add: forward_overlay_admission reversal_nonce_key_def frozen_new_wallet_compute)
  show "reversal_admitted procedure_new_frozen 8 1 (sc_reverse 3 1 TRUST_UNFREEZE)
     (sc_reversal_witness procedure_new_frozen (sc_reverse 3 1 TRUST_UNFREEZE))"
    by (simp add: reversal_control_admission frozen_new_wallet_compute record_at_def)
qed

theorem replacement_into_a_frozen_wallet_control_rejected:
  "head_action (freeze_heads procedure_old_lifted 3) = Some 2 \<and>
   frozen_targets procedure_old_lifted 3 = 5 \<and>
   \<not> holding_admitted control_endpoint approving_answers procedure_old_lifted 8 1
       (rekey_request 62 1 3 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers
       (procedure_old_lifted\<lparr>frozen_targets := (frozen_targets procedure_old_lifted)(3 := 0)\<rparr>) 8 1
       (rekey_request 62 1 3 1) \<and>
   \<not> holding_admitted control_endpoint approving_answers
       (procedure_old_lifted\<lparr>freeze_heads := (freeze_heads procedure_old_lifted)(3 := empty_head)\<rparr>)
       8 1 (rekey_request 62 1 3 1) \<and>
   holding_admitted control_endpoint approving_answers
       (procedure_old_lifted\<lparr>frozen_targets := (frozen_targets procedure_old_lifted)(3 := 0),
          freeze_heads := (freeze_heads procedure_old_lifted)(3 := empty_head)\<rparr>) 8 1
       (rekey_request 62 1 3 1) \<and>
   holding_admitted control_endpoint approving_answers procedure_old_lifted 8 1
     (rekey_request 62 1 4 1)"
  by (simp add: procedure_rekey_admission frozen_new_wallet_compute record_at_def)

section \<open>Removal controls\<close>

text \<open>The replacement effect applied to the frozen wallet the rules refuse: the frozen floor
  of the old wallet disappears and the new wallet receives the token with nothing frozen.\<close>

theorem rekey_of_a_frozen_wallet_would_free_the_frozen_tokens:
  "own_frozen_floor procedure_frozen 1 = 1 \<and>
   own_frozen_floor (rekey_effect procedure_frozen 1 3) 1 = 0 \<and>
   own_frozen_floor (rekey_effect procedure_frozen 1 3) 3 = 0 \<and>
   physical_balances (rekey_effect procedure_frozen 1 3) 3 = 1"
  by (simp add: own_frozen_floor_def own_physical_def procedure_compute)

text \<open>The replacement effect applied to the custodian of the control seizure, whose whole
  balance is custody backing.\<close>

theorem rekey_of_a_custodian_would_break_custody_accounting:
  "state_wf {1,2} {1} obstruction_seized \<and>
   \<not> accounting_state_wf {1,2,3} {1} (rekey_effect obstruction_seized 2 3)"
proof -
  have BROKEN: "\<not> custody_backing (rekey_effect obstruction_seized 2 3) 2 \<le>
                  physical_balances (rekey_effect obstruction_seized 2 3) 2"
    by (simp add: rekey_effect_def obstruction_compute)
  have NOCONS: "\<not> custody_consistent {1} (rekey_effect obstruction_seized 2 3)"
    using BROKEN unfolding custody_consistent_def by blast
  have NOACC: "\<not> accounting_state_wf {1,2,3} {1} (rekey_effect obstruction_seized 2 3)"
    using NOCONS unfolding accounting_state_wf_def by blast
  show ?thesis using seize_control_state_wf NOACC by blast
qed

end
