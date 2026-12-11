(* SPDX-License-Identifier: BSD-3-Clause *)
theory TRUST_Kernel_V4_Transaction
  imports TRUST_Kernel_V4_Overlays TRUST_Holding_Operations
begin

section \<open>Authority, receipt, and case identity at the overlay boundary\<close>

definition v4_kernel_domain :: trust_hash where
  "v4_kernel_domain = 0xb0bb91ff64c88f9371b981ca2117a4026b53484f2938d0267199c9341f920589"

record v4_overlay_request =
  v4_req_domain :: trust_hash
  v4_req_id :: trust_action_id
  v4_req_case :: trust_case_id
  v4_req_authority :: trust_authority_ref
  v4_req_epoch :: nat
  v4_req_nonce :: trust_word256
  v4_req_operation :: v4_overlay_operation
  v4_req_destination :: trust_address
  v4_req_dependency :: trust_hash
  v4_req_dependency_epoch :: nat
  v4_req_provenance :: trust_hash
  v4_req_valid_after :: nat
  v4_req_valid_before :: nat

record v4_overlay_receipt =
  v4_receipt_command :: trust_action_id
  v4_receipt_parent :: trust_action_id
  v4_receipt_case :: trust_case_id
  v4_receipt_authority :: trust_authority_ref
  v4_receipt_amount :: nat
  v4_receipt_dependency :: trust_hash
  v4_receipt_provenance :: trust_hash
  v4_receipt_assessment :: trust_hash
  v4_receipt_before :: v4_observation
  v4_receipt_after :: v4_observation

record v4_kernel_state =
  v4_core :: trust_compositional_state
  v4_overlays :: v4_overlay_ledger
  v4_overlay_action_cases :: "trust_action_id \<Rightarrow> trust_case_id option"
  v4_overlay_receipts :: "trust_action_id \<Rightarrow> v4_overlay_receipt option"

definition v4_request_nonce :: "v4_overlay_request \<Rightarrow> trust_nonce_key" where
  "v4_request_nonce request = (v4_req_authority request, v4_req_epoch request, v4_req_nonce request)"

definition v4_overlay_digest ::
  "trust_address \<Rightarrow> nat \<Rightarrow> v4_overlay_request \<Rightarrow> trust_action_id" where
  "v4_overlay_digest endpoint chain req =
    list_encode (v4_req_domain req # endpoint # chain #
      (case v4_req_operation req of
        V4_Set kind subject amount action \<Rightarrow>
          [v4_req_domain req, v4_req_id req, solidity_action_code (if kind = V4_Freeze then Legal_Freeze else Legal_Restrict),
           subject, subject, v4_req_destination req, 0, amount, v4_req_case req,
           v4_req_dependency req, v4_req_dependency_epoch req, v4_req_provenance req, 0, 0, 0,
           v4_req_authority req, v4_req_epoch req, v4_req_nonce req, v4_req_valid_after req, v4_req_valid_before req]
      | V4_Reverse kind action \<Rightarrow>
          [v4_req_domain req, v4_req_id req, action, solidity_reversal_code (if kind = V4_Freeze then TRUST_UNFREEZE else TRUST_UNRESTRICT),
           v4_req_destination req, v4_req_dependency req, v4_req_dependency_epoch req, v4_req_provenance req,
           v4_req_authority req, v4_req_epoch req, v4_req_nonce req, v4_req_valid_after req, v4_req_valid_before req]))"

definition v4_overlay_identifier ::
  "trust_address \<Rightarrow> nat \<Rightarrow> v4_overlay_request \<Rightarrow> trust_action_id" where
  "v4_overlay_identifier endpoint chain req =
    v4_overlay_digest endpoint chain (req\<lparr>v4_req_id := 0\<rparr>)"

definition v4_overlay_receipt_of ::
  "v4_overlay_request \<Rightarrow> v4_observation \<Rightarrow> v4_observation \<Rightarrow> v4_overlay_receipt" where
  "v4_overlay_receipt_of req before after =
    \<lparr>v4_receipt_command = v4_req_id req,
      v4_receipt_parent = (case v4_req_operation req of V4_Set _ _ _ _ \<Rightarrow> 0 | V4_Reverse _ original \<Rightarrow> original),
      v4_receipt_case = v4_req_case req,
      v4_receipt_authority = v4_req_authority req,
      v4_receipt_amount =
          (case v4_req_operation req of V4_Set _ _ amount _ \<Rightarrow> amount
            | V4_Reverse kind _ \<Rightarrow> if kind = V4_Restrict then 0
                else (case v4_observed_case before of None \<Rightarrow> 0
                      | Some c \<Rightarrow> (case v4_case_history c of [] \<Rightarrow> 0 | (_, amount) # _ \<Rightarrow> amount))),
      v4_receipt_dependency = v4_req_dependency req,
      v4_receipt_provenance = v4_req_provenance req,
      v4_receipt_assessment = 0,
      v4_receipt_before = before, v4_receipt_after = after\<rparr>"

definition v4_overlay_admitted :: "trust_address \<Rightarrow> nat \<Rightarrow> nat \<Rightarrow> v4_kernel_state \<Rightarrow> v4_overlay_request \<Rightarrow> bool" where
  "v4_overlay_admitted endpoint chain time state req \<longleftrightarrow>
      v4_req_domain req = v4_kernel_domain \<and> v4_req_case req \<noteq> 0 \<and> v4_req_id req \<noteq> 0 \<and>
      v4_req_id req = v4_overlay_identifier endpoint chain req \<and>
      within_window time (v4_req_valid_after req) (v4_req_valid_before req) \<and>
      v4_req_dependency req = dependency_root (v4_core state) \<and>
      v4_req_dependency_epoch req = dependency_epoch (v4_core state) \<and>
      v4_req_provenance req \<noteq> 0 \<and> v4_req_destination req = 0 \<and>
      case_phase (case_records (v4_core state) (v4_req_case req)) = Case_None \<and>
      v4_overlay_receipts state (v4_req_id req) = None \<and>
      compositional_receipts (v4_core state) (v4_req_id req) = None \<and>
      v4_request_nonce req \<notin> compositional_consumed_nonces (v4_core state) \<and>
      (case v4_req_operation req of
        V4_Set kind subject amount action \<Rightarrow> subject \<noteq> 0 \<and> action = v4_req_id req \<and>
          v4_overlay_action_cases state action = None \<and> action_records (v4_core state) action = None
      | V4_Reverse kind action \<Rightarrow> v4_overlay_action_cases state action = Some (v4_req_case req))"

definition v4_apply_overlay ::
  "nat \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> nat \<Rightarrow>
   v4_kernel_state \<Rightarrow> trust_address \<Rightarrow> v4_overlay_request \<Rightarrow> v4_kernel_state option" where
  "v4_apply_overlay max_word endpoint chain time state sender req =
     (if v4_overlay_admitted endpoint chain time state req then
       (case v4_overlay_step max_word (v4_core state) sender (v4_req_authority req)
               (v4_req_epoch req) (v4_req_case req) (v4_req_operation req) (v4_overlays state)
        of None \<Rightarrow> None
         | Some (ledger, before, after) \<Rightarrow>
           Some (state\<lparr>v4_overlays := ledger,
               v4_overlay_action_cases := (case v4_req_operation req of
                 V4_Set _ _ _ action \<Rightarrow> (v4_overlay_action_cases state)(action \<mapsto> v4_req_case req)
                 | V4_Reverse _ _ \<Rightarrow> v4_overlay_action_cases state),
               v4_core := (v4_core state)\<lparr>compositional_consumed_nonces :=
                 insert (v4_request_nonce req) (compositional_consumed_nonces (v4_core state))\<rparr>,
               v4_overlay_receipts := (v4_overlay_receipts state)
                 (v4_req_id req \<mapsto> v4_overlay_receipt_of req before after)\<rparr>))
      else None)"

lemma v4_overlay_rejects_previous_domain:
  "v4_req_domain req \<noteq> v4_kernel_domain \<Longrightarrow> v4_apply_overlay limit endpoint chain time state sender req = None"
  by (simp add: v4_apply_overlay_def v4_overlay_admitted_def)

lemma v4_effect_and_evidence_commit_together:
  assumes applied: "v4_apply_overlay limit endpoint chain time state sender req = Some post"
  shows "v4_overlay_receipts post (v4_req_id req) \<noteq> None"
    and "v4_request_nonce req \<in> compositional_consumed_nonces (v4_core post)"
    and "physical_balances (v4_core post) = physical_balances (v4_core state)"
    and "custody_backing (v4_core post) = custody_backing (v4_core state)"
    and "compositional_total_supply (v4_core post) = compositional_total_supply (v4_core state)"
  using applied by (auto simp: v4_apply_overlay_def split: if_splits option.splits prod.splits)+

theorem v4_applied_overlay_cannot_replay:
  assumes "v4_apply_overlay limit endpoint chain time state sender req = Some post"
  shows "v4_apply_overlay limit endpoint chain time post sender req = None"
proof -
  have blocked: "\<not> v4_overlay_admitted endpoint chain time post req"
    using v4_effect_and_evidence_commit_together(1)[OF assms]
    unfolding v4_overlay_admitted_def by blast
  show ?thesis using blocked by (simp add: v4_apply_overlay_def)
qed

lemma v4_invalid_overlay_destination_stutters:
  "v4_req_destination req \<noteq> 0 \<Longrightarrow>
   v4_apply_overlay limit endpoint chain time state sender req = None"
  by (simp add: v4_apply_overlay_def v4_overlay_admitted_def)

lemma v4_reversal_uses_registered_case:
  assumes "v4_req_operation req = V4_Reverse kind action"
      "v4_overlay_action_cases state action \<noteq> Some (v4_req_case req)"
  shows "v4_apply_overlay limit endpoint chain time state sender req = None"
  using assms by (simp add: v4_apply_overlay_def v4_overlay_admitted_def)

lemma v4_applied_open_or_amend_records_case:
  assumes "v4_req_operation req = V4_Set kind subject amount action"
      "v4_apply_overlay limit endpoint chain time state sender req = Some post"
  shows "v4_overlay_action_cases post action = Some (v4_req_case req)"
  using assms by (auto simp: v4_apply_overlay_def split: option.splits prod.splits if_splits)

lemma v4_stale_dependency_stutters:
  "v4_req_dependency_epoch req \<noteq> dependency_epoch (v4_core state) \<Longrightarrow>
   v4_apply_overlay limit endpoint chain time state sender req = None"
  by (simp add: v4_apply_overlay_def v4_overlay_admitted_def)

lemma v4_overlay_receipt_names_the_authority_and_case:
  assumes "v4_apply_overlay limit endpoint chain time state sender req = Some post"
  obtains receipt where
    "v4_overlay_receipts post (v4_req_id req) = Some receipt"
    "v4_receipt_command receipt = v4_req_id req"
    "v4_receipt_authority receipt = v4_req_authority req"
    "v4_receipt_case receipt = v4_req_case req"
  using assms by (auto simp: v4_apply_overlay_def v4_overlay_receipt_of_def split: if_splits option.splits prod.splits)

section \<open>The native overlay consults its bound policy before committing\<close>

definition v4_native_policy_query :: "v4_overlay_request \<Rightarrow> v4_overlay_case \<Rightarrow> nat \<Rightarrow> trust_consultation" where
  "v4_native_policy_query req c amount =
    \<lparr>consultation_kind = TRUST_POLICY,
      consultation_operation =
        (case v4_req_operation req of
            V4_Set kind _ _ _ \<Rightarrow> solidity_action_code (if kind = V4_Freeze then Legal_Freeze else Legal_Restrict)
          | V4_Reverse kind _ \<Rightarrow> reversal_operation_code (if kind = V4_Freeze then TRUST_UNFREEZE else TRUST_UNRESTRICT)),
      consultation_subject = v4_case_subject c,
      consultation_destination =
        (case v4_req_operation req of V4_Set _ _ _ _ \<Rightarrow> 0 | V4_Reverse _ _ \<Rightarrow> v4_case_subject c),
      consultation_amount = amount\<rparr>"

definition v4_with_assessment ::
  "v4_kernel_state \<Rightarrow> v4_overlay_request \<Rightarrow> v4_overlay_receipt \<Rightarrow> trust_hash \<Rightarrow> v4_kernel_state" where
  "v4_with_assessment post req receipt evidence =
     post\<lparr>v4_overlay_receipts := (v4_overlay_receipts post)
       (v4_req_id req \<mapsto> (receipt\<lparr>v4_receipt_assessment := evidence\<rparr>))\<rparr>"

definition v4_native_apply_overlay ::
  "(trust_hash \<Rightarrow> trust_dependency_answers) \<Rightarrow> nat \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> nat
   \<Rightarrow> v4_kernel_state \<Rightarrow> trust_address \<Rightarrow> v4_overlay_request \<Rightarrow> v4_kernel_state option" where
  "v4_native_apply_overlay answers limit endpoint chain time state sender req =
    (case v4_apply_overlay limit endpoint chain time state sender req of
      None \<Rightarrow> None
    | Some post \<Rightarrow>
       (case (v4_cases (v4_overlays post) (v4_req_case req), v4_overlay_receipts post (v4_req_id req)) of
         (Some c, Some receipt) \<Rightarrow>
           (case answers (v4_overlay_digest endpoint chain req)
                   (v4_native_policy_query req c (v4_receipt_amount receipt)) of
              Dependency_Applicable evidence \<Rightarrow> Some (v4_with_assessment post req receipt evidence)
            | _ \<Rightarrow> None)
       | _ \<Rightarrow> None))"

theorem v4_native_policy_denial_is_stutter:
  "v4_native_apply_overlay (\<lambda>_ _. Dependency_Rejected) limit endpoint chain time state sender req = None"
  by (simp add: v4_native_apply_overlay_def split: option.splits prod.splits)

theorem v4_native_policy_failure_is_stutter:
  "v4_native_apply_overlay (\<lambda>_ _. Dependency_Operational reason) limit endpoint chain time state sender req = None"
  by (simp add: v4_native_apply_overlay_def split: option.splits prod.splits)

lemma v4_native_policy_witness:
  assumes step: "v4_apply_overlay limit endpoint chain time state sender req = Some post"
      and c: "v4_cases (v4_overlays post) (v4_req_case req) = Some case_record"
      and r: "v4_overlay_receipts post (v4_req_id req) = Some receipt"
  shows "v4_native_apply_overlay (\<lambda>_ _. Dependency_Applicable evidence) limit endpoint chain time state sender req =
      Some (v4_with_assessment post req receipt evidence)"
  using step c r by (simp add: v4_native_apply_overlay_def)

section \<open>Use of the views by ordinary, custody, and holding operations\<close>

definition v4_ordinary_transfer ::
  "v4_kernel_state \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> v4_kernel_state option" where
  "v4_ordinary_transfer state source destination amount =
    (if ordinary_transfer_allowed (v4_view (v4_core state) (v4_overlays state)) source destination amount
     then Some (state\<lparr>v4_core := ordinary_transfer_state (v4_core state) source destination amount\<rparr>)
     else None)"

definition v4_holding_conditions ::
  "v4_kernel_state \<Rightarrow> trust_holding_command \<Rightarrow> bool" where
  "v4_holding_conditions state cmd = holding_state_rules (v4_view (v4_core state) (v4_overlays state)) cmd"

lemma v4_ordinary_transfer_preserves_every_case:
  "v4_ordinary_transfer state source destination amount = Some post \<Longrightarrow>
   v4_overlays post = v4_overlays state"
  by (auto simp: v4_ordinary_transfer_def split: if_splits)

lemma v4_ordinary_transfer_cannot_spend_protected_amount:
  assumes "v4_ordinary_transfer state source destination amount = Some post"
  shows "amount \<le> physical_balances (v4_core state) source - custody_backing (v4_core state) source -
                 v4_target (v4_overlays state) source"
  using assms ordinary_available_is_the_ordinary_capacity[of "v4_view (v4_core state) (v4_overlays state)" source]
  by (auto simp: v4_ordinary_transfer_def ordinary_transfer_allowed_def v4_view_def split: if_splits)

lemma v4_rekey_needs_no_live_effect_on_either_wallet:
  assumes "holding_operation cmd = TRUST_REKEY"
      "v4_holding_conditions state cmd"
  shows "v4_target (v4_overlays state) (holding_account cmd) = 0"
    and "v4_target (v4_overlays state) (holding_counterparty cmd) = 0"
    and "\<not> v4_restricted (v4_overlays state) (holding_account cmd)"
    and "\<not> v4_restricted (v4_overlays state) (holding_counterparty cmd)"
  using assms by (simp_all add: v4_holding_conditions_def holding_state_rules_def v4_view_def)

definition v4_custody_forward ::
  "v4_kernel_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_forward_command \<Rightarrow>
   trust_success_witness \<Rightarrow> v4_kernel_state option" where
  "v4_custody_forward state sender time cmd witness =
    (let core = v4_view (v4_core state) (v4_overlays state) in
      if forward_domain cmd = v4_kernel_domain \<and> forward_action cmd \<notin> {Legal_Freeze, Legal_Restrict} \<and>
         v4_cases (v4_overlays state) (forward_case cmd) = None \<and>
         v4_overlay_receipts state (forward_action_id cmd) = None \<and>
         v4_overlay_action_cases state (forward_action_id cmd) = None \<and>
         forward_admitted core sender time cmd witness
      then Some (state\<lparr>v4_core := forward_success_state core cmd witness\<rparr>)
      else None)"

definition v4_custody_release ::
  "trust_dependency_answers \<Rightarrow> v4_kernel_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow>
   trust_reversal_command \<Rightarrow> trust_reversal_witness \<Rightarrow> v4_kernel_state option" where
  "v4_custody_release answers state sender time cmd witness =
    (let core = v4_view (v4_core state) (v4_overlays state) in
      if reversal_domain cmd = v4_kernel_domain \<and> reversal_kind cmd = TRUST_RELEASE \<and>
         v4_overlay_receipts state (reversal_id cmd) = None \<and>
         reversal_admitted core sender time cmd witness \<and> release_consulted answers core cmd \<and>
         (\<exists>original. reversal_original core cmd = Some original \<and>
           v4_cases (v4_overlays state) (abstract_case original) = None)
      then Some (state\<lparr>v4_core := reversal_success_state core cmd witness\<rparr>)
      else None)"

lemma v4_custody_forward_cannot_use_an_overlay_case:
  "v4_cases (v4_overlays state) (forward_case cmd) \<noteq> None \<Longrightarrow>
   v4_custody_forward state sender time cmd witness = None"
  by (simp add: v4_custody_forward_def Let_def)

theorem v4_custody_forward_preserves_aggregate_and_supply:
  assumes "v4_custody_forward state sender time cmd witness = Some post"
  shows "v4_overlays post = v4_overlays state"
    and "compositional_total_supply (v4_core post) = compositional_total_supply (v4_core state)"
  using assms by (auto simp: v4_custody_forward_def Let_def v4_view_def
    forward_success_preserves_total_supply split: if_splits)+

lemma v4_rejected_release_cannot_apply:
  assumes "\<not> reversal_admitted (v4_view (v4_core state) (v4_overlays state)) sender time cmd witness"
  shows "v4_custody_release answers state sender time cmd witness = None"
  using assms by (simp add: v4_custody_release_def Let_def)

lemma v4_custody_release_preserves_aggregate_and_supply:
  assumes "v4_custody_release answers state sender time cmd witness = Some post"
  shows "v4_overlays post = v4_overlays state"
    and "compositional_total_supply (v4_core post) = compositional_total_supply (v4_core state)"
  using assms by (auto simp: v4_custody_release_def Let_def v4_view_def
    reversal_success_preserves_total_supply split: if_splits)+

definition v4_holding_operation_tag :: trust_hash where
  "v4_holding_operation_tag = 0x28060e7c5fe785c33a0803cd76dfc8679995254994a4173f23724e97cd759617"

definition v4_holding_receipt_tag :: trust_hash where
  "v4_holding_receipt_tag = 0x45f82b962fcb8851886e94bced5ba51b54a04eff6015475148a66eea8a672c7a"

definition v4_holding_identifier ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command \<Rightarrow> trust_action_id" where
  "v4_holding_identifier endpoint chain cmd =
    list_encode (holding_domain cmd # v4_holding_operation_tag # endpoint # chain #
      holding_request_words (cmd\<lparr>holding_operation_id := 0\<rparr>))"

definition v4_holding_applies ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_dependency_answers \<Rightarrow>
   v4_kernel_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command \<Rightarrow> bool" where
  "v4_holding_applies endpoint chain answers state sender time cmd \<longleftrightarrow>
   (let view = v4_view (v4_core state) (v4_overlays state) in
      holding_domain cmd = v4_kernel_domain \<and> holding_operation_id cmd = v4_holding_identifier endpoint chain cmd \<and>
      holding_field_rules endpoint view cmd \<and> holding_state_rules view cmd \<and>
      holding_fresh view cmd \<and> holding_authorized view sender cmd \<and>
      holding_current_dependency view cmd \<and> holding_in_window time cmd \<and>
      list_all (consultation_applicable answers) (holding_consultations view cmd))"

definition v4_apply_holding ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_dependency_answers \<Rightarrow> v4_kernel_state \<Rightarrow>
   trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command \<Rightarrow> trust_holding_witness \<Rightarrow> v4_kernel_state option" where
  "v4_apply_holding endpoint chain answers state sender time cmd witness =
    (if v4_holding_applies endpoint chain answers state sender time cmd then
      (let view = v4_view (v4_core state) (v4_overlays state);
           post = holding_success_state view cmd witness;
           receipt = holding_receipt_of view cmd witness;
           hash = list_encode (holding_domain cmd # v4_holding_receipt_tag #
                        drop 2 (holding_receipt_preimage (holding_domain cmd) receipt))
       in Some (state\<lparr>v4_core := post\<lparr>holding_receipt_hashes :=
            (holding_receipt_hashes post)(holding_operation_id cmd \<mapsto> hash)\<rparr>\<rparr>))
     else None)"

lemma v4_holding_preserves_case_ledger:
  "v4_apply_holding endpoint chain answers state sender time cmd witness = Some post \<Longrightarrow>
   v4_overlays post = v4_overlays state"
  by (auto simp: v4_apply_holding_def Let_def split: if_splits)

lemma v4_rekey_execution_obeys_projected_conditions:
  assumes "v4_apply_holding endpoint chain answers state sender time cmd witness = Some post"
    and "holding_operation cmd = TRUST_REKEY"
  shows "v4_target (v4_overlays state) (holding_account cmd) = 0 \<and>
         \<not> v4_restricted (v4_overlays state) (holding_counterparty cmd)"
  using assms by (auto simp: v4_apply_holding_def v4_holding_applies_def holding_state_rules_def
    v4_view_def Let_def split: if_splits)


section \<open>The adapter mirrors successful changes\<close>

record v4_upstream_view =
  v4_upstream_amount :: nat
  v4_upstream_restricted :: bool

definition v4_sync_upstream :: "v4_kernel_state \<Rightarrow> trust_address \<Rightarrow> v4_upstream_view" where
  "v4_sync_upstream post account =
     \<lparr>v4_upstream_amount = v4_adapter_amount (v4_core post) (v4_overlays post) account,
       v4_upstream_restricted = v4_restricted (v4_overlays post) account\<rparr>"

text \<open>The synchronization computes the upstream state that an applied command checks.
  A T-REX write can fail on chain. The on-chain rollback and the comparison with actual
  upstream returns are exercised by the bounded adapter tests.\<close>

definition v4_adapter_apply_overlay ::
  "nat \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> nat \<Rightarrow> v4_kernel_state \<Rightarrow> trust_address \<Rightarrow>
   v4_overlay_request \<Rightarrow> trust_hash \<Rightarrow> v4_upstream_view \<Rightarrow> (v4_kernel_state \<times> v4_upstream_view) option" where
  "v4_adapter_apply_overlay limit endpoint chain time state sender req manifest actual =
    (case v4_apply_overlay limit endpoint chain time state sender req of None \<Rightarrow> None
      | Some post \<Rightarrow>
         (case (v4_cases (v4_overlays post) (v4_req_case req), v4_overlay_receipts post (v4_req_id req)) of
             (Some c, Some receipt) \<Rightarrow>
               if actual = v4_sync_upstream post (v4_case_subject c)
               then Some (v4_with_assessment post req receipt
                      (list_encode [manifest, v4_req_dependency req, v4_overlay_digest endpoint chain req, 0, 0]), actual)
               else None
           | _ \<Rightarrow> None))"

lemma v4_adapter_mirror_after_overlay:
  assumes "v4_adapter_apply_overlay limit endpoint chain time state sender req manifest actual = Some (post, mirror)"
      "v4_cases (v4_overlays post) (v4_req_case req) = Some c"
  shows "v4_upstream_amount mirror =
          min (v4_target (v4_overlays post) (v4_case_subject c))
              (physical_balances (v4_core post) (v4_case_subject c))"
    and "v4_upstream_restricted mirror = (v4_total_kind (v4_overlays post) V4_Restrict (v4_case_subject c) \<noteq> 0)"
  using assms by (auto simp: v4_adapter_apply_overlay_def v4_sync_upstream_def v4_adapter_amount_def
    v4_restricted_def v4_with_assessment_def split: option.splits prod.splits if_splits)+

section \<open>Independent cases, before and after a reversal\<close>

definition v4_empty_ledger :: v4_overlay_ledger where
  "v4_empty_ledger = \<lparr>v4_cases = (\<lambda>_. None), v4_case_ids = {}\<rparr>"

definition v4_example_case :: "v4_overlay_kind \<Rightarrow> trust_authority_ref \<Rightarrow> trust_action_id \<Rightarrow> nat \<Rightarrow> v4_overlay_case" where
  "v4_example_case kind ref action amount =
     \<lparr>v4_case_subject = 3, v4_case_authority = ref, v4_case_kind = kind, v4_case_generation = 1, v4_case_history = [(action, amount)]\<rparr>"

definition v4_two_cases :: "v4_overlay_kind \<Rightarrow> nat \<Rightarrow> nat \<Rightarrow> v4_overlay_ledger" where
  "v4_two_cases kind first second =
     v4_update (v4_update v4_empty_ledger 1 (v4_example_case kind 8 11 first))
       2 (v4_example_case kind 9 12 second)"

lemma v4_independent_freeze_witness:
  "v4_target (v4_two_cases V4_Freeze 100 200) 3 = 300"
  "v4_next_case 9 (V4_Reverse V4_Freeze 11) (v4_cases (v4_two_cases V4_Freeze 100 200) 1) = None"
  "v4_next_case 8 (V4_Reverse V4_Freeze 11) (v4_cases (v4_two_cases V4_Freeze 100 200) 1) =
     Some ((v4_example_case V4_Freeze 8 11 100)\<lparr>v4_case_history := [], v4_case_generation := 2\<rparr>)"
  "v4_target (v4_update (v4_two_cases V4_Freeze 100 200) 1
     ((v4_example_case V4_Freeze 8 11 100)\<lparr>v4_case_history := []\<rparr>)) 3 = 200"
  by (simp_all add: v4_two_cases_def v4_example_case_def v4_empty_ledger_def v4_target_def v4_total_kind_def
      v4_update_def v4_contribution_def insert_absorb)

lemma v4_independent_restrictions_witness:
  "v4_restricted (v4_update (v4_two_cases V4_Restrict 1 1) 1
     ((v4_example_case V4_Restrict 8 11 1)\<lparr>v4_case_history := []\<rparr>)) 3"
  "\<not> v4_restricted (v4_update (v4_update (v4_two_cases V4_Restrict 1 1) 1
     ((v4_example_case V4_Restrict 8 11 1)\<lparr>v4_case_history := []\<rparr>)) 2
     ((v4_example_case V4_Restrict 9 12 1)\<lparr>v4_case_history := []\<rparr>)) 3"
  by (simp_all add: v4_two_cases_def v4_example_case_def v4_empty_ledger_def v4_restricted_def
      v4_total_kind_def v4_update_def v4_contribution_def insert_absorb)

end
