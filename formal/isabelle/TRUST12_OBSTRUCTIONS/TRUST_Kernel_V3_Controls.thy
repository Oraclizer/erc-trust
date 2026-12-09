(*
  Typed controls of the kernel version 3 rules: a RELEASE to another account
  of the holder, and the typed holding operations.  Each positive control is an
  admitted command with its computed effect; each negative control is a
  command the rules refuse; each removal control shows what a dropped rule
  would admit.  The controls are model statements.  They do not decode a
  deployed contract or prove a compiled-runtime link.
*)

theory TRUST_Kernel_V3_Controls
  imports TRUST_State_Interaction_Controls
begin

section \<open>Release to another account of the holder\<close>

definition v3_binding :: "trust_binding_kind \<Rightarrow> compositional_binding" where
  "v3_binding kind = obstruction_binding\<lparr>binding_judges_holders := (kind = TRUST_IDENTITY)\<rparr>"

definition v3_initial :: trust_compositional_state where
  "v3_initial = native_initial_state 1 1 1 1 v3_binding 0"

definition v3_seized :: trust_compositional_state where
  "v3_seized = forward_success_state v3_initial obstruction_seize (obstruction_witness obstruction_seize)"

definition v3_release :: "trust_address \<Rightarrow> trust_reversal_command" where
  "v3_release destination = (sc_reverse 2 1 TRUST_RELEASE)\<lparr>reversal_destination := destination\<rparr>"

definition v3_released :: "trust_address \<Rightarrow> trust_compositional_state" where
  "v3_released destination =
     reversal_success_state v3_seized (v3_release destination)
       (sc_reversal_witness v3_seized (v3_release destination))"

lemmas v3_compute = v3_binding_def v3_initial_def v3_seized_def v3_release_def v3_released_def
  obstruction_binding_def identity_judges_holders_def reversal_control_compute

theorem v3_seize_admitted:
 "forward_admitted v3_initial 1 1 obstruction_seize (obstruction_witness obstruction_seize)"
 by (simp add: forward_admitted_def forward_shape_wf_def forward_fresh_def forward_nonce_key_def
   forward_authorized_def authority_admits_def forward_current_dependency_def forward_in_window_def
   within_window_def receipt_matches_forward_def transfer_shape_def no_disposition_commitments_def
   terminal_case_def open_case_def unbacked_available_def forward_external_commitment_def v3_compute)

theorem v3_seized_state_wf:
 "state_wf {1,2} {1} v3_seized"
proof -
 have INIT: "state_wf {1} {} v3_initial"
   unfolding v3_initial_def by (rule native_initial_state_wf)
 note RESULT = seize_preserves_state_wf[OF INIT v3_seize_admitted]
 show ?thesis using RESULT
   by (simp add: obstruction_seize_def v3_seized_def insert_commute)
qed

theorem release_to_another_account_control_admitted:
 "reversal_admitted v3_seized 1 1 (v3_release 3) (sc_reversal_witness v3_seized (v3_release 3))"
 by (simp add: reversal_control_admission v3_compute record_at_def)

theorem release_to_another_account_control_values:
 "physical_balances (v3_released 3) 3 = 1 \<and> physical_balances (v3_released 3) 1 = 0 \<and>
  physical_balances (v3_released 3) 2 = 0 \<and> custody_backing (v3_released 3) 2 = 0 \<and>
  map_option custody_active (custody_records (v3_released 3) 1) = Some False \<and>
  terminal_case (v3_released 3) 1 \<and>
  abstract_lifecycle (record_at (v3_released 3) 1) = Record_Reversed \<and>
  abstract_subject (record_at (v3_released 3) 1) = 1 \<and>
  compositional_subject (reversal_witness_receipt (sc_reversal_witness v3_seized (v3_release 3))) = 1 \<and>
  compositional_source (reversal_witness_receipt (sc_reversal_witness v3_seized (v3_release 3))) = 2 \<and>
  compositional_destination (reversal_witness_receipt (sc_reversal_witness v3_seized (v3_release 3))) = 3"
 by (simp add: v3_compute record_at_def terminal_case_def)

theorem zero_destination_release_control_is_the_version_2_release:
 "reversal_admitted v3_seized 1 1 (v3_release 0) (sc_reversal_witness v3_seized (v3_release 0)) \<and>
  physical_balances (v3_released 0) 1 = 1 \<and> physical_balances (v3_released 0) 3 = 0 \<and>
  compositional_destination (reversal_witness_receipt (sc_reversal_witness v3_seized (v3_release 0))) = 1"
 by (simp add: reversal_control_admission v3_compute record_at_def)

theorem release_to_another_account_control_state_wf:
 "state_wf {1,2,3} {1} (v3_released 3)"
proof -
 have KIND: "reversal_kind (v3_release 3) = TRUST_RELEASE" by (simp add: v3_release_def sc_reverse_def)
 note R = release_preserves_state_wf[OF v3_seized_state_wf release_to_another_account_control_admitted KIND]
 show ?thesis unfolding v3_released_def
   by (rule state_wf_expands_support[OF R]) (simp_all add: v3_compute record_at_def)
qed

theorem release_destination_rule_controls_rejected:
 "\<not> reversal_admissible v3_seized (v3_release 2) \<and>
  \<not> reversal_admissible v3_seized (v3_release 1) \<and>
  \<not> reversal_admissible obstruction_seized (v3_release 3) \<and>
  reversal_admissible obstruction_seized (v3_release 0)"
 by (simp add: reversal_control_admission v3_compute record_at_def)

theorem unfreeze_with_a_destination_control_rejected:
 "reversal_admissible sc_one (sc_reverse 2 1 TRUST_UNFREEZE) \<and>
  \<not> reversal_admissible sc_one ((sc_reverse 2 1 TRUST_UNFREEZE)\<lparr>reversal_destination := 3\<rparr>) \<and>
  \<not> reversal_admissible sc_restricted ((sc_reverse 2 1 TRUST_UNRESTRICT)\<lparr>reversal_destination := 3\<rparr>)"
 by (simp add: reversal_control_admission reversal_control_compute)

theorem linked_seize_release_to_another_account_control:
 "linked_run endpoint v3_initial
   [sc_forward_step v3_initial obstruction_seize, sc_reverse_step v3_seized (v3_release 3)] (v3_released 3)"
 using forward_control_is_model_step[OF v3_seize_admitted]
   reversal_control_is_model_step[OF release_to_another_account_control_admitted]
 by (simp add: sc_forward_step_def sc_reverse_step_def v3_seized_def v3_released_def)

text \<open>Removal control.  The effect function applied to the release the custodian rule
  refuses: the custodian keeps the token with no custody backing and the declared prior
  holder receives nothing, which is a disposition recorded as a release.\<close>

theorem release_to_the_custodian_would_be_a_disposition:
 "\<not> reversal_admissible v3_seized (v3_release 2) \<and>
  physical_balances (v3_released 2) 2 = 1 \<and> custody_backing (v3_released 2) 2 = 0 \<and>
  physical_balances (v3_released 2) 1 = 0"
 by (simp add: reversal_control_admission v3_compute record_at_def)

subsection \<open>The same-holder judgment is the dependency's\<close>

definition v3_holder_of :: "trust_address \<Rightarrow> nat" where
  "v3_holder_of account = (if account = 3 then 1 else account)"

definition v3_identity_answers :: trust_dependency_answers where
  "v3_identity_answers consultation =
     (if consultation_kind consultation = TRUST_IDENTITY \<and>
         holder_judgment_operation (consultation_operation consultation) \<and>
         v3_holder_of (consultation_destination consultation) \<noteq>
           v3_holder_of (consultation_subject consultation)
      then Dependency_Rejected else Dependency_Applicable 1)"

theorem v3_identity_answers_are_a_sound_holder_judgment:
  "identity_holder_judgment_sound v3_holder_of v3_identity_answers"
  by (auto simp: identity_holder_judgment_sound_def v3_identity_answers_def
      consultation_applicable_def)

theorem release_to_another_account_control_keeps_ownership:
  "v3_holder_of (release_effective_destination (v3_release 3) (the (custody_records v3_seized 1))) =
   v3_holder_of 1"
proof -
  let ?cmd = "v3_release 3"
  let ?original = "record_at v3_seized 1"
  let ?custody = "the (custody_records v3_seized 1)"
  have ADM: "reversal_admissible v3_seized ?cmd"
    using release_to_another_account_control_admitted by (simp add: reversal_admitted_def)
  have KIND: "reversal_kind ?cmd = TRUST_RELEASE" by (simp add: v3_release_def sc_reverse_def)
  have REC: "reversal_original v3_seized ?cmd = Some ?original"
    by (simp add: v3_compute record_at_def)
  have CUREC: "custody_records v3_seized (abstract_case ?original) = Some ?custody"
    by (simp add: v3_compute record_at_def)
  have HOLDER: "custody_prior_holder ?custody = abstract_subject ?original"
    by (simp add: v3_compute record_at_def)
  have CONSULTED: "consultation_applicable v3_identity_answers
      (release_consultation TRUST_IDENTITY ?cmd ?original ?custody)"
    by (simp add: consultation_applicable_def v3_identity_answers_def release_consultation_def
        reversal_operation_code_def holder_judgment_operation_def v3_holder_of_def v3_compute
        record_at_def)
  have SOUND: "identity_judges_holders v3_seized \<Longrightarrow>
      identity_holder_judgment_sound v3_holder_of v3_identity_answers"
    using v3_identity_answers_are_a_sound_holder_judgment by simp
  have "v3_holder_of (release_effective_destination ?cmd ?custody) =
        v3_holder_of (custody_prior_holder ?custody)"
    by (rule release_destination_keeps_ownership[OF ADM KIND REC CUREC HOLDER CONSULTED SOUND])
  then show ?thesis by (simp add: v3_compute record_at_def)
qed

theorem sound_identity_rejects_a_release_to_a_different_holder:
  "\<not> consultation_applicable v3_identity_answers
      (release_consultation TRUST_IDENTITY (v3_release 4) (record_at v3_seized 1)
        (the (custody_records v3_seized 1)))"
  by (simp add: consultation_applicable_def v3_identity_answers_def release_consultation_def
      reversal_operation_code_def holder_judgment_operation_def v3_holder_of_def v3_compute
      record_at_def)

text \<open>The endpoint rules alone admit the request to account 4 of a different holder: who
  holds an account is not kernel state.  A sound IDENTITY answer refuses its consultation,
  so the release is not consulted; the ownership theorems speak of consulted releases, and
  the correctness of the answer is the assumption of
  \<^verbatim>\<open>release_destination_keeps_ownership\<close>.  A reversal step of a linked run carries no
  answer, so the run does not exclude the request.\<close>

theorem endpoint_rules_alone_do_not_judge_the_holder:
  "reversal_admissible v3_seized (v3_release 4) \<and> v3_holder_of 4 \<noteq> v3_holder_of 1"
  by (simp add: reversal_control_admission v3_compute record_at_def v3_holder_of_def)

text \<open>The release to account 3 is consulted under the sound answers and the release to
  account 4 of another holder is not, although the endpoint rules admit both.  The theorem
  about a well-formed state gives the ownership of the consulted release.\<close>

theorem release_to_another_account_control_is_consulted:
  "release_consulted v3_identity_answers v3_seized (v3_release 3) \<and>
   reversal_admissible v3_seized (v3_release 4) \<and>
   \<not> release_consulted v3_identity_answers v3_seized (v3_release 4)"
  by (simp add: release_consulted_def release_consultations_def consultation_applicable_def
      v3_identity_answers_def release_consultation_def release_effective_destination_def
      reversal_operation_code_def holder_judgment_operation_def v3_holder_of_def
      reversal_control_admission v3_compute record_at_def)

theorem consulted_release_control_keeps_ownership:
  "\<exists>original custody.
     reversal_original v3_seized (v3_release 3) = Some original \<and>
     custody_records v3_seized (abstract_case original) = Some custody \<and>
     custody_active custody \<and>
     v3_holder_of (release_effective_destination (v3_release 3) custody) =
       v3_holder_of (custody_prior_holder custody)"
proof -
  have ADM: "reversal_admissible v3_seized (v3_release 3)"
    using release_to_another_account_control_admitted by (simp add: reversal_admitted_def)
  have KIND: "reversal_kind (v3_release 3) = TRUST_RELEASE"
    by (simp add: v3_release_def sc_reverse_def)
  have CONSULTED: "release_consulted v3_identity_answers v3_seized (v3_release 3)"
    using release_to_another_account_control_is_consulted by simp
  have SOUND: "identity_judges_holders v3_seized \<Longrightarrow>
      identity_holder_judgment_sound v3_holder_of v3_identity_answers"
    using v3_identity_answers_are_a_sound_holder_judgment by simp
  show ?thesis
    by (rule release_destination_keeps_ownership_in_a_well_formed_state[OF v3_seized_state_wf
        ADM KIND CONSULTED SOUND])
qed

subsection \<open>Binding a dependency records its declaration\<close>

definition declaring_observation :: holder_judgment_observation where
  "declaring_observation =
     \<lparr>judgment_gas_received = True, judgment_call_ok = True, judgment_length = 32,
      judgment_word = holder_judgment_tag\<rparr>"

definition silent_observation :: holder_judgment_observation where
  "silent_observation =
     \<lparr>judgment_gas_received = True, judgment_call_ok = False, judgment_length = 0,
      judgment_word = 0\<rparr>"

definition starved_observation :: holder_judgment_observation where
  "starved_observation =
     \<lparr>judgment_gas_received = False, judgment_call_ok = True, judgment_length = 32,
      judgment_word = holder_judgment_tag\<rparr>"

lemmas bind_compute = bind_dependency_def bind_with_judgment_def bound_binding_def
  classify_holder_judgment_def rebind_dependency_def identity_judges_holders_def
  declaring_observation_def silent_observation_def starved_observation_def

text \<open>An IDENTITY dependency that returns the tag is recorded as judging holders, one
  that does not answer is recorded as not judging them, a read without its gas reverts the
  bind, and a dependency of another kind is never recorded as judging holders.  Every bind
  advances the dependency epoch by one.\<close>

theorem bind_controls:
  "(\<exists>post. bind_dependency 1 obstruction_initial TRUST_IDENTITY obstruction_binding
       declaring_observation = Some post \<and>
     identity_judges_holders post \<and> dependency_epoch post = 2) \<and>
   (\<exists>post. bind_dependency 1 obstruction_initial TRUST_IDENTITY obstruction_binding
       silent_observation = Some post \<and>
     \<not> identity_judges_holders post \<and> dependency_epoch post = 2) \<and>
   bind_dependency 1 obstruction_initial TRUST_IDENTITY obstruction_binding starved_observation =
     None \<and>
   (\<exists>post. bind_dependency 1 obstruction_initial TRUST_POLICY obstruction_binding
       declaring_observation = Some post \<and>
     \<not> identity_judges_holders post)"
  by (simp add: bind_compute obstruction_compute obstruction_binding_def)

text \<open>Two binds of the IDENTITY dependency whose declarations differ: the dependency root
  differs, the epoch advances, and no command that was current before the second bind is
  current after it.\<close>

theorem rebind_control_changes_the_root:
  "\<exists>middle post.
     bind_dependency 1 obstruction_initial TRUST_IDENTITY obstruction_binding
       declaring_observation = Some middle \<and>
     bind_dependency 1 middle TRUST_IDENTITY obstruction_binding silent_observation = Some post \<and>
     dependency_root post \<noteq> dependency_root middle \<and>
     dependency_epoch post = dependency_epoch middle + 1 \<and>
     (\<forall>command. forward_current_dependency middle command \<longrightarrow>
        \<not> forward_current_dependency post command)"
proof -
  obtain middle where FIRST: "bind_dependency 1 obstruction_initial TRUST_IDENTITY
      obstruction_binding declaring_observation = Some middle"
    and JUDGES: "identity_judges_holders middle"
    using bind_controls by blast
  define post where
    "post = bind_with_judgment 1 middle TRUST_IDENTITY obstruction_binding False"
  have SECOND: "bind_dependency 1 middle TRUST_IDENTITY obstruction_binding silent_observation =
      Some post"
    by (simp add: post_def bind_dependency_def classify_holder_judgment_def silent_observation_def)
  have NOT: "\<not> identity_judges_holders post"
    using bound_identity_judges_holders_exactly_on_the_declared_tag[OF SECOND]
    by (simp add: silent_observation_def)
  have CHANGED: "identity_judges_holders post \<noteq> identity_judges_holders middle"
    using JUDGES NOT by simp
  note R = rebinding_identity_with_a_changed_declaration_changes_the_root[OF FIRST SECOND CHANGED]
  show ?thesis using FIRST SECOND R by blast
qed

section \<open>Typed holding operations\<close>

text \<open>The controls run on an endpoint whose address is none of the accounts they use.
  Account 9 is the registered issuer account of issuer authority reference 7; account 1
  is the registered account of command authority reference 1.  A control request carries
  the domain of version 3, and the controls complete it for the control endpoint under
  chain identifier 1, so its identifier is derived from its other words.\<close>

definition control_endpoint :: trust_address where
  "control_endpoint = 77"

definition holding_initial :: trust_compositional_state where
  "holding_initial = rotate_issuer_authority v3_seized 7 9 True"

definition control_complete :: "trust_holding_command \<Rightarrow> trust_holding_command" where
  "control_complete command = complete_holding_request control_endpoint 1 command"

definition holding_request_body ::
  "nat \<Rightarrow> trust_holding_kind \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command"
where
  "holding_request_body n kind account amount =
     \<lparr>holding_domain = trust_domain_v3, holding_operation_id = 0, holding_operation = kind,
      holding_account = account, holding_counterparty = 0, holding_amount = amount,
      holding_dependency_root = 0, holding_dependency_epoch = 1,
      holding_reference_commitment = 1, holding_authority_ref = 7, holding_authority_epoch = 1,
      holding_nonce = n, holding_valid_after = 0, holding_valid_before = 2\<rparr>"

definition holding_request ::
  "nat \<Rightarrow> trust_holding_kind \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command"
where
  "holding_request n kind account amount = control_complete (holding_request_body n kind account amount)"

definition holding_receipt_witness :: "nat \<Rightarrow> trust_holding_witness" where
  "holding_receipt_witness n = \<lparr>holding_witness_evidence_hash = n\<rparr>"

definition approving_answers :: trust_dependency_answers where
  "approving_answers = (\<lambda>_. Dependency_Applicable 1)"

definition identity_denying_answers :: trust_dependency_answers where
  "identity_denying_answers consultation =
     (if consultation_kind consultation = TRUST_IDENTITY then Dependency_Rejected
      else Dependency_Applicable 1)"

definition policy_denying_answers :: trust_dependency_answers where
  "policy_denying_answers consultation =
     (if consultation_kind consultation = TRUST_POLICY then Dependency_Rejected
      else Dependency_Applicable 1)"

definition identity_failing_answers :: trust_dependency_answers where
  "identity_failing_answers consultation =
     (if consultation_kind consultation = TRUST_IDENTITY then Dependency_Operational 1
      else Dependency_Applicable 1)"

definition holding_issued :: trust_compositional_state where
  "holding_issued =
     holding_success_state holding_initial (holding_request 11 TRUST_ISSUE 3 5) (holding_receipt_witness 11)"

definition holding_redeemed :: trust_compositional_state where
  "holding_redeemed =
     holding_success_state holding_issued (holding_request 12 TRUST_REDEEM 3 2) (holding_receipt_witness 12)"

lemmas holding_admission = holding_admitted_def holding_field_rules_def holding_state_rules_def
  holding_fresh_def holding_nonce_key_def holding_authorized_def issuer_authority_admits_def
  holding_current_dependency_def holding_in_window_def within_window_def holding_consultations_def
  holding_consultation_def consultation_applicable_def uint256_limit_def ordinary_available_def
  required_floor_def own_frozen_floor_def own_physical_def control_endpoint_def

lemmas holding_request_compute = holding_request_def control_complete_def holding_request_body_def
  completed_holding_request_is_identified completed_holding_request_fields
  holding_operation_id_derivation_eq_iff holding_request_words_def

lemmas holding_compute = holding_initial_def holding_request_compute holding_receipt_witness_def
  approving_answers_def identity_denying_answers_def policy_denying_answers_def
  identity_failing_answers_def holding_issued_def holding_redeemed_def
  rotate_issuer_authority_def holding_success_state_def holding_balance_effect_def issue_effect_def
  redeem_effect_def rekey_effect_def v3_compute

theorem issue_control_admitted:
  "holding_admitted control_endpoint approving_answers holding_initial 9 1
     (holding_request 11 TRUST_ISSUE 3 5)"
  by (simp add: holding_admission holding_compute)

theorem redeem_control_admitted:
  "holding_admitted control_endpoint approving_answers holding_issued 9 1
     (holding_request 12 TRUST_REDEEM 3 2)"
  by (simp add: holding_admission holding_compute)

theorem holding_control_values:
  "physical_balances holding_issued 3 = 5 \<and> compositional_total_supply holding_issued = 6 \<and>
   physical_balances holding_redeemed 3 = 3 \<and> compositional_total_supply holding_redeemed = 4 \<and>
   holding_receipt_hashes holding_redeemed
     (holding_operation_id (holding_request 11 TRUST_ISSUE 3 5)) \<noteq> None \<and>
   holding_receipt_hashes holding_redeemed
     (holding_operation_id (holding_request 12 TRUST_REDEEM 3 2)) \<noteq> None \<and>
   holding_receipt_hashes holding_redeemed
     (holding_operation_id (holding_request 13 TRUST_REDEEM 3 5)) = None \<and>
   custody_backing holding_redeemed 2 = 1 \<and> physical_balances holding_redeemed 2 = 1 \<and>
   frozen_targets holding_redeemed = frozen_targets holding_initial \<and>
   restriction_flags holding_redeemed = restriction_flags holding_initial \<and>
   case_records holding_redeemed = case_records holding_initial \<and>
   custody_records holding_redeemed = custody_records holding_initial \<and>
   action_records holding_redeemed = action_records holding_initial \<and>
   compositional_receipts holding_redeemed = compositional_receipts holding_initial \<and>
   compositional_consumed_nonces holding_redeemed = compositional_consumed_nonces holding_initial"
  by (simp add: holding_compute)

theorem holding_control_state_wf:
  "state_wf {1,2} {1} holding_initial"
  "state_wf {1,2,3} {1} holding_issued"
  "state_wf {1,2,3} {1} holding_redeemed"
proof -
  show INIT: "state_wf {1,2} {1} holding_initial"
    unfolding holding_initial_def
    using v3_seized_state_wf by (simp add: issuer_authority_rotation_preserves_state_wf)
  note I = holding_preserves_state_wf[OF INIT issue_control_admitted, of "holding_receipt_witness 11"]
  show ISSUED: "state_wf {1,2,3} {1} holding_issued"
    unfolding holding_issued_def
    by (rule state_wf_expands_support[OF I])
       (simp_all add: holding_request_compute holding_support_def)
  note D = holding_preserves_state_wf[OF ISSUED redeem_control_admitted, of "holding_receipt_witness 12"]
  show "state_wf {1,2,3} {1} holding_redeemed"
    unfolding holding_redeemed_def
    by (rule state_wf_expands_support[OF D])
       (simp_all add: holding_request_compute holding_support_def)
qed

subsection \<open>The receipts of the two controls\<close>

definition issue_control_receipt :: trust_holding_receipt where
  "issue_control_receipt =
     holding_receipt_of holding_initial (holding_request 11 TRUST_ISSUE 3 5) (holding_receipt_witness 11)"

definition redeem_control_receipt :: trust_holding_receipt where
  "redeem_control_receipt =
     holding_receipt_of holding_issued (holding_request 12 TRUST_REDEEM 3 2) (holding_receipt_witness 12)"

lemmas holding_receipt_compute = issue_control_receipt_def redeem_control_receipt_def
  holding_receipt_of_def holding_moved_amount_def holding_counterparty_balance_def Let_def

text \<open>The receipt of the ISSUE names the request, the amount issued, the evidence of the
  consultations, and the balance of account 3 and the total supply before and after it.
  The receipt of the REDEEM carries no assessment evidence.\<close>

theorem holding_receipt_control_values:
  "holding_receipt_operation_id issue_control_receipt =
     holding_operation_id (holding_request 11 TRUST_ISSUE 3 5) \<and>
   holding_receipt_operation issue_control_receipt = 0 \<and>
   holding_receipt_account issue_control_receipt = 3 \<and>
   holding_receipt_counterparty issue_control_receipt = 0 \<and>
   holding_receipt_amount issue_control_receipt = 5 \<and>
   holding_receipt_reference_commitment issue_control_receipt = 1 \<and>
   holding_receipt_authority_ref issue_control_receipt = 7 \<and>
   holding_receipt_dependency_root issue_control_receipt = 0 \<and>
   holding_receipt_assessment_evidence issue_control_receipt = 11 \<and>
   holding_receipt_account_balance_before issue_control_receipt = 0 \<and>
   holding_receipt_account_balance_after issue_control_receipt = 5 \<and>
   holding_receipt_counterparty_balance_before issue_control_receipt = 0 \<and>
   holding_receipt_counterparty_balance_after issue_control_receipt = 0 \<and>
   holding_receipt_total_supply_before issue_control_receipt = 1 \<and>
   holding_receipt_total_supply_after issue_control_receipt = 6 \<and>
   holding_receipt_state_commitment issue_control_receipt =
     holding_state_commitment trust_domain_v3 0 5 0 0 1 6 \<and>
   holding_receipt_operation redeem_control_receipt = 1 \<and>
   holding_receipt_amount redeem_control_receipt = 2 \<and>
   holding_receipt_assessment_evidence redeem_control_receipt = 0 \<and>
   holding_receipt_account_balance_before redeem_control_receipt = 5 \<and>
   holding_receipt_account_balance_after redeem_control_receipt = 3 \<and>
   holding_receipt_total_supply_before redeem_control_receipt = 6 \<and>
   holding_receipt_total_supply_after redeem_control_receipt = 4"
  by (simp add: holding_receipt_compute holding_compute)

theorem holding_receipt_control_is_stored_and_recomputes:
  "holding_receipt_hashes holding_issued (holding_operation_id (holding_request 11 TRUST_ISSUE 3 5)) =
     Some (holding_receipt_hash issue_control_receipt) \<and>
   holding_receipt_hash issue_control_receipt =
     holding_receipt_commitment trust_domain_v3 issue_control_receipt \<and>
   holding_receipt_hashes holding_redeemed (holding_operation_id (holding_request 12 TRUST_REDEEM 3 2)) =
     Some (holding_receipt_hash redeem_control_receipt) \<and>
   holding_receipt_hash redeem_control_receipt =
     holding_receipt_commitment trust_domain_v3 redeem_control_receipt"
  using holding_receipt_recomputes_from_event[of holding_initial "holding_request 11 TRUST_ISSUE 3 5"
      "holding_receipt_witness 11"]
    holding_receipt_recomputes_from_event[of holding_issued "holding_request 12 TRUST_REDEEM 3 2"
      "holding_receipt_witness 12"]
  by (simp add: issue_control_receipt_def redeem_control_receipt_def holding_issued_def
      holding_redeemed_def holding_request_compute)

text \<open>Negative control.  An event that differs from the receipt in one hashed field, or in
  one of the six balance and supply values, does not recompute to the stored hash.\<close>

theorem altered_holding_event_does_not_recompute:
  "holding_receipt_commitment trust_domain_v3
     (issue_control_receipt\<lparr>holding_receipt_amount := 6\<rparr>) \<noteq>
     holding_receipt_hash issue_control_receipt \<and>
   holding_receipt_commitment trust_domain_v3
     (issue_control_receipt\<lparr>holding_receipt_account := 4\<rparr>) \<noteq>
     holding_receipt_hash issue_control_receipt \<and>
   holding_state_commitment trust_domain_v3 0 5 0 0 1 7 \<noteq>
     holding_receipt_state_commitment issue_control_receipt"
proof -
  have HASH: "holding_receipt_hash issue_control_receipt =
              holding_receipt_commitment trust_domain_v3 issue_control_receipt"
    using holding_receipt_control_is_stored_and_recomputes by simp
  have AMOUNT: "holding_receipt_amount issue_control_receipt = 5"
    and ACCOUNT: "holding_receipt_account issue_control_receipt = 3"
    and STATE: "holding_receipt_state_commitment issue_control_receipt =
                holding_state_commitment trust_domain_v3 0 5 0 0 1 6"
    using holding_receipt_control_values by simp_all
  have A: "holding_receipt_commitment trust_domain_v3
             (issue_control_receipt\<lparr>holding_receipt_amount := 6\<rparr>) \<noteq>
           holding_receipt_commitment trust_domain_v3 issue_control_receipt"
    using holding_receipt_commitment_is_injective[of trust_domain_v3
        "issue_control_receipt\<lparr>holding_receipt_amount := 6\<rparr>" trust_domain_v3
        issue_control_receipt] AMOUNT
    by auto
  have B: "holding_receipt_commitment trust_domain_v3
             (issue_control_receipt\<lparr>holding_receipt_account := 4\<rparr>) \<noteq>
           holding_receipt_commitment trust_domain_v3 issue_control_receipt"
    using holding_receipt_commitment_is_injective[of trust_domain_v3
        "issue_control_receipt\<lparr>holding_receipt_account := 4\<rparr>" trust_domain_v3
        issue_control_receipt] ACCOUNT
    by auto
  have C: "holding_state_commitment trust_domain_v3 0 5 0 0 1 7 \<noteq>
           holding_state_commitment trust_domain_v3 0 5 0 0 1 6"
    using holding_state_commitment_is_injective[of trust_domain_v3 0 5 0 0 1 7 trust_domain_v3
        0 5 0 0 1 6] by auto
  show ?thesis using A B C HASH STATE by simp
qed

subsection \<open>Requests the rules refuse\<close>

text \<open>Every refused request stands next to an admitted one that differs from it in one
  respect, which each block names.  A refused request whose words differ from an admitted
  one carries its own derived identifier, so the identifier is not what refuses it.\<close>

text \<open>Domain and identifier: the same request with another domain, and requests whose
  identifier is not derived from them (the identifier of another request, the zero
  identifier, and the identifier derived for another endpoint address).\<close>

theorem holding_domain_and_identifier_controls:
  "holding_admitted control_endpoint approving_answers holding_initial 9 1
     (holding_request 18 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (control_complete ((holding_request_body 18 TRUST_ISSUE 3 5)\<lparr>holding_domain := 2\<rparr>)) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       ((holding_request 18 TRUST_ISSUE 3 5)\<lparr>holding_operation_id :=
          holding_operation_id (holding_request 19 TRUST_ISSUE 3 5)\<rparr>) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       ((holding_request 18 TRUST_ISSUE 3 5)\<lparr>holding_operation_id := 0\<rparr>) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (complete_holding_request 78 1 (holding_request_body 18 TRUST_ISSUE 3 5))"
proof -
  have ADMITTED: "holding_admitted control_endpoint approving_answers holding_initial 9 1
      (holding_request 18 TRUST_ISSUE 3 5)"
    by (simp add: holding_admission holding_compute)
  have DOMAIN: "\<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
      (control_complete ((holding_request_body 18 TRUST_ISSUE 3 5)\<lparr>holding_domain := 2\<rparr>))"
    by (rule holding_with_another_domain_is_not_admitted)
       (simp add: holding_request_compute trust_domain_v3_def)
  have OTHER: "\<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
      ((holding_request 18 TRUST_ISSUE 3 5)\<lparr>holding_operation_id :=
         holding_operation_id (holding_request 19 TRUST_ISSUE 3 5)\<rparr>)"
    by (rule holding_with_an_identifier_not_derived_is_not_admitted)
       (simp add: holding_request_compute holding_operation_id_derivation_ignores_the_identifier)
  have ZERO: "\<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
      ((holding_request 18 TRUST_ISSUE 3 5)\<lparr>holding_operation_id := 0\<rparr>)"
    by (rule holding_with_an_identifier_not_derived_is_not_admitted)
       (simp add: derived_identifier_is_not_zero derived_identifier_is_not_zero[THEN not_sym])
  have ENDPOINT: "\<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
      (complete_holding_request 78 1 (holding_request_body 18 TRUST_ISSUE 3 5))"
    by (rule request_completed_for_another_endpoint_is_not_admitted)
       (simp add: control_endpoint_def)
  show ?thesis using ADMITTED DOMAIN OTHER ZERO ENDPOINT by blast
qed

text \<open>Field rules: a zero account, a zero amount, a zero reference commitment, and a
  counterparty on an ISSUE or a REDEEM.\<close>

theorem holding_field_rule_controls:
  "holding_admitted control_endpoint approving_answers holding_initial 9 1
     (holding_request 18 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (holding_request 18 TRUST_ISSUE 0 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (holding_request 18 TRUST_ISSUE 3 0) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (control_complete
          ((holding_request_body 18 TRUST_ISSUE 3 5)\<lparr>holding_reference_commitment := 0\<rparr>)) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (control_complete ((holding_request_body 18 TRUST_ISSUE 3 5)\<lparr>holding_counterparty := 4\<rparr>)) \<and>
   holding_admitted control_endpoint approving_answers holding_issued 9 1
     (holding_request 19 TRUST_REDEEM 3 2) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_issued 9 1
       (control_complete ((holding_request_body 19 TRUST_REDEEM 3 2)\<lparr>holding_counterparty := 4\<rparr>))"
  by (simp add: holding_admission holding_compute)

text \<open>State rules: a REDEEM above the ordinary capacity of its account; a REDEEM of the
  token a custodian holds as custody backing, which the same state with that custody backing
  cleared admits; and an ISSUE that would take the total supply, which is 1, above the
  largest uint256 value.\<close>

theorem holding_state_rule_controls:
  "holding_admitted control_endpoint approving_answers holding_issued 9 1
     (holding_request 13 TRUST_REDEEM 3 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_issued 9 1
       (holding_request 13 TRUST_REDEEM 3 6) \<and>
   physical_balances holding_initial 2 = 1 \<and> custody_backing holding_initial 2 = 1 \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (holding_request 13 TRUST_REDEEM 2 1) \<and>
   holding_admitted control_endpoint approving_answers
     (holding_initial\<lparr>custody_backing := (custody_backing holding_initial)(2 := 0)\<rparr>) 9 1
     (holding_request 13 TRUST_REDEEM 2 1) \<and>
   holding_admitted control_endpoint approving_answers holding_initial 9 1
     (holding_request 14 TRUST_ISSUE 3 (2 ^ 256 - 2)) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (holding_request 14 TRUST_ISSUE 3 (2 ^ 256 - 1))"
  by (simp add: holding_admission holding_compute)

definition holding_restricted :: trust_compositional_state where
  "holding_restricted = rotate_issuer_authority sc_restricted 7 9 True"

text \<open>A restricted account takes no ISSUE and gives no REDEEM; the same requests are
  admitted when only its restriction flag is cleared.\<close>

theorem restricted_account_holding_controls_rejected:
  "restriction_flags holding_restricted 1 \<and> physical_balances holding_restricted 1 = 1 \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_restricted 9 1
       (holding_request 22 TRUST_ISSUE 1 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_restricted 9 1
       (holding_request 23 TRUST_REDEEM 1 1) \<and>
   holding_admitted control_endpoint approving_answers
     (holding_restricted\<lparr>restriction_flags := (restriction_flags holding_restricted)(1 := False)\<rparr>)
     9 1 (holding_request 22 TRUST_ISSUE 1 5) \<and>
   holding_admitted control_endpoint approving_answers
     (holding_restricted\<lparr>restriction_flags := (restriction_flags holding_restricted)(1 := False)\<rparr>)
     9 1 (holding_request 23 TRUST_REDEEM 1 1) \<and>
   holding_admitted control_endpoint approving_answers holding_restricted 9 1
     (holding_request 24 TRUST_ISSUE 3 5)"
  by (simp add: holding_admission holding_restricted_def rotate_issuer_authority_def
      holding_request_compute approving_answers_def restrict_compute)

text \<open>Replay: the applied request submitted again, and another request that reuses the
  consumed holding nonce.  A derived identifier names one request, so a request that
  carried the applied identifier of another request would not carry its own, which the
  domain and identifier controls refuse.\<close>

theorem holding_replay_controls:
  "holding_admitted control_endpoint approving_answers holding_initial 9 1
     (holding_request 11 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_issued 9 1
       (holding_request 11 TRUST_ISSUE 3 5) \<and>
   holding_admitted control_endpoint approving_answers holding_issued 9 1
     (holding_request 16 TRUST_ISSUE 3 6) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_issued 9 1
       (holding_request 11 TRUST_ISSUE 3 6)"
  by (simp add: holding_admission holding_compute)

text \<open>Issuer authority: a sender that is the registered command authority and not the
  registered issuer account, a reference that exists only in the command register, a stale
  issuer authority epoch, and an inactive issuer authority.\<close>

theorem holding_authority_controls:
  "holding_admitted control_endpoint approving_answers holding_initial 9 1
     (holding_request 14 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 1 1
       (holding_request 14 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (control_complete ((holding_request_body 14 TRUST_ISSUE 3 5)\<lparr>holding_authority_ref := 1\<rparr>)) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (control_complete ((holding_request_body 14 TRUST_ISSUE 3 5)\<lparr>holding_authority_epoch := 2\<rparr>)) \<and>
   holding_admitted control_endpoint approving_answers
     (rotate_issuer_authority holding_initial 7 9 True) 9 1
     (control_complete ((holding_request_body 14 TRUST_ISSUE 3 5)\<lparr>holding_authority_epoch := 2\<rparr>)) \<and>
   \<not> holding_admitted control_endpoint approving_answers
       (rotate_issuer_authority holding_initial 7 9 False) 9 1
       (control_complete ((holding_request_body 14 TRUST_ISSUE 3 5)\<lparr>holding_authority_epoch := 2\<rparr>)) \<and>
   map_option authority_account (authorities holding_initial 1) = Some 1 \<and>
   issuer_authorities holding_initial 1 = None \<and> authorities holding_initial 7 = None"
  by (simp add: holding_admission holding_compute)

text \<open>Dependency currentness and the validity window.\<close>

theorem holding_dependency_and_window_controls:
  "holding_admitted control_endpoint approving_answers holding_initial 9 1
     (holding_request 20 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 3
       (holding_request 20 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (control_complete ((holding_request_body 20 TRUST_ISSUE 3 5)\<lparr>holding_valid_after := 2\<rparr>)) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (control_complete ((holding_request_body 20 TRUST_ISSUE 3 5)\<lparr>holding_dependency_epoch := 2\<rparr>)) \<and>
   \<not> holding_admitted control_endpoint approving_answers holding_initial 9 1
       (control_complete ((holding_request_body 20 TRUST_ISSUE 3 5)\<lparr>holding_dependency_root := 5\<rparr>))"
  by (simp add: holding_admission holding_compute)

text \<open>Consultations: a denial by the IDENTITY binding, a denial by the POLICY binding, and
  an operational failure of the IDENTITY binding refuse an ISSUE; none of them concerns a
  REDEEM, which consults no binding.\<close>

theorem holding_consultation_controls:
  "holding_admitted control_endpoint approving_answers holding_initial 9 1
     (holding_request 17 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint identity_denying_answers holding_initial 9 1
       (holding_request 17 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint policy_denying_answers holding_initial 9 1
       (holding_request 17 TRUST_ISSUE 3 5) \<and>
   \<not> holding_admitted control_endpoint identity_failing_answers holding_initial 9 1
       (holding_request 17 TRUST_ISSUE 3 5) \<and>
   holding_admitted control_endpoint identity_denying_answers holding_issued 9 1
     (holding_request 12 TRUST_REDEEM 3 2) \<and>
   holding_admitted control_endpoint policy_denying_answers holding_issued 9 1
     (holding_request 12 TRUST_REDEEM 3 2) \<and>
   holding_admitted control_endpoint identity_failing_answers holding_issued 9 1
     (holding_request 12 TRUST_REDEEM 3 2)"
  by (simp add: holding_admission holding_compute)

theorem rejected_holding_control_changes_nothing:
  "holding_transition control_endpoint approving_answers holding_initial 9 1
     (holding_request 13 TRUST_REDEEM 2 1) (holding_receipt_witness 13) = holding_initial \<and>
   holding_transition control_endpoint identity_denying_answers holding_initial 9 1
     (holding_request 17 TRUST_ISSUE 3 5) (holding_receipt_witness 17) = holding_initial"
  using holding_state_rule_controls holding_consultation_controls
  by (simp add: holding_transition_def)

subsection \<open>Holding steps in the linked run\<close>

definition sc_holding_step ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> trust_holding_witness \<Rightarrow>
   trust_transaction_abstraction"
where
  "sc_holding_step st cmd w =
     \<lparr>abstraction_pre_state = st,
      abstraction_post_state = holding_success_state st cmd w,
      abstraction_sender = 9, abstraction_time = 1,
      abstraction_command = Some (TRUST_Holding cmd),
      abstraction_outcome = TRUST_Abstract_Applied,
      abstraction_forward_witness = None, abstraction_reversal_witness = None,
      abstraction_effect_logs = [], abstraction_holding_witness = Some w\<rparr>"

lemma holding_control_is_model_step:
  assumes "holding_admitted endpoint answers st 9 1 cmd"
  shows "model_transaction_step endpoint (sc_holding_step st cmd w)"
  using assms
  by (auto simp: sc_holding_step_def model_transaction_step_def expected_holding_state_def)

text \<open>A step that reports a refused holding request as applied is not a model step.\<close>

theorem refused_holding_request_is_not_an_applied_step:
  "\<not> model_transaction_step control_endpoint
       (sc_holding_step holding_initial (holding_request 13 TRUST_REDEEM 2 1)
          (holding_receipt_witness 13))"
proof -
  have NONE: "\<And>answers. \<not> holding_admitted control_endpoint answers holding_initial 9 1
      (holding_request 13 TRUST_REDEEM 2 1)"
    by (simp add: holding_admission holding_compute)
  show ?thesis
    using NONE
    by (auto simp: sc_holding_step_def model_transaction_step_def expected_holding_state_def
        expected_success_state_def)
qed

definition holding_then_released :: trust_compositional_state where
  "holding_then_released =
     reversal_success_state holding_issued (v3_release 3)
       (sc_reversal_witness holding_issued (v3_release 3))"

theorem release_after_issue_control_admitted:
  "reversal_admitted holding_issued 1 1 (v3_release 3)
     (sc_reversal_witness holding_issued (v3_release 3))"
  by (simp add: reversal_control_admission holding_compute record_at_def)

theorem linked_issue_then_release_to_another_account_control:
  "linked_run control_endpoint holding_initial
     [sc_holding_step holding_initial (holding_request 11 TRUST_ISSUE 3 5) (holding_receipt_witness 11),
      sc_reverse_step holding_issued (v3_release 3)] holding_then_released"
  using holding_control_is_model_step[OF issue_control_admitted, of "holding_receipt_witness 11"]
    reversal_control_is_model_step[OF release_after_issue_control_admitted]
  by (simp add: sc_holding_step_def sc_reverse_step_def holding_issued_def holding_then_released_def)

theorem mixed_run_control_state_wf:
  "\<exists>A C. {1,2} \<subseteq> A \<and> state_wf A C holding_then_released"
  using linked_run_preserves_state_wf[OF holding_control_state_wf(1)
      linked_issue_then_release_to_another_account_control]
  by blast

theorem mixed_run_control_values:
  "physical_balances holding_then_released 3 = 6 \<and>
   compositional_total_supply holding_then_released = 6 \<and>
   custody_backing holding_then_released 2 = 0 \<and>
   holding_receipt_hashes holding_then_released
     (holding_operation_id (holding_request 11 TRUST_ISSUE 3 5)) =
     Some (holding_receipt_hash issue_control_receipt)"
proof -
  have KEPT: "holding_receipt_hashes holding_then_released = holding_receipt_hashes holding_issued"
    unfolding holding_then_released_def
    using reversal_command_keeps_the_holding_registers by blast
  have STORED: "holding_receipt_hashes holding_issued
                  (holding_operation_id (holding_request 11 TRUST_ISSUE 3 5)) =
                Some (holding_receipt_hash issue_control_receipt)"
    using holding_receipt_control_is_stored_and_recomputes by simp
  have VALUES: "physical_balances holding_then_released 3 = 6 \<and>
                compositional_total_supply holding_then_released = 6 \<and>
                custody_backing holding_then_released 2 = 0"
    by (simp add: holding_then_released_def holding_compute record_at_def)
  show ?thesis using KEPT STORED VALUES by simp
qed

theorem mixed_run_control_stays_within_uint256:
  "compositional_total_supply holding_then_released \<le> uint256_limit \<and>
   (\<forall>account. physical_balances holding_then_released account \<le> uint256_limit)"
proof -
  have START: "compositional_total_supply holding_initial \<le> uint256_limit"
    by (simp add: holding_compute uint256_limit_def)
  show ?thesis
    using linked_run_keeps_supply_within_uint256[OF
        linked_issue_then_release_to_another_account_control START]
      linked_run_keeps_every_balance_within_uint256[OF holding_control_state_wf(1)
        linked_issue_then_release_to_another_account_control START]
    by blast
qed

theorem holding_step_has_no_kernel_receipt:
  "snd (snd (step_observation
     (sc_holding_step holding_initial (holding_request 11 TRUST_ISSUE 3 5) (holding_receipt_witness 11)))) = None"
  by (simp add: step_observation_def sc_holding_step_def abstraction_receipt_def)

subsection \<open>Removal controls of the holding rules\<close>

text \<open>The custodian of the control seizure holds one token, all of it custody backing.\<close>

theorem redeem_above_capacity_breaks_custody_accounting:
  "1 \<le> physical_balances obstruction_seized 2 \<and>
   ordinary_available obstruction_seized 2 = 0 \<and>
   state_wf {1,2} {1} obstruction_seized \<and>
   \<not> accounting_state_wf {1,2} {1} (redeem_effect obstruction_seized 2 1)"
proof -
  have BAL: "1 \<le> physical_balances obstruction_seized 2"
    by (simp add: obstruction_compute)
  have AVAIL: "ordinary_available obstruction_seized 2 = 0"
    by (simp add: ordinary_available_def required_floor_def own_frozen_floor_def own_physical_def
        obstruction_compute)
  have BROKEN: "\<not> custody_backing (redeem_effect obstruction_seized 2 1) 2 \<le>
                  physical_balances (redeem_effect obstruction_seized 2 1) 2"
    by (simp add: redeem_effect_def obstruction_compute)
  have NOCONS: "\<not> custody_consistent {1} (redeem_effect obstruction_seized 2 1)"
    using BROKEN unfolding custody_consistent_def by blast
  have NOACC: "\<not> accounting_state_wf {1,2} {1} (redeem_effect obstruction_seized 2 1)"
    using NOCONS unfolding accounting_state_wf_def by blast
  show ?thesis using BAL AVAIL seize_control_state_wf NOACC by blast
qed

text \<open>An account whose frozen target covers its whole balance has no ordinary capacity;
  a redemption of one token would lower its frozen floor.\<close>

theorem redeem_above_capacity_spends_the_frozen_floor:
  "ordinary_available sc_one 1 = 0 \<and>
   own_frozen_floor sc_one 1 = 1 \<and>
   own_frozen_floor (redeem_effect sc_one 1 1) 1 = 0"
  by (simp add: ordinary_available_def required_floor_def own_frozen_floor_def own_physical_def
      redeem_effect_def sc_compute)

definition issue_writing_the_frozen_target ::
  "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_compositional_state"
where
  "issue_writing_the_frozen_target st account amount =
     (issue_effect st account amount)\<lparr>frozen_targets := (frozen_targets st)(account := 0)\<rparr>"

theorem holding_write_to_a_frozen_target_breaks_structure:
  "regulatory_structure_wf (issue_effect sc_one 1 5) \<and>
   \<not> regulatory_structure_wf (issue_writing_the_frozen_target sc_one 1 5)"
proof -
  have KEPT: "regulatory_structure_wf (issue_effect sc_one 1 5)"
    using first_above_supply_structure by (simp add: issue_effect_preserves_structure)
  have BROKEN: "\<not> regulatory_structure_wf (issue_writing_the_frozen_target sc_one 1 5)"
    by (simp add: issue_writing_the_frozen_target_def issue_effect_def structure_defs sc_compute)
  show ?thesis using KEPT BROKEN by blast
qed

text \<open>An ISSUE that skipped the supply bound would leave the uint256 range: the bound is
  what keeps the total supply representable.\<close>

theorem issue_without_the_supply_bound_would_leave_uint256:
  "compositional_total_supply holding_initial = 1 \<and>
   \<not> compositional_total_supply (issue_effect holding_initial 3 (2 ^ 256 - 1)) \<le> uint256_limit"
  by (simp add: issue_effect_def holding_compute uint256_limit_def)

end
