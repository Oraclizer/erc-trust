(* SPDX-License-Identifier: BSD-3-Clause *)
theory TRUST_Kernel_V4_Overlays
  imports TRUST_Transaction_Refinement
begin

section \<open>Regulatory cases and their observations\<close>

datatype v4_overlay_kind = V4_Freeze | V4_Restrict

record v4_overlay_case =
  v4_case_subject :: trust_address
  v4_case_authority :: trust_authority_ref
  v4_case_kind :: v4_overlay_kind
  v4_case_generation :: nat
  v4_case_history :: "(trust_action_id \<times> nat) list"

datatype v4_overlay_operation =
    V4_Set v4_overlay_kind trust_address nat trust_action_id
  | V4_Reverse v4_overlay_kind trust_action_id

record v4_overlay_ledger =
  v4_cases :: "trust_case_id \<Rightarrow> v4_overlay_case option"
  v4_case_ids :: "trust_case_id set"

record v4_observation =
  v4_observation_supply :: nat
  v4_observation_account :: trust_address
  v4_subject_balance :: nat
  v4_observation_backing :: nat
  v4_total_target :: nat
  v4_open_restrictions :: nat
  v4_observed_case :: "v4_overlay_case option"

definition v4_contribution ::
  "v4_overlay_kind \<Rightarrow> trust_address \<Rightarrow> v4_overlay_case option \<Rightarrow> nat" where
  "v4_contribution kind subject e =
    (case e of None \<Rightarrow> 0 | Some c \<Rightarrow>
      if v4_case_subject c = subject \<and> v4_case_kind c = kind
      then (case v4_case_history c of [] \<Rightarrow> 0 | (_, amount) # _ \<Rightarrow> amount)
      else 0)"

definition v4_total_kind ::
  "v4_overlay_ledger \<Rightarrow> v4_overlay_kind \<Rightarrow> trust_address \<Rightarrow> nat" where
  "v4_total_kind ledger kind subject =
     (\<Sum>key \<in> v4_case_ids ledger. v4_contribution kind subject (v4_cases ledger key))"

definition v4_target :: "v4_overlay_ledger \<Rightarrow> trust_address \<Rightarrow> nat" where
  "v4_target ledger subject = v4_total_kind ledger V4_Freeze subject"

definition v4_restricted :: "v4_overlay_ledger \<Rightarrow> trust_address \<Rightarrow> bool" where
  "v4_restricted ledger subject \<longleftrightarrow> v4_total_kind ledger V4_Restrict subject \<noteq> 0"

definition v4_observe ::
  "trust_compositional_state \<Rightarrow> v4_overlay_ledger \<Rightarrow>
   trust_address \<Rightarrow> trust_case_id \<Rightarrow> v4_observation" where
  "v4_observe core ledger subject key =
    \<lparr>v4_observation_supply = compositional_total_supply core,
      v4_observation_account = subject,
      v4_subject_balance = physical_balances core subject,
      v4_observation_backing = custody_backing core subject,
      v4_total_target = v4_target ledger subject,
      v4_open_restrictions = v4_total_kind ledger V4_Restrict subject,
      v4_observed_case = v4_cases ledger key\<rparr>"

text \<open>The empty history records a terminal case. It remains in the ledger
  and cannot be reopened. A restriction uses a unit contribution instead of a token amount.\<close>

fun v4_next_case ::
  "trust_authority_ref \<Rightarrow> v4_overlay_operation \<Rightarrow>
   v4_overlay_case option \<Rightarrow> v4_overlay_case option" where
  "v4_next_case ref (V4_Set kind subject amount action) None =
    (if (kind = V4_Freeze \<and> amount > 0) \<or> (kind = V4_Restrict \<and> amount = 0)
     then Some \<lparr>v4_case_subject = subject, v4_case_authority = ref, v4_case_kind = kind, v4_case_generation = 1,
             v4_case_history = [(action, if kind = V4_Freeze then amount else 1)]\<rparr>
     else None)"
| "v4_next_case ref (V4_Set kind subject amount action) (Some c) =
    (case v4_case_history c of [] \<Rightarrow> None | (_, current) # _ \<Rightarrow>
       if kind = V4_Freeze \<and> v4_case_kind c = V4_Freeze \<and>
          v4_case_subject c = subject \<and> v4_case_authority c = ref \<and> amount > current
       then Some (c\<lparr>v4_case_history := (action, amount) # v4_case_history c,
             v4_case_generation := Suc (v4_case_generation c)\<rparr>)
       else None)"
| "v4_next_case ref (V4_Reverse kind action) None = None"
| "v4_next_case ref (V4_Reverse kind action) (Some c) =
    (case v4_case_history c of [] \<Rightarrow> None | (head, _) # parent \<Rightarrow>
       if v4_case_kind c = kind \<and> v4_case_authority c = ref \<and> head = action
       then Some (c\<lparr>v4_case_history := parent, v4_case_generation := Suc (v4_case_generation c)\<rparr>)
       else None)"

definition v4_update ::
  "v4_overlay_ledger \<Rightarrow> trust_case_id \<Rightarrow> v4_overlay_case \<Rightarrow> v4_overlay_ledger" where
  "v4_update ledger key c = ledger\<lparr>v4_cases := (v4_cases ledger)(key \<mapsto> c),
       v4_case_ids := insert key (v4_case_ids ledger)\<rparr>"

definition v4_ledger_wf :: "v4_overlay_ledger \<Rightarrow> bool" where
  "v4_ledger_wf ledger \<longleftrightarrow>
     finite (v4_case_ids ledger) \<and> v4_case_ids ledger = dom (v4_cases ledger)"

definition v4_overlay_step ::
  "nat \<Rightarrow> trust_compositional_state \<Rightarrow> trust_address \<Rightarrow>
   trust_authority_ref \<Rightarrow> nat \<Rightarrow> trust_case_id \<Rightarrow> v4_overlay_operation
   \<Rightarrow> v4_overlay_ledger \<Rightarrow>
   (v4_overlay_ledger \<times> v4_observation \<times> v4_observation) option" where
  "v4_overlay_step max_word core sender ref epoch key operation ledger =
     (if authority_admits core sender ref epoch then
        (case v4_next_case ref operation (v4_cases ledger key) of
           None \<Rightarrow> None
         | Some c \<Rightarrow>
           (let post = v4_update ledger key c; subject = v4_case_subject c in
            if v4_target post subject \<le> max_word
            then Some (post, v4_observe core ledger subject key, v4_observe core post subject key)
            else None))
      else None)"

text \<open>Explicit admission applies to the changed case-effect step. The common command
decoder, replay and dependency checks supply the same admitted request inputs as the
other kernel actions. The observation records the current case and the aggregate seen
at the affected address. The hash encoding of its concrete profile is a separate layer.\<close>

lemma v4_update_wf:
  assumes "v4_ledger_wf ledger"
  shows "v4_ledger_wf (v4_update ledger key c)"
proof -
  from assms have F: "finite (insert key (v4_case_ids ledger))"
    unfolding v4_ledger_wf_def by auto
  from assms have D: "insert key (v4_case_ids ledger) = dom ((v4_cases ledger)(key \<mapsto> c))"
    unfolding v4_ledger_wf_def by simp
  show ?thesis unfolding v4_ledger_wf_def v4_update_def using F D by simp
qed

lemma v4_update_other_case:
  "other \<noteq> key \<Longrightarrow> v4_cases (v4_update ledger key c) other = v4_cases ledger other"
  by (simp add: v4_update_def)

lemma v4_total_after_update:
  assumes wf: "v4_ledger_wf ledger"
  shows "v4_total_kind (v4_update ledger key c) kind addr +
           v4_contribution kind addr (v4_cases ledger key) =
         v4_total_kind ledger kind addr + v4_contribution kind addr (Some c)"
proof -
  let ?keys = "v4_case_ids ledger"
  let ?g = "\<lambda>k. v4_contribution kind addr (v4_cases ledger k)"
  let ?updated = "\<lambda>k. v4_contribution kind addr (((v4_cases ledger)(key \<mapsto> c)) k)"
  have finite: "finite ?keys" using wf unfolding v4_ledger_wf_def by blast
  have rest: "sum ?updated (?keys - {key}) = sum ?g (?keys - {key})"
    by (intro sum.cong) simp_all
  show ?thesis
  proof (cases "key \<in> ?keys")
    case True
    have old: "sum ?g ?keys = ?g key + sum ?g (?keys - {key})"
      by (rule sum.remove[OF finite True])
    have new: "sum ?updated ?keys = ?updated key + sum ?updated (?keys - {key})"
      by (rule sum.remove[OF finite True])
    from True old new rest show ?thesis
      by (simp add: v4_total_kind_def v4_update_def insert_absorb add.commute add.left_commute)
  next
    case False
    have old: "v4_cases ledger key = None"
      using wf False by (auto simp: v4_ledger_wf_def)
    have "sum ?updated ?keys = sum ?g ?keys"
      using rest False by (simp add: Diff_triv)
    then show ?thesis using finite False old
      by (simp add: v4_total_kind_def v4_update_def v4_contribution_def add.commute)
  qed
qed

lemma v4_cannot_reverse_another_authoritys_case:
  "v4_case_authority c \<noteq> ref \<Longrightarrow>
    v4_next_case ref (V4_Reverse kind action) (Some c) = None"
  by (cases "v4_case_history c"; auto split: prod.splits)

lemma v4_cannot_reverse_non_current_action:
  assumes "v4_case_history c = (head, amount) # parent" "head \<noteq> action"
  shows "v4_next_case ref (V4_Reverse kind action) (Some c) = None"
  using assms by simp

lemma v4_amend_keeps_original_authority:
  assumes "v4_next_case ref operation (Some c) = Some updated"
  shows "v4_case_authority updated = v4_case_authority c"
    and "v4_case_subject updated = v4_case_subject c"
  using assms by (cases operation; auto split: list.splits prod.splits if_splits)+

lemma v4_closed_case_cannot_reopen:
  "v4_case_history c = [] \<Longrightarrow> v4_next_case ref operation (Some c) = None"
  by (cases operation) simp_all

theorem v4_step_preserves_other_case:
  assumes "v4_overlay_step max_word core sender ref epoch key operation ledger = Some (post, before, after)"
      "other \<noteq> key"
  shows "v4_cases post other = v4_cases ledger other"
  using assms by (auto simp: v4_overlay_step_def Let_def v4_update_other_case split: option.splits if_splits)

theorem v4_step_binds_observations:
  assumes "v4_overlay_step max_word core sender ref epoch key operation ledger = Some (post, before, after)"
  shows "\<exists>c. v4_cases post key = Some c \<and>
            before = v4_observe core ledger (v4_case_subject c) key \<and>
            after = v4_observe core post (v4_case_subject c) key \<and> v4_total_target after \<le> max_word"
  using assms by (auto simp: v4_overlay_step_def Let_def v4_update_def v4_observe_def split: option.splits if_splits)

theorem v4_step_needs_current_registry_entry:
  "\<not> authority_admits core sender ref epoch \<Longrightarrow>
   v4_overlay_step max_word core sender ref epoch key operation ledger = None"
  by (simp add: v4_overlay_step_def)

theorem v4_step_preserves_ledger_wf:
  assumes "v4_ledger_wf ledger"
      "v4_overlay_step max_word core sender ref epoch key operation ledger = Some (post, before, after)"
  shows "v4_ledger_wf post"
  using assms by (auto simp: v4_overlay_step_def Let_def v4_update_wf split: option.splits if_splits)


section \<open>Admitted case histories\<close>

fun v4_ordered_freeze_history :: "(trust_action_id \<times> nat) list \<Rightarrow> bool" where
  "v4_ordered_freeze_history [] = True"
| "v4_ordered_freeze_history (head # parent) =
     (snd head > 0 \<and> (case parent of [] \<Rightarrow> True | prev # _ \<Rightarrow> snd prev < snd head) \<and>
      v4_ordered_freeze_history parent)"

definition v4_valid_case :: "v4_overlay_case \<Rightarrow> bool" where
  "v4_valid_case c \<longleftrightarrow>
     (case v4_case_kind c of V4_Freeze \<Rightarrow> v4_ordered_freeze_history (v4_case_history c)
       | V4_Restrict \<Rightarrow> v4_case_history c = [] \<or> (\<exists>head. v4_case_history c = [(head, 1)]))"

definition v4_valid_histories :: "v4_overlay_ledger \<Rightarrow> bool" where
  "v4_valid_histories ledger \<longleftrightarrow> (\<forall>key c. v4_cases ledger key = Some c \<longrightarrow> v4_valid_case c)"

lemma v4_next_case_preserves_history_shape:
  assumes prior: "\<And>c. old = Some c \<Longrightarrow> v4_valid_case c"
      and change: "v4_next_case ref operation old = Some updated"
  shows "v4_valid_case updated"
proof (cases old)
  case None
  then show ?thesis using change
    by (cases operation; auto simp: v4_valid_case_def split: if_splits)
next
  case (Some old_case)
  from prior Some have well: "v4_valid_case old_case" by simp
  show ?thesis
  proof (cases "v4_case_history old_case")
    case Nil
    with Some change show ?thesis by (cases operation) simp_all
  next
    case (Cons pair rest)
    obtain head current where H: "v4_case_history old_case = (head, current) # rest"
      using Cons by (cases pair) auto
    show ?thesis
    proof (cases operation)
      case (V4_Set kind subject amount action)
      with Some change H have freeze: "v4_case_kind old_case = V4_Freeze"
        and increasing: "current < amount"
        and update: "updated = old_case\<lparr>v4_case_history := (action, amount) # (head, current) # rest,
          v4_case_generation := Suc (v4_case_generation old_case)\<rparr>"
        by (auto split: if_splits)
      then show ?thesis using well H by (simp add: v4_valid_case_def)
    next
      case (V4_Reverse kind action)
      with Some change H have update: "updated = old_case\<lparr>v4_case_history := rest,
          v4_case_generation := Suc (v4_case_generation old_case)\<rparr>"
        by (auto split: if_splits)
      show ?thesis using well H update
        by (cases "v4_case_kind old_case"; simp add: v4_valid_case_def)
    qed
  qed
qed

theorem v4_step_preserves_valid_histories:
  assumes "v4_valid_histories ledger"
      "v4_overlay_step max_word core sender ref epoch key operation ledger = Some (post, before, after)"
  shows "v4_valid_histories post"
proof -
  obtain updated where current: "v4_next_case ref operation (v4_cases ledger key) = Some updated"
    and state: "post = v4_update ledger key updated"
    using assms(2) by (auto simp: v4_overlay_step_def Let_def split: option.splits if_splits)
  have prior: "v4_cases ledger key = Some c \<Longrightarrow> v4_valid_case c" for c
    using assms(1) by (auto simp: v4_valid_histories_def)
  have "v4_valid_case updated" by (rule v4_next_case_preserves_history_shape[OF prior current])
  with state assms(1) show ?thesis by (auto simp: v4_valid_histories_def v4_update_def)
qed

lemma v4_reversal_cannot_raise_case_amount:
  assumes valid: "v4_valid_case c"
      and step: "v4_next_case ref (V4_Reverse kind action) (Some c) = Some updated"
  shows "v4_contribution V4_Freeze account (Some updated) \<le> v4_contribution V4_Freeze account (Some c)"
proof -
  obtain head amount rest where H: "v4_case_history c = (head, amount) # rest"
    using step by (cases "v4_case_history c"; auto split: prod.splits)
  have update: "updated = c\<lparr>v4_case_history := rest, v4_case_generation := Suc (v4_case_generation c)\<rparr>"
    using H step by (auto split: if_splits)
  show ?thesis
  proof (cases "v4_case_kind c")
    case V4_Restrict
    then show ?thesis using update by (simp add: v4_contribution_def)
  next
    case V4_Freeze
    then have order: "v4_ordered_freeze_history ((head, amount) # rest)"
      using valid H by (simp add: v4_valid_case_def)
    show ?thesis
    proof (cases rest)
      case Nil
      then show ?thesis using V4_Freeze update by (simp add: v4_contribution_def)
    next
      case (Cons first tail)
      obtain prev prev_amount where P: "first = (prev, prev_amount)" by (cases first) auto
      with order Cons have "prev_amount < amount" by simp
      then show ?thesis using Cons P V4_Freeze H update by (simp add: v4_contribution_def)
    qed
  qed
qed

theorem v4_reversal_cannot_raise_aggregate:
  assumes wf: "v4_ledger_wf ledger" and original: "v4_cases ledger key = Some c"
      and valid: "v4_valid_case c"
      and admitted: "v4_next_case ref (V4_Reverse kind action) (Some c) = Some updated"
  shows "v4_target (v4_update ledger key updated) account \<le> v4_target ledger account"
proof -
  have sum_equation:
    "v4_target (v4_update ledger key updated) account + v4_contribution V4_Freeze account (Some c) =
     v4_target ledger account + v4_contribution V4_Freeze account (Some updated)"
    using v4_total_after_update[OF wf, of key updated V4_Freeze account]
    unfolding v4_target_def original .
  have weak:
    "v4_target (v4_update ledger key updated) account + v4_contribution V4_Freeze account (Some c) \<le>
     v4_target ledger account + v4_contribution V4_Freeze account (Some c)"
    using sum_equation v4_reversal_cannot_raise_case_amount[OF valid admitted, of account]
    by (simp add: add_left_mono)
  then show ?thesis by simp
qed

section \<open>Native and adapted token views\<close>

definition v4_view ::
  "trust_compositional_state \<Rightarrow> v4_overlay_ledger \<Rightarrow> trust_compositional_state" where
  "v4_view core ledger = core\<lparr>frozen_targets := v4_target ledger, restriction_flags := v4_restricted ledger\<rparr>"

definition v4_native_amount ::
  "nat \<Rightarrow> trust_compositional_state \<Rightarrow> v4_overlay_ledger \<Rightarrow> trust_address \<Rightarrow> nat" where
  "v4_native_amount max_word core ledger account =
     min max_word (v4_target ledger account + custody_backing core account)"

definition v4_adapter_amount ::
  "trust_compositional_state \<Rightarrow> v4_overlay_ledger \<Rightarrow> trust_address \<Rightarrow> nat" where
  "v4_adapter_amount core ledger account = min (v4_target ledger account) (physical_balances core account)"

lemma v4_projected_available:
  fixes balance freeze backing max_word :: nat
  assumes "balance \<le> max_word"
  shows "balance - min max_word (freeze + backing) = balance - backing - freeze"
proof (cases "freeze + backing \<le> max_word")
  case True
  then show ?thesis by (simp add: min_def diff_diff_add add.commute)
next
  case False
  then have "balance \<le> freeze + backing" using assms by arith
  then show ?thesis using False assms by (simp add: min_def diff_diff_add add.commute)
qed

theorem v4_native_amount_matches_ordinary_capacity:
  assumes bound: "physical_balances core account \<le> max_word"
  shows "physical_balances core account - v4_native_amount max_word core ledger account =
      ordinary_available (v4_view core ledger) account"
  using v4_projected_available[OF bound, of "v4_target ledger account" "custody_backing core account"]
  by (simp add: v4_native_amount_def v4_view_def ordinary_available_def required_floor_def
      own_frozen_floor_def own_physical_def min_def diff_diff_add; arith)

theorem v4_adapter_amount_bounded_by_balance:
  "v4_adapter_amount core ledger account \<le> physical_balances core account"
  by (simp add: v4_adapter_amount_def)

theorem v4_active_restriction_blocks_ordinary_transfer:
  "v4_restricted ledger account \<Longrightarrow>
    \<not> ordinary_transfer_allowed (v4_view core ledger) account destination amount"
  by (simp add: v4_view_def ordinary_transfer_allowed_def)

end
