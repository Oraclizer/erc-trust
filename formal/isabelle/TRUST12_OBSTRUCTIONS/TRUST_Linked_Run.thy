theory TRUST_Linked_Run
  imports TRUST_Holding_Preservation "ERC_TRUST.TRUST_End_To_End_Composition"
begin

text \<open>This run records every abstract transaction outcome. Failure steps
  preserve state and the observed failure class; their precise rejection or
  dependency cause is not established by this projection. Initial \<^verbatim>\<open>state_wf\<close>
  and the proved transition rules derive preservation. No post-state invariant
  is included in the step predicate. The runtime corollary remains conditional
  on the existing \<^verbatim>\<open>runtime_link\<close> and on connected concrete configurations.

  An applied step is a typed command or a typed holding operation. The
  endpoint address is a parameter of the step relation and of the run: it is
  the same for every step, and no step can change it. A holding operation
  reads it in its derived identifier, and a REKEY also in its role rules.
  The answers of the bound dependencies to a holding operation are not fixed
  by the step relation, so preservation holds whatever a dependency answers.
  A reversal step carries no answers, so the run says nothing about the
  consultations of a RELEASE. The runtime corollary covers typed commands; the
  execution of a holding operation is not part of the runtime relation.\<close>

definition model_transaction_step :: "trust_address \<Rightarrow> trust_transaction_abstraction \<Rightarrow> bool" where
 "model_transaction_step endpoint a \<longleftrightarrow> (case abstraction_outcome a of
   TRUST_Abstract_Applied \<Rightarrow>
     expected_success_state a = Some (abstraction_post_state a) \<or>
     expected_holding_state endpoint a = Some (abstraction_post_state a)
 | TRUST_Abstract_Malformed \<Rightarrow> abstraction_command a = None \<and> abstraction_post_state a = abstraction_pre_state a
 | _ \<Rightarrow> abstraction_post_state a = abstraction_pre_state a)"

fun linked_run :: "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_transaction_abstraction list \<Rightarrow> trust_compositional_state \<Rightarrow> bool" where
 "linked_run endpoint start [] final = (start = final)"
| "linked_run endpoint start (a # rest) final = (abstraction_pre_state a = start \<and> model_transaction_step endpoint a \<and>
    linked_run endpoint (abstraction_post_state a) rest final)"

definition step_observation where
 "step_observation a = (abstraction_command a, abstraction_outcome a,
   if abstraction_outcome a = TRUST_Abstract_Applied then abstraction_receipt a else None)"
definition run_observations where "run_observations steps = map step_observation steps"

lemma alpha_transaction_supplies_model_step:
 assumes "alpha_transaction manifest bridge execution a"
 shows "model_transaction_step endpoint a"
 using assms by (cases "abstraction_outcome a"; auto simp: alpha_transaction_def model_transaction_step_def)

lemma model_transaction_step_preserves_state_wf:
 assumes WF: "state_wf A C (abstraction_pre_state a)" and STEP: "model_transaction_step endpoint a"
 shows "\<exists>B D. A \<subseteq> B \<and> C \<subseteq> D \<and> state_wf B D (abstraction_post_state a)"
proof (cases "abstraction_outcome a")
 case TRUST_Abstract_Applied
 have EITHER: "expected_success_state a = Some (abstraction_post_state a) \<or>
   expected_holding_state endpoint a = Some (abstraction_post_state a)"
   using STEP TRUST_Abstract_Applied by (simp add: model_transaction_step_def)
 show ?thesis
 proof (cases "expected_holding_state endpoint a = Some (abstraction_post_state a)")
 case True
 obtain cmd w answers where AD: "holding_admitted endpoint answers (abstraction_pre_state a)
     (abstraction_sender a) (abstraction_time a) cmd"
   and POST: "abstraction_post_state a = holding_success_state (abstraction_pre_state a) cmd w"
   using expected_holding_state_is_an_admitted_holding_operation[OF True] by blast
 note P = holding_preserves_state_wf[OF WF AD, of w]
 have "A \<subseteq> A \<union> holding_support cmd \<and> C \<subseteq> C \<and>
   state_wf (A \<union> holding_support cmd) C (abstraction_post_state a)" using P POST by auto
 then show ?thesis by blast
 next
 case False
 have SUCCESS: "expected_success_state a = Some (abstraction_post_state a)"
   using EITHER False by blast
 have CHOICES:
   "(\<exists>cmd w. forward_admitted (abstraction_pre_state a) (abstraction_sender a) (abstraction_time a) cmd w \<and>
      abstraction_post_state a = forward_success_state (abstraction_pre_state a) cmd w) \<or>
    (\<exists>cmd w. reversal_admitted (abstraction_pre_state a) (abstraction_sender a) (abstraction_time a) cmd w \<and>
      abstraction_post_state a = reversal_success_state (abstraction_pre_state a) cmd w)"
 proof (cases "abstraction_command a")
   case None
   show ?thesis using SUCCESS None
     by (cases "abstraction_forward_witness a"; cases "abstraction_reversal_witness a";
       simp_all add: expected_success_state_def)
 next
   case (Some tc)
   note CMD = Some
   show ?thesis
   proof (cases tc)
     case (TRUST_Forward cmd)
     let ?w = "the (abstraction_forward_witness a)"
     have F: "forward_admitted (abstraction_pre_state a) (abstraction_sender a) (abstraction_time a) cmd ?w \<and>
       abstraction_post_state a = forward_success_state (abstraction_pre_state a) cmd ?w"
       using SUCCESS CMD TRUST_Forward
       by (cases "abstraction_forward_witness a"; cases "abstraction_reversal_witness a";
         simp_all add: expected_success_state_def split: if_splits)
     show ?thesis by (rule disjI1, rule exI[where x=cmd], rule exI[where x="?w"], rule F)
   next
     case (TRUST_Reverse cmd)
     let ?w = "the (abstraction_reversal_witness a)"
     have R: "reversal_admitted (abstraction_pre_state a) (abstraction_sender a) (abstraction_time a) cmd ?w \<and>
       abstraction_post_state a = reversal_success_state (abstraction_pre_state a) cmd ?w"
       using SUCCESS CMD TRUST_Reverse
       by (cases "abstraction_forward_witness a"; cases "abstraction_reversal_witness a";
         simp_all add: expected_success_state_def split: if_splits)
     show ?thesis by (rule disjI2, rule exI[where x=cmd], rule exI[where x="?w"], rule R)
   next
     case (TRUST_Holding cmd)
     show ?thesis using SUCCESS CMD TRUST_Holding
       by (cases "abstraction_forward_witness a"; cases "abstraction_reversal_witness a";
         simp_all add: expected_success_state_def)
   qed
 qed
 then consider (Forward) cmd w where
   "forward_admitted (abstraction_pre_state a) (abstraction_sender a) (abstraction_time a) cmd w"
   "abstraction_post_state a = forward_success_state (abstraction_pre_state a) cmd w"
 | (Reverse) cmd w where
   "reversal_admitted (abstraction_pre_state a) (abstraction_sender a) (abstraction_time a) cmd w"
   "abstraction_post_state a = reversal_success_state (abstraction_pre_state a) cmd w" by blast
 then show ?thesis
 proof cases
   case (Forward cmd w)
   note P = forward_preserves_state_wf[OF WF Forward(1)]
   have "A \<subseteq> A \<union> {forward_subject cmd,forward_source cmd,forward_destination cmd,forward_custodian cmd} \<and>
     C \<subseteq> insert (forward_case cmd) C \<and>
     state_wf (A \<union> {forward_subject cmd,forward_source cmd,forward_destination cmd,forward_custodian cmd})
       (insert (forward_case cmd) C) (abstraction_post_state a)" using P Forward(2) by auto
   then show ?thesis by blast
 next
   case (Reverse cmd w)
   let ?r = "record_at (abstraction_pre_state a) (reversal_original_action_id cmd)"
   note P = reversal_preserves_state_wf[OF WF Reverse(1)]
   have "A \<subseteq> A \<union> {abstract_subject ?r,abstract_source ?r,abstract_destination ?r,abstract_custodian ?r}
       \<union> reversal_destination_support cmd \<and>
     C \<subseteq> insert (abstract_case ?r) C \<and>
     state_wf (A \<union> {abstract_subject ?r,abstract_source ?r,abstract_destination ?r,abstract_custodian ?r}
       \<union> reversal_destination_support cmd)
       (insert (abstract_case ?r) C) (abstraction_post_state a)" using P Reverse(2) by auto
   then show ?thesis by blast
 qed
 qed
next
 case TRUST_Abstract_Rejected
 show ?thesis using WF STEP TRUST_Abstract_Rejected by (auto simp: model_transaction_step_def)
next
 case TRUST_Abstract_Operational
 show ?thesis using WF STEP TRUST_Abstract_Operational by (auto simp: model_transaction_step_def)
next
 case TRUST_Abstract_Malformed
 show ?thesis using WF STEP TRUST_Abstract_Malformed by (auto simp: model_transaction_step_def)
next
 case TRUST_Abstract_Dependency_Revert
 show ?thesis using WF STEP TRUST_Abstract_Dependency_Revert by (auto simp: model_transaction_step_def)
qed

theorem linked_run_preserves_state_wf:
 assumes WF: "state_wf A C start" and RUN: "linked_run endpoint start steps final"
 shows "\<exists>B D. A \<subseteq> B \<and> C \<subseteq> D \<and> state_wf B D final"
 using WF RUN
proof (induction steps arbitrary: A C start)
 case Nil
 show ?case using Nil by auto
next
 case (Cons a rest)
 have PRE: "abstraction_pre_state a = start" and STEP: "model_transaction_step endpoint a"
   and REST: "linked_run endpoint (abstraction_post_state a) rest final" using Cons.prems(2) by auto
 have PREWF: "state_wf A C (abstraction_pre_state a)" using Cons.prems(1) PRE by simp
 obtain B D where AB: "A \<subseteq> B" and CD: "C \<subseteq> D" and NEXT: "state_wf B D (abstraction_post_state a)"
   using model_transaction_step_preserves_state_wf[OF PREWF STEP] by blast
 obtain E F where BE: "B \<subseteq> E" and DF: "D \<subseteq> F" and FINAL: "state_wf E F final"
   using Cons.IH[OF NEXT REST] by blast
 show ?case using AB CD BE DF FINAL by blast
qed

lemma linked_run_append:
 "linked_run endpoint start (xs @ ys) final = (\<exists>middle. linked_run endpoint start xs middle \<and> linked_run endpoint middle ys final)"
 by (induction xs arbitrary: start) auto

theorem linked_run_every_prefix_preserves_state_wf:
 assumes WF: "state_wf A C start" and RUN: "linked_run endpoint start (prefix @ suffix) final"
 shows "\<exists>middle B D. linked_run endpoint start prefix middle \<and> linked_run endpoint middle suffix final \<and>
   A \<subseteq> B \<and> C \<subseteq> D \<and> state_wf B D middle"
 using RUN linked_run_preserves_state_wf[OF WF] by (auto simp: linked_run_append)

lemma linked_run_contains_valid_steps:
 assumes "linked_run endpoint start steps final" "a \<in> set steps"
 shows "model_transaction_step endpoint a"
 using assms by (induction steps arbitrary: start) auto

lemma all_transaction_outcomes_retained:
 "map (\<lambda>x. fst (snd x)) (run_observations steps) = map abstraction_outcome steps"
 by (simp add: run_observations_def step_observation_def)

lemma observations_preserve_length:
 "length (run_observations steps) = length steps"
 by (simp add: run_observations_def)

lemma observation_preserves_position:
 assumes "i < length steps"
 shows "run_observations steps ! i = step_observation (steps ! i)"
 using assms by (simp add: run_observations_def)

lemma failure_observation_has_no_success_receipt:
 assumes "abstraction_outcome a \<noteq> TRUST_Abstract_Applied"
 shows "snd (snd (step_observation a)) = None"
 using assms by (simp add: step_observation_def)

lemma applied_model_step_has_receipt:
 assumes "model_transaction_step endpoint a" "abstraction_outcome a = TRUST_Abstract_Applied"
   and "expected_holding_state endpoint a = None"
 shows "\<exists>receipt. snd (snd (step_observation a)) = Some receipt"
 using assms by (auto simp: model_transaction_step_def expected_success_state_def step_observation_def abstraction_receipt_def
   split: option.splits trust_typed_command.splits if_splits)

text \<open>An applied holding step stores, under its operation identifier, the hash of the
  receipt computed from its pre-state, its request, and its evidence. Its observation
  carries no kernel receipt.\<close>

lemma applied_holding_step_has_no_kernel_receipt:
 assumes "model_transaction_step endpoint a" "abstraction_outcome a = TRUST_Abstract_Applied"
   and "expected_holding_state endpoint a = Some (abstraction_post_state a)"
 shows "snd (snd (step_observation a)) = None"
 using holding_branch_carries_no_kernel_receipt[OF assms(3)] assms(2)
 by (simp add: step_observation_def)

lemma applied_holding_step_stores_its_receipt_hash:
 assumes "model_transaction_step endpoint a" "abstraction_outcome a = TRUST_Abstract_Applied"
   and "expected_holding_state endpoint a = Some (abstraction_post_state a)"
 shows "\<exists>cmd w. abstraction_command a = Some (TRUST_Holding cmd) \<and>
   abstraction_holding_witness a = Some w \<and>
   holding_receipt_hashes (abstraction_post_state a) (holding_operation_id cmd) =
     Some (holding_receipt_hash (holding_receipt_of (abstraction_pre_state a) cmd w))"
proof -
 obtain cmd w answers where CMD: "abstraction_command a = Some (TRUST_Holding cmd)"
   and W: "abstraction_holding_witness a = Some w"
   and POST: "abstraction_post_state a = holding_success_state (abstraction_pre_state a) cmd w"
   using expected_holding_state_is_an_admitted_holding_operation[OF assms(3)] by blast
 have "holding_receipt_hashes (abstraction_post_state a) (holding_operation_id cmd) =
     Some (holding_receipt_hash (holding_receipt_of (abstraction_pre_state a) cmd w))"
   using POST by (simp add: holding_success_state_def)
 then show ?thesis using CMD W by blast
qed

text \<open>A step that carries a request the rules do not admit leaves the state as it was,
  whatever outcome it reports: an applied step needs an admitted request.\<close>

lemma step_with_inadmissible_reversal_is_stutter:
 assumes STEP: "model_transaction_step endpoint a"
   and CMD: "abstraction_command a = Some (TRUST_Reverse cmd)"
   and NOT: "\<not> reversal_admissible (abstraction_pre_state a) cmd"
 shows "abstraction_post_state a = abstraction_pre_state a"
proof (cases "abstraction_outcome a")
 case TRUST_Abstract_Applied
 have KERNEL: "expected_success_state a = None"
   using CMD NOT by (auto simp: expected_success_state_def reversal_admitted_def split: option.splits)
 have HOLDING: "expected_holding_state endpoint a = None"
   using CMD by (simp add: expected_holding_state_def)
 show ?thesis using STEP TRUST_Abstract_Applied KERNEL HOLDING by (simp add: model_transaction_step_def)
qed (use STEP in \<open>auto simp: model_transaction_step_def\<close>)

lemma step_with_unadmitted_holding_is_stutter:
 assumes STEP: "model_transaction_step endpoint a"
   and CMD: "abstraction_command a = Some (TRUST_Holding cmd)"
   and NOT: "\<And>answers. \<not> holding_admitted endpoint answers (abstraction_pre_state a)
       (abstraction_sender a) (abstraction_time a) cmd"
 shows "abstraction_post_state a = abstraction_pre_state a"
proof (cases "abstraction_outcome a")
 case TRUST_Abstract_Applied
 have KERNEL: "expected_success_state a = None"
   using CMD by (auto simp: expected_success_state_def split: option.splits)
 have HOLDING: "expected_holding_state endpoint a = None"
   using CMD NOT by (auto simp: expected_holding_state_def split: option.splits)
 show ?thesis using STEP TRUST_Abstract_Applied KERNEL HOLDING by (simp add: model_transaction_step_def)
qed (use STEP in \<open>auto simp: model_transaction_step_def\<close>)

text \<open>An applied operation identifier and a consumed holding nonce stay applied and
  consumed along every run: no step removes either key. A request that carries an applied
  identifier or a consumed nonce is therefore admitted in no later state of a run.\<close>

lemma model_transaction_step_keeps_holding_keys:
 assumes STEP: "model_transaction_step endpoint a"
 shows "(holding_receipt_hashes (abstraction_pre_state a) i \<noteq> None \<longrightarrow>
     holding_receipt_hashes (abstraction_post_state a) i \<noteq> None) \<and>
   holding_consumed_nonces (abstraction_pre_state a) \<subseteq> holding_consumed_nonces (abstraction_post_state a)"
proof (cases "abstraction_outcome a")
 case TRUST_Abstract_Applied
 have EITHER: "expected_success_state a = Some (abstraction_post_state a) \<or>
   expected_holding_state endpoint a = Some (abstraction_post_state a)"
   using STEP TRUST_Abstract_Applied by (simp add: model_transaction_step_def)
 then show ?thesis
 proof
   assume KERNEL: "expected_success_state a = Some (abstraction_post_state a)"
   from KERNEL consider
     (Forward) cmd w where "forward_success_state (abstraction_pre_state a) cmd w = abstraction_post_state a"
   | (Reverse) cmd w where "reversal_success_state (abstraction_pre_state a) cmd w = abstraction_post_state a"
     by (auto simp: expected_success_state_def split: option.splits trust_typed_command.splits if_splits)
   then show ?thesis
   proof cases
     case (Forward cmd w)
     show ?thesis
       using forward_command_keeps_the_holding_registers[of "abstraction_pre_state a" cmd w] Forward by simp
   next
     case (Reverse cmd w)
     show ?thesis
       using reversal_command_keeps_the_holding_registers[of "abstraction_pre_state a" cmd w] Reverse by simp
   qed
 next
   assume HOLDING: "expected_holding_state endpoint a = Some (abstraction_post_state a)"
   obtain cmd w answers where
     POST: "abstraction_post_state a = holding_success_state (abstraction_pre_state a) cmd w"
     using expected_holding_state_is_an_admitted_holding_operation[OF HOLDING] by blast
   show ?thesis using POST by (auto simp: holding_success_state_def)
 qed
qed (use STEP in \<open>auto simp: model_transaction_step_def\<close>)

theorem linked_run_keeps_holding_keys:
 assumes RUN: "linked_run endpoint start steps final"
 shows "(holding_receipt_hashes start i \<noteq> None \<longrightarrow> holding_receipt_hashes final i \<noteq> None) \<and>
   holding_consumed_nonces start \<subseteq> holding_consumed_nonces final"
 using RUN
proof (induction steps arbitrary: start)
 case Nil
 then show ?case by simp
next
 case (Cons a rest)
 have PRE: "abstraction_pre_state a = start" and STEP: "model_transaction_step endpoint a"
   and REST: "linked_run endpoint (abstraction_post_state a) rest final" using Cons.prems by auto
 note ONE = model_transaction_step_keeps_holding_keys[OF STEP, of i]
 note MORE = Cons.IH[OF REST]
 show ?case using ONE MORE PRE by auto
qed

theorem applied_holding_operation_is_never_admitted_again:
 assumes RUN: "linked_run endpoint (holding_success_state st command witness) steps final"
   and SAME: "holding_operation_id other = holding_operation_id command \<or>
     holding_nonce_key other = holding_nonce_key command"
 shows "\<not> holding_admitted endpoint answers final sender time other"
proof -
 let ?applied = "holding_success_state st command witness"
 have ID: "holding_receipt_hashes ?applied (holding_operation_id command) \<noteq> None"
   and NONCE: "holding_nonce_key command \<in> holding_consumed_nonces ?applied"
   by (simp_all add: holding_success_state_def)
 note KEPT = linked_run_keeps_holding_keys[OF RUN, of "holding_operation_id command"]
 have "holding_receipt_hashes final (holding_operation_id command) \<noteq> None \<and>
   holding_nonce_key command \<in> holding_consumed_nonces final" using KEPT ID NONCE by auto
 then have "\<not> holding_fresh final other" using SAME by (auto simp: holding_fresh_def)
 then show ?thesis by (simp add: holding_admitted_def)
qed

text \<open>Every change of the total supply in a step is an applied ISSUE or REDEEM, and the
  receipt of that operation carries the supply before and after it. A typed command and a
  REKEY leave the total supply as it is.\<close>

lemma supply_changes_only_by_an_applied_issue_or_redeem:
 assumes STEP: "model_transaction_step endpoint a"
   and CHANGED: "compositional_total_supply (abstraction_post_state a) \<noteq>
     compositional_total_supply (abstraction_pre_state a)"
 shows "\<exists>cmd w. abstraction_command a = Some (TRUST_Holding cmd) \<and>
   abstraction_holding_witness a = Some w \<and> holding_operation cmd \<noteq> TRUST_REKEY \<and>
   holding_receipt_total_supply_before (holding_receipt_of (abstraction_pre_state a) cmd w) =
     compositional_total_supply (abstraction_pre_state a) \<and>
   holding_receipt_total_supply_after (holding_receipt_of (abstraction_pre_state a) cmd w) =
     compositional_total_supply (abstraction_post_state a) \<and>
   holding_receipt_hashes (abstraction_post_state a) (holding_operation_id cmd) =
     Some (holding_receipt_hash (holding_receipt_of (abstraction_pre_state a) cmd w))"
proof (cases "abstraction_outcome a")
 case TRUST_Abstract_Applied
 have EITHER: "expected_success_state a = Some (abstraction_post_state a) \<or>
   expected_holding_state endpoint a = Some (abstraction_post_state a)"
   using STEP TRUST_Abstract_Applied by (simp add: model_transaction_step_def)
 have NOT_KERNEL: "expected_success_state a \<noteq> Some (abstraction_post_state a)"
 proof
   assume KERNEL: "expected_success_state a = Some (abstraction_post_state a)"
   from KERNEL consider
     (Forward) cmd w where "forward_success_state (abstraction_pre_state a) cmd w = abstraction_post_state a"
   | (Reverse) cmd w where "reversal_success_state (abstraction_pre_state a) cmd w = abstraction_post_state a"
     by (auto simp: expected_success_state_def split: option.splits trust_typed_command.splits if_splits)
   then have "compositional_total_supply (abstraction_post_state a) =
     compositional_total_supply (abstraction_pre_state a)"
   proof cases
     case (Forward cmd w)
     show ?thesis
       using forward_success_preserves_total_supply[of "abstraction_pre_state a" cmd w] Forward by simp
   next
     case (Reverse cmd w)
     show ?thesis
       using reversal_success_preserves_total_supply[of "abstraction_pre_state a" cmd w] Reverse by simp
   qed
   then show False using CHANGED by simp
 qed
 have HOLDING: "expected_holding_state endpoint a = Some (abstraction_post_state a)"
   using EITHER NOT_KERNEL by blast
 obtain cmd w answers where CMD: "abstraction_command a = Some (TRUST_Holding cmd)"
   and W: "abstraction_holding_witness a = Some w"
   and POST: "abstraction_post_state a = holding_success_state (abstraction_pre_state a) cmd w"
   using expected_holding_state_is_an_admitted_holding_operation[OF HOLDING] by blast
 have NOT_REKEY: "holding_operation cmd \<noteq> TRUST_REKEY"
 proof
   assume "holding_operation cmd = TRUST_REKEY"
   then have "compositional_total_supply (abstraction_post_state a) =
     compositional_total_supply (abstraction_pre_state a)"
     using POST by (simp add: rekey_keeps_the_total_supply)
   then show False using CHANGED by simp
 qed
 have RECEIPT: "holding_receipt_total_supply_before (holding_receipt_of (abstraction_pre_state a) cmd w) =
     compositional_total_supply (abstraction_pre_state a) \<and>
   holding_receipt_total_supply_after (holding_receipt_of (abstraction_pre_state a) cmd w) =
     compositional_total_supply (abstraction_post_state a)"
   using POST holding_receipt_reports_the_balances_and_the_supply[of "abstraction_pre_state a" cmd w]
   by simp
 have STORED: "holding_receipt_hashes (abstraction_post_state a) (holding_operation_id cmd) =
     Some (holding_receipt_hash (holding_receipt_of (abstraction_pre_state a) cmd w))"
   using POST by (simp add: holding_success_state_def)
 show ?thesis using CMD W NOT_REKEY RECEIPT STORED by blast
qed (use STEP CHANGED in \<open>auto simp: model_transaction_step_def\<close>)

text \<open>A regulatory hold is released only by an applied typed command. A step that changes a
  custody backing, lowers the frozen floor of an account, or changes the balance of a
  restricted account is an applied step of the kernel branch: a failure step changes nothing
  and an applied holding operation does none of the three.\<close>

lemma regulatory_hold_is_released_only_by_an_applied_typed_command:
 assumes STEP: "model_transaction_step endpoint a"
   and RELEASED: "custody_backing (abstraction_post_state a) \<noteq> custody_backing (abstraction_pre_state a) \<or>
     own_frozen_floor (abstraction_post_state a) account < own_frozen_floor (abstraction_pre_state a) account \<or>
     (restriction_flags (abstraction_pre_state a) account \<and>
      physical_balances (abstraction_post_state a) account \<noteq>
        physical_balances (abstraction_pre_state a) account)"
 shows "abstraction_outcome a = TRUST_Abstract_Applied \<and>
   expected_success_state a = Some (abstraction_post_state a)"
proof (cases "abstraction_outcome a")
 case TRUST_Abstract_Applied
 have EITHER: "expected_success_state a = Some (abstraction_post_state a) \<or>
   expected_holding_state endpoint a = Some (abstraction_post_state a)"
   using STEP TRUST_Abstract_Applied by (simp add: model_transaction_step_def)
 have NOT_HOLDING: "expected_holding_state endpoint a \<noteq> Some (abstraction_post_state a)"
 proof
   assume HOLDING: "expected_holding_state endpoint a = Some (abstraction_post_state a)"
   obtain cmd w answers where AD: "holding_admitted endpoint answers (abstraction_pre_state a)
       (abstraction_sender a) (abstraction_time a) cmd"
     and POST: "abstraction_post_state a = holding_success_state (abstraction_pre_state a) cmd w"
     using expected_holding_state_is_an_admitted_holding_operation[OF HOLDING] by blast
   note K1 = holding_operation_releases_no_regulatory_hold(1)[OF AD, of w]
   note K2 = holding_operation_releases_no_regulatory_hold(2)[OF AD, of account w]
   note K3 = holding_operation_releases_no_regulatory_hold(3)[OF AD, of account w]
   show False using RELEASED K1 K2 K3 POST by auto
 qed
 show ?thesis using TRUST_Abstract_Applied EITHER NOT_HOLDING by blast
qed (use STEP RELEASED in \<open>auto simp: model_transaction_step_def\<close>)

text \<open>The total supply stays within the largest uint256 value along every run that starts
  within it: a typed command leaves the total supply as it is, an ISSUE is admitted only
  when the new supply fits, and a REDEEM or a REKEY does not raise it. In a well-formed
  state every balance is at most the total supply, so every balance fits as well. The bound
  on the initial supply is a premise; the model does not define how the initial supply is
  assigned.\<close>

lemma model_transaction_step_keeps_supply_within_uint256:
 assumes STEP: "model_transaction_step endpoint a"
   and BOUND: "compositional_total_supply (abstraction_pre_state a) \<le> uint256_limit"
 shows "compositional_total_supply (abstraction_post_state a) \<le> uint256_limit"
proof (cases "abstraction_outcome a")
 case TRUST_Abstract_Applied
 have EITHER: "expected_success_state a = Some (abstraction_post_state a) \<or>
   expected_holding_state endpoint a = Some (abstraction_post_state a)"
   using STEP TRUST_Abstract_Applied by (simp add: model_transaction_step_def)
 then show ?thesis
 proof
   assume KERNEL: "expected_success_state a = Some (abstraction_post_state a)"
   from KERNEL consider
     (Forward) cmd w where "forward_success_state (abstraction_pre_state a) cmd w = abstraction_post_state a"
   | (Reverse) cmd w where "reversal_success_state (abstraction_pre_state a) cmd w = abstraction_post_state a"
     by (auto simp: expected_success_state_def split: option.splits trust_typed_command.splits if_splits)
   then have "compositional_total_supply (abstraction_post_state a) =
     compositional_total_supply (abstraction_pre_state a)"
   proof cases
     case (Forward cmd w)
     show ?thesis
       using forward_success_preserves_total_supply[of "abstraction_pre_state a" cmd w] Forward by simp
   next
     case (Reverse cmd w)
     show ?thesis
       using reversal_success_preserves_total_supply[of "abstraction_pre_state a" cmd w] Reverse by simp
   qed
   then show ?thesis using BOUND by simp
 next
   assume HOLDING: "expected_holding_state endpoint a = Some (abstraction_post_state a)"
   obtain cmd w answers where AD: "holding_admitted endpoint answers (abstraction_pre_state a)
       (abstraction_sender a) (abstraction_time a) cmd"
     and POST: "abstraction_post_state a = holding_success_state (abstraction_pre_state a) cmd w"
     using expected_holding_state_is_an_admitted_holding_operation[OF HOLDING] by blast
   show ?thesis using holding_never_raises_the_supply_above_uint256[OF AD BOUND, of w] POST by simp
 qed
qed (use STEP BOUND in \<open>auto simp: model_transaction_step_def\<close>)

theorem linked_run_keeps_supply_within_uint256:
 assumes RUN: "linked_run endpoint start steps final"
   and BOUND: "compositional_total_supply start \<le> uint256_limit"
 shows "compositional_total_supply final \<le> uint256_limit"
 using RUN BOUND
proof (induction steps arbitrary: start)
 case Nil
 then show ?case by simp
next
 case (Cons a rest)
 have PRE: "abstraction_pre_state a = start" and STEP: "model_transaction_step endpoint a"
   and REST: "linked_run endpoint (abstraction_post_state a) rest final" using Cons.prems(1) by auto
 have NEXT: "compositional_total_supply (abstraction_post_state a) \<le> uint256_limit"
   using model_transaction_step_keeps_supply_within_uint256[OF STEP] PRE Cons.prems(2) by simp
 show ?case by (rule Cons.IH[OF REST NEXT])
qed

theorem linked_run_keeps_every_balance_within_uint256:
 assumes WF: "state_wf A C start"
   and RUN: "linked_run endpoint start steps final"
   and BOUND: "compositional_total_supply start \<le> uint256_limit"
 shows "physical_balances final account \<le> uint256_limit"
proof -
 obtain B D where FINALWF: "state_wf B D final"
   using linked_run_preserves_state_wf[OF WF RUN] by blast
 have SUPPLY: "compositional_total_supply final \<le> uint256_limit"
   by (rule linked_run_keeps_supply_within_uint256[OF RUN BOUND])
 show ?thesis
   by (rule well_formed_balances_are_within_uint256_when_the_supply_is[OF FINALWF SUPPLY])
qed

fun concrete_configurations_linked :: "current_trust_configuration \<Rightarrow> trust_transaction_execution list \<Rightarrow>
   current_trust_configuration \<Rightarrow> bool" where
 "concrete_configurations_linked start [] final = (start = final)"
| "concrete_configurations_linked start (e # rest) final = (transaction_pre e = start \<and>
    concrete_configurations_linked (transaction_post_configuration e) rest final)"

lemma connected_alpha_transactions_form_linked_run:
 assumes ALPHA: "list_all2 (alpha_transaction manifest bridge) executions steps"
   and CHAIN: "concrete_configurations_linked configuration executions final_configuration"
   and START: "alpha_current manifest configuration = Some start"
   and FINAL: "alpha_current manifest final_configuration = Some final"
 shows "linked_run endpoint start steps final"
 using ALPHA CHAIN START
proof (induction executions arbitrary: steps configuration start)
 case Nil
 show ?case using Nil FINAL by simp
next
 case (Cons e rest)
 obtain a tail where STEPS: "steps = a # tail" and ALPHA0: "alpha_transaction manifest bridge e a"
   and ALPHAREST: "list_all2 (alpha_transaction manifest bridge) rest tail"
   using Cons.prems(1) by (cases steps) auto
 have PRECONFIG: "transaction_pre e = configuration"
   and REST: "concrete_configurations_linked (transaction_post_configuration e) rest final_configuration"
   using Cons.prems(2) by auto
 have PRE: "abstraction_pre_state a = start" using ALPHA0 Cons.prems(3) PRECONFIG
   by (auto simp: alpha_transaction_def)
 have POST: "alpha_current manifest (transaction_post_configuration e) = Some (abstraction_post_state a)"
   using ALPHA0 by (simp add: alpha_transaction_def)
 have RUNREST: "linked_run endpoint (abstraction_post_state a) tail final" by (rule Cons.IH[OF ALPHAREST REST POST])
 have STEP: "model_transaction_step endpoint a" by (rule alpha_transaction_supplies_model_step[OF ALPHA0])
 show ?case using STEPS PRE STEP RUNREST by simp
qed

context pinned_runtime_refinement
begin

theorem runtime_linked_run_conditional:
 assumes EXECUTIONS: "list_all runtime_execution executions"
   and CHAIN: "concrete_configurations_linked configuration executions final_configuration"
   and START: "alpha_current manifest configuration = Some start"
   and FINAL: "alpha_current manifest final_configuration = Some final"
 shows "linked_run endpoint start (map runtime_abstraction executions) final"
proof -
 have ALPHA: "list_all2 (alpha_transaction manifest bridge) executions (map runtime_abstraction executions)"
   using EXECUTIONS runtime_link by (induction executions) auto
 show ?thesis by (rule connected_alpha_transactions_form_linked_run[OF ALPHA CHAIN START FINAL])
qed

end

end
