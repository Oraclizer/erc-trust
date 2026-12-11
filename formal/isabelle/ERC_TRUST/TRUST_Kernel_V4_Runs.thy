(* SPDX-License-Identifier: BSD-3-Clause *)
theory TRUST_Kernel_V4_Runs
  imports TRUST_Kernel_V4_Transaction
begin

section \<open>Admission and observations of custody and disposition commands\<close>

datatype v4_execution_profile = V4_Native | V4_ERC3643

definition v4_forward_digest ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_forward_command \<Rightarrow> trust_hash" where
  "v4_forward_digest endpoint chain cmd =
    list_encode (command_identifier_preimage (forward_domain cmd) endpoint chain
      [forward_domain cmd, forward_action_id cmd, solidity_action_code (forward_action cmd),
       forward_subject cmd, forward_source cmd, forward_destination cmd, forward_custodian cmd,
       forward_amount cmd, forward_case cmd, forward_dependency_root cmd, forward_dependency_epoch cmd,
       forward_provenance_commitment cmd, forward_settlement_commitment cmd, forward_proceeds_commitment cmd,
       forward_entitlement_commitment cmd, forward_authority_ref cmd, forward_authority_epoch cmd,
       forward_nonce cmd, forward_valid_after cmd, forward_valid_before cmd])"

definition v4_reversal_digest ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_reversal_command \<Rightarrow> trust_hash" where
  "v4_reversal_digest endpoint chain cmd =
    list_encode (command_identifier_preimage (reversal_domain cmd) endpoint chain
      [reversal_domain cmd, reversal_id cmd, reversal_original_action_id cmd,
       solidity_reversal_code (reversal_kind cmd), reversal_destination cmd,
       reversal_dependency_root cmd, reversal_dependency_epoch cmd, reversal_provenance_commitment cmd,
       reversal_authority_ref cmd, reversal_authority_epoch cmd, reversal_nonce cmd,
       reversal_valid_after cmd, reversal_valid_before cmd])"

definition v4_forward_query ::
  "trust_binding_kind \<Rightarrow> trust_forward_command \<Rightarrow> trust_consultation" where
  "v4_forward_query kind cmd =
     \<lparr>consultation_kind = kind, consultation_operation = solidity_action_code (forward_action cmd),
      consultation_subject = forward_subject cmd, consultation_destination = forward_destination cmd,
      consultation_amount = forward_amount cmd\<rparr>"

definition v4_forward_queries ::
  "v4_execution_profile \<Rightarrow> trust_forward_command \<Rightarrow> trust_consultation list" where
  "v4_forward_queries prof cmd =
    map (\<lambda>kind. v4_forward_query kind cmd)
      (case prof of V4_ERC3643 \<Rightarrow> [TRUST_IDENTITY]
       | V4_Native \<Rightarrow> [TRUST_POLICY, TRUST_IDENTITY] @
          (if forward_action cmd = Legal_Liquidate then [TRUST_SETTLEMENT]
           else if forward_action cmd = Legal_Recover then [TRUST_ENTITLEMENT] else []))"

record v4_upstream_reads =
  v4_read_token :: trust_address
  v4_read_manifest :: trust_hash
  v4_read_assessment_holder :: trust_address
  v4_read_stored_custody_holder :: trust_address
  v4_read_mirror :: "trust_address \<Rightarrow> v4_upstream_view"

record v4_movement_observation =
  v4_movement_subject :: v4_observation
  v4_movement_case :: compositional_case
  v4_movement_custody :: "compositional_custody option"
  v4_movement_source :: v4_observation
  v4_movement_destination :: v4_observation
  v4_movement_upstream_reads :: v4_upstream_reads

definition v4_movement_observe ::
  "v4_kernel_state \<Rightarrow> v4_upstream_reads \<Rightarrow> compositional_receipt \<Rightarrow> v4_movement_observation" where
  "v4_movement_observe state observed receipt =
    (let core = v4_core state; key = compositional_case receipt; ledger = v4_overlays state in
      \<lparr>v4_movement_subject = v4_observe core ledger (compositional_subject receipt) key,
       v4_movement_case = case_records core key, v4_movement_custody = custody_records core key,
       v4_movement_source = v4_observe core ledger (compositional_source receipt) key,
       v4_movement_destination = v4_observe core ledger (compositional_destination receipt) key,
       v4_movement_upstream_reads = observed\<rparr>)"

text \<open>The profile supplies the observation encoding. The inputs include the
  supply and the affected addresses, and distinguish actual upstream reads
  from their targets so that a balance credit can precede synchronization.\<close>

definition v4_movement_receipt_bound ::
  "(v4_movement_observation \<Rightarrow> trust_hash) \<Rightarrow> v4_kernel_state \<Rightarrow>
   v4_kernel_state \<Rightarrow> v4_upstream_reads \<Rightarrow> v4_upstream_reads \<Rightarrow> compositional_receipt \<Rightarrow> bool" where
  "v4_movement_receipt_bound encode state post before after receipt \<longleftrightarrow>
     compositional_pre_observation receipt = encode (v4_movement_observe state before receipt) \<and>
     compositional_post_observation receipt = encode (v4_movement_observe post after receipt)"

definition v4_upstream_movement_synced ::
  "v4_execution_profile \<Rightarrow> v4_kernel_state \<Rightarrow> v4_upstream_reads \<Rightarrow> compositional_receipt \<Rightarrow> bool" where
  "v4_upstream_movement_synced profile post after receipt \<longleftrightarrow>
    (case profile of V4_Native \<Rightarrow> True
     | V4_ERC3643 \<Rightarrow>
       v4_read_mirror after (compositional_source receipt) = v4_sync_upstream post (compositional_source receipt) \<and>
       v4_read_mirror after (compositional_destination receipt) = v4_sync_upstream post (compositional_destination receipt))"

fun v4_applicable_evidence :: "dependency_classification \<Rightarrow> trust_hash" where
  "v4_applicable_evidence (Dependency_Applicable evidence) = evidence"
| "v4_applicable_evidence _ = 0"

definition v4_movement_evidence ::
  "v4_execution_profile \<Rightarrow> v4_upstream_reads \<Rightarrow> trust_hash \<Rightarrow> trust_hash \<Rightarrow>
   trust_dependency_answers \<Rightarrow> trust_consultation list \<Rightarrow> trust_hash" where
  "v4_movement_evidence profile before root digest answers queries =
    (case profile of
        V4_Native \<Rightarrow> (case map (\<lambda>q. v4_applicable_evidence (answers q)) queries of
          [] \<Rightarrow> 0 | first # others \<Rightarrow>
            foldl (\<lambda>acc evidence. list_encode [acc, evidence]) first others)
      | V4_ERC3643 \<Rightarrow> list_encode [v4_read_manifest before, root, digest, 2, v4_read_assessment_holder before])"

lemma v4_adapter_assessment_evidence_is_separate_from_stored_holder:
  "v4_movement_evidence V4_ERC3643
     (before\<lparr>v4_read_stored_custody_holder := holder\<rparr>)
     root digest answers queries =
   v4_movement_evidence V4_ERC3643 before root digest answers queries"
  by (simp add: v4_movement_evidence_def)

lemma v4_movement_observes_the_stored_custody_holder:
  "v4_read_stored_custody_holder
      (v4_movement_upstream_reads (v4_movement_observe state before receipt)) =
   v4_read_stored_custody_holder before"
  by (simp add: v4_movement_observe_def Let_def)

definition v4_release_queries ::
  "v4_execution_profile \<Rightarrow> v4_kernel_state \<Rightarrow> trust_reversal_command \<Rightarrow> trust_consultation list" where
  "v4_release_queries prof state cmd =
    (let core = v4_core state in case reversal_original core cmd of None \<Rightarrow> []
       | Some original \<Rightarrow> (case custody_records core (abstract_case original) of None \<Rightarrow> []
          | Some custody \<Rightarrow> filter (\<lambda>q. prof = V4_Native \<or> consultation_kind q \<noteq> TRUST_POLICY)
                      (release_consultations cmd original custody)))"

definition v4_forward_holder_bound ::
  "v4_execution_profile \<Rightarrow> v4_kernel_state \<Rightarrow> trust_forward_command \<Rightarrow>
   v4_upstream_reads \<Rightarrow> v4_upstream_reads \<Rightarrow> bool" where
  "v4_forward_holder_bound prof state cmd before after \<longleftrightarrow>
     (case prof of V4_Native \<Rightarrow> True | V4_ERC3643 \<Rightarrow>
       (case forward_action cmd of
         Legal_Seize \<Rightarrow> v4_read_assessment_holder before \<noteq> 0 \<and>
            v4_read_stored_custody_holder after = v4_read_assessment_holder before
       | Legal_Confiscate \<Rightarrow> v4_read_assessment_holder before = 0 \<and>
            v4_read_stored_custody_holder after = v4_read_stored_custody_holder before
       | Legal_Liquidate \<Rightarrow> v4_read_assessment_holder before = 0 \<and>
            v4_read_stored_custody_holder after = v4_read_stored_custody_holder before
       | Legal_Recover \<Rightarrow> v4_read_stored_custody_holder after = v4_read_stored_custody_holder before \<and>
            (case custody_records (v4_core state) (forward_case cmd) of None \<Rightarrow> True
             | Some custody \<Rightarrow> custody_active custody \<longrightarrow>
                  v4_read_assessment_holder before = v4_read_stored_custody_holder before)
       | _ \<Rightarrow> False))"

definition v4_release_holder_bound ::
  "v4_execution_profile \<Rightarrow> v4_upstream_reads \<Rightarrow> v4_upstream_reads \<Rightarrow> bool" where
  "v4_release_holder_bound prof before after \<longleftrightarrow>
    (prof = V4_ERC3643 \<longrightarrow>
       v4_read_assessment_holder before = v4_read_stored_custody_holder before \<and>
       v4_read_stored_custody_holder after = v4_read_stored_custody_holder before)"

definition v4_submit_forward ::
  "v4_execution_profile \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow>
   (trust_hash \<Rightarrow> trust_dependency_answers) \<Rightarrow> (v4_movement_observation \<Rightarrow> trust_hash) \<Rightarrow>
   v4_upstream_reads \<Rightarrow> v4_upstream_reads \<Rightarrow>
   v4_kernel_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_forward_command \<Rightarrow>
   trust_success_witness \<Rightarrow> v4_kernel_state option" where
  "v4_submit_forward prof endpoint chain answers encode before after state sender time cmd witness =
    (let digest = v4_forward_digest endpoint chain cmd; queries = v4_forward_queries prof cmd;
         receipt = witness_receipt witness in
      if forward_action_id cmd = v4_forward_digest endpoint chain (cmd\<lparr>forward_action_id := 0\<rparr>) \<and>
         witness_command_hash witness = digest \<and>
         list_all (consultation_applicable (answers digest)) queries \<and>
         witness_evidence_hash witness = v4_movement_evidence prof before (forward_dependency_root cmd) digest (answers digest) queries \<and>
         v4_forward_holder_bound prof state cmd before after
      then (case v4_custody_forward state sender time cmd witness of None \<Rightarrow> None
           | Some post \<Rightarrow> if v4_movement_receipt_bound encode state post before after receipt \<and>
                  v4_upstream_movement_synced prof post after receipt then Some post else None)
      else None)"

definition v4_submit_release ::
  "v4_execution_profile \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow>
   (trust_hash \<Rightarrow> trust_dependency_answers) \<Rightarrow> (v4_movement_observation \<Rightarrow> trust_hash) \<Rightarrow>
   v4_upstream_reads \<Rightarrow> v4_upstream_reads \<Rightarrow>
   v4_kernel_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_reversal_command \<Rightarrow>
   trust_reversal_witness \<Rightarrow> v4_kernel_state option" where
  "v4_submit_release prof endpoint chain answers encode before after state sender time cmd witness =
    (let digest = v4_reversal_digest endpoint chain cmd; receipt = reversal_witness_receipt witness in
     if reversal_id cmd = v4_reversal_digest endpoint chain (cmd\<lparr>reversal_id := 0\<rparr>) \<and>
        reversal_witness_command_hash witness = digest \<and>
        reversal_witness_evidence_hash witness = v4_movement_evidence prof before (reversal_dependency_root cmd) digest
                                   (answers digest) (v4_release_queries prof state cmd) \<and> v4_release_holder_bound prof before after
     then (let admitted = (\<lambda>q. if prof = V4_ERC3643 \<and> consultation_kind q = TRUST_POLICY
                     then Dependency_Applicable 0 else answers digest q)
           in case v4_custody_release admitted state sender time cmd witness of
              None \<Rightarrow> None
            | Some post \<Rightarrow> if v4_movement_receipt_bound encode state post before after receipt \<and>
                  v4_upstream_movement_synced prof post after receipt then Some post else None)
     else None)"

lemma v4_forward_consults_before_changing_state:
  "\<not> list_all (consultation_applicable (answers (v4_forward_digest endpoint chain cmd))) (v4_forward_queries prof cmd) \<Longrightarrow>
     v4_submit_forward prof endpoint chain answers encode before after state sender time cmd witness = None"
  by (simp add: v4_submit_forward_def Let_def)

lemma v4_forward_receipt_uses_pre_and_post_observations:
  assumes "v4_submit_forward prof endpoint chain answers encode before after state sender time cmd witness = Some post"
  shows "v4_movement_receipt_bound encode state post before after (witness_receipt witness)"
    and "v4_overlays post = v4_overlays state"
    and "v4_upstream_movement_synced prof post after (witness_receipt witness)"
  using assms v4_custody_forward_preserves_aggregate_and_supply(1)
  by (auto simp: v4_submit_forward_def Let_def split: option.splits if_splits)+

lemma v4_release_receipt_uses_pre_and_post_observations:
  assumes "v4_submit_release prof endpoint chain answers encode before after state sender time cmd witness = Some post"
  shows "v4_movement_receipt_bound encode state post before after (reversal_witness_receipt witness)"
    and "v4_overlays post = v4_overlays state"
    and "v4_upstream_movement_synced prof post after (reversal_witness_receipt witness)"
  using assms v4_custody_release_preserves_aggregate_and_supply(1)
  by (auto simp: v4_submit_release_def Let_def split: option.splits if_splits)+

lemma v4_adapter_forward_holder_observation:
  assumes "v4_submit_forward V4_ERC3643 endpoint chain answers encode before after state sender time cmd witness = Some post"
  shows "forward_action cmd = Legal_Seize \<Longrightarrow>
     v4_read_stored_custody_holder after = v4_read_assessment_holder before"
    and "forward_action cmd \<in> {Legal_Confiscate, Legal_Liquidate} \<Longrightarrow>
     v4_read_assessment_holder before = 0 \<and> v4_read_stored_custody_holder after = v4_read_stored_custody_holder before"
  using assms by (auto simp: v4_submit_forward_def v4_forward_holder_bound_def Let_def split: option.splits if_splits)+

section \<open>Execution from initial or declared imported state\<close>

definition v4_initialized ::
  "trust_compositional_state \<Rightarrow> v4_overlay_ledger \<Rightarrow> (trust_action_id \<Rightarrow> trust_case_id option) \<Rightarrow> v4_kernel_state" where
  "v4_initialized core ledger registry =
    \<lparr>v4_core = core, v4_overlays = ledger, v4_overlay_action_cases = registry, v4_overlay_receipts = (\<lambda>_. None)\<rparr>"

definition v4_import_admitted :: "trust_compositional_state \<Rightarrow> v4_overlay_ledger \<Rightarrow> (trust_action_id \<Rightarrow> trust_case_id option) \<Rightarrow> bool" where
  "v4_import_admitted core ledger registry \<longleftrightarrow>
      v4_ledger_wf ledger \<and> v4_valid_histories ledger \<and>
      (\<forall>key c. v4_cases ledger key = Some c \<longrightarrow>
          key \<noteq> 0 \<and> v4_case_subject c \<noteq> 0 \<and> v4_case_authority c \<noteq> 0 \<and>
          length (v4_case_history c) = 1 \<and> v4_case_generation c = 1 \<and>
          case_phase (case_records core key) = Case_None) \<and>
      (\<forall>action key. registry action = Some key \<longleftrightarrow>
          (\<exists>c amount. v4_cases ledger key = Some c \<and> v4_case_history c = [(action, amount)]
              \<and> action \<noteq> 0 \<and> action_records core action = None)) \<and>
      (\<forall>key c action amount. v4_cases ledger key = Some c \<and> v4_case_history c = [(action, amount)]
           \<longrightarrow> registry action = Some key) \<and>
      (\<forall>subject. v4_target ledger subject \<le> uint256_limit)"

lemma v4_imported_action_identifies_one_case:
  assumes accepted: "v4_import_admitted core ledger registry"
    and left: "v4_cases ledger first = Some c" "v4_case_history c = [(action, a)]"
    and right: "v4_cases ledger second = Some d" "v4_case_history d = [(action, b)]"
  shows "first = second"
proof -
  have keys: "registry action = Some first" "registry action = Some second"
    using accepted left right unfolding v4_import_admitted_def by blast+
  from keys show ?thesis by simp
qed

inductive v4_reachable :: "v4_execution_profile \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> v4_kernel_state \<Rightarrow> bool"
  for profile endpoint chain where
  empty: "v4_reachable profile endpoint chain (v4_initialized core v4_empty_ledger (\<lambda>_. None))"
| imported: "\<lbrakk>v4_import_admitted core ledger registry; profile = V4_ERC3643\<rbrakk> \<Longrightarrow> v4_reachable profile endpoint chain (v4_initialized core ledger registry)"
| native_overlay: "\<lbrakk>v4_reachable profile endpoint chain state;
      v4_native_apply_overlay answers uint256_limit endpoint chain time state sender request = Some post; profile = V4_Native\<rbrakk>
      \<Longrightarrow> v4_reachable profile endpoint chain post"
| adapter_overlay: "\<lbrakk>v4_reachable profile endpoint chain state;
      v4_adapter_apply_overlay uint256_limit endpoint chain time state sender request manifest actual = Some (post, actual); profile = V4_ERC3643\<rbrakk>
      \<Longrightarrow> v4_reachable profile endpoint chain post"
| forward: "\<lbrakk>v4_reachable profile endpoint chain state;
      v4_submit_forward profile endpoint chain answers encode before after state sender time cmd witness = Some post\<rbrakk>
      \<Longrightarrow> v4_reachable profile endpoint chain post"
| release: "\<lbrakk>v4_reachable profile endpoint chain state;
      v4_submit_release profile endpoint chain answers encode before after state sender time cmd witness = Some post\<rbrakk>
      \<Longrightarrow> v4_reachable profile endpoint chain post"
| holding: "\<lbrakk>v4_reachable profile endpoint chain state;
      v4_apply_holding endpoint chain answers state sender time cmd witness = Some post\<rbrakk>
      \<Longrightarrow> v4_reachable profile endpoint chain post"
| ordinary: "\<lbrakk>v4_reachable profile endpoint chain state; v4_ordinary_transfer state src dst amount = Some post\<rbrakk>
      \<Longrightarrow> v4_reachable profile endpoint chain post"
| rotate: "v4_reachable profile endpoint chain state \<Longrightarrow>
      v4_reachable profile endpoint chain (state\<lparr>v4_core := rotate_authority (v4_core state) ref new_account active\<rparr>)"

definition v4_invariant :: "v4_kernel_state \<Rightarrow> bool" where
  "v4_invariant state \<longleftrightarrow> v4_ledger_wf (v4_overlays state) \<and> v4_valid_histories (v4_overlays state)"

lemma v4_apply_overlay_preserves_invariant:
  assumes "v4_invariant state" "v4_apply_overlay limit endpoint chain time state sender req = Some post"
  shows "v4_invariant post"
  using assms v4_step_preserves_ledger_wf v4_step_preserves_valid_histories
  by (auto simp: v4_invariant_def v4_apply_overlay_def split: if_splits option.splits prod.splits)

lemma v4_native_apply_preserves_invariant:
  assumes inv: "v4_invariant state"
      and applied: "v4_native_apply_overlay answers limit endpoint chain time state sender req = Some post"
  shows "v4_invariant post"
proof -
  from applied obtain middle where common: "v4_apply_overlay limit endpoint chain time state sender req = Some middle"
    and same: "v4_overlays post = v4_overlays middle"
    by (auto simp: v4_native_apply_overlay_def v4_with_assessment_def split: option.splits prod.splits dependency_classification.splits)
  from v4_apply_overlay_preserves_invariant[OF inv common] same show ?thesis
    by (simp add: v4_invariant_def)
qed

lemma v4_adapter_apply_preserves_invariant:
  assumes inv: "v4_invariant state"
      and applied: "v4_adapter_apply_overlay limit endpoint chain time state sender req manifest actual = Some (post, actual)"
  shows "v4_invariant post"
proof -
  from applied obtain middle where common: "v4_apply_overlay limit endpoint chain time state sender req = Some middle"
    and same: "v4_overlays post = v4_overlays middle"
    by (auto simp: v4_adapter_apply_overlay_def v4_with_assessment_def split: if_splits option.splits prod.splits)
  from v4_apply_overlay_preserves_invariant[OF inv common] same show ?thesis
    by (simp add: v4_invariant_def)
qed

theorem v4_reachable_has_valid_ledger_and_histories:
  assumes "v4_reachable profile endpoint chain state"
  shows "v4_invariant state"
  using assms
proof (induction rule: v4_reachable.induct)
  case empty
  show ?case by (simp add: v4_invariant_def v4_initialized_def v4_empty_ledger_def v4_ledger_wf_def v4_valid_histories_def)
next
  case imported
  then show ?case by (simp add: v4_invariant_def v4_initialized_def v4_import_admitted_def)
next
  case native_overlay
  show ?case by (rule v4_native_apply_preserves_invariant[OF native_overlay.IH native_overlay.hyps(2)])
next
  case adapter_overlay
  show ?case by (rule v4_adapter_apply_preserves_invariant[OF adapter_overlay.IH adapter_overlay.hyps(2)])
next
  case forward
  from v4_forward_receipt_uses_pre_and_post_observations(2)[OF forward.hyps(2)] forward.IH
  show ?case by (simp add: v4_invariant_def)
next
  case release
  from v4_release_receipt_uses_pre_and_post_observations(2)[OF release.hyps(2)] release.IH
  show ?case by (simp add: v4_invariant_def)
next
  case holding
  from v4_holding_preserves_case_ledger[OF holding.hyps(2)] holding.IH
  show ?case by (simp add: v4_invariant_def)
next
  case ordinary
  from v4_ordinary_transfer_preserves_every_case[OF ordinary.hyps(2)] ordinary.IH
  show ?case by (simp add: v4_invariant_def)
next
  case rotate
  then show ?case by (simp add: v4_invariant_def)
qed

end
