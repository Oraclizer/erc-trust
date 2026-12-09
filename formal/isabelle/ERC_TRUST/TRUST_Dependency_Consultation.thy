(*
  Consultations of bound dependencies as model values, the assume-guarantee
  boundary of the same-holder judgment, and the binding of that judgment into
  the binding hash and the dependency root.

  A consultation names the binding kind, the operation code, the subject, the
  destination, and the amount an endpoint passes to a bound dependency.  The
  answers of the dependencies are an input of the model: the model proves what
  the endpoint guarantees when an answer is applicable.

  Two assumptions about an IDENTITY dependency that declared that it judges
  holders are definitions here.  Soundness: it answers a RELEASE or a REKEY as
  applicable only for an account of the same holder.  Completeness: about a
  wallet that a REKEY replaced, it keeps answering that another account of the
  holder of that wallet has the same holder.  The guarantees that rest on them
  take them as premises; their satisfaction witnesses and controls state them
  as conclusions.  Neither assumption is discharged here.
*)

theory TRUST_Dependency_Consultation
  imports TRUST_Transaction_Refinement TRUST_Bound_Dependency_Assume_Guarantee
begin

record trust_consultation =
  consultation_kind :: trust_binding_kind
  consultation_operation :: nat
  consultation_subject :: trust_address
  consultation_destination :: trust_address
  consultation_amount :: nat

type_synonym trust_dependency_answers = "trust_consultation \<Rightarrow> dependency_classification"

definition consultation_applicable ::
  "trust_dependency_answers \<Rightarrow> trust_consultation \<Rightarrow> bool"
where
  "consultation_applicable answers consultation \<longleftrightarrow>
     (\<exists>evidence. answers consultation = Dependency_Applicable evidence)"

theorem denied_or_failed_consultation_is_not_applicable:
  assumes "answers consultation = Dependency_Rejected \<or>
           (\<exists>reason. answers consultation = Dependency_Operational reason)"
  shows "\<not> consultation_applicable answers consultation"
  using assms by (auto simp: consultation_applicable_def)

section \<open>Operation codes\<close>

definition reversal_operation_code :: "trust_reversal_kind \<Rightarrow> nat" where
  "reversal_operation_code kind = 128 + solidity_reversal_code kind"

theorem reversal_operation_codes:
  "reversal_operation_code TRUST_UNFREEZE = 128 \<and>
   reversal_operation_code TRUST_RELEASE = 129 \<and>
   reversal_operation_code TRUST_UNRESTRICT = 130"
  by (simp add: reversal_operation_code_def)

section \<open>The consultations of a RELEASE\<close>

definition release_consultation ::
  "trust_binding_kind \<Rightarrow> trust_reversal_command \<Rightarrow> compositional_action_record \<Rightarrow>
   compositional_custody \<Rightarrow> trust_consultation"
where
  "release_consultation kind command original custody =
     \<lparr>consultation_kind = kind,
      consultation_operation = reversal_operation_code TRUST_RELEASE,
      consultation_subject = abstract_subject original,
      consultation_destination = release_effective_destination command custody,
      consultation_amount = abstract_amount original\<rparr>"

definition release_consultations ::
  "trust_reversal_command \<Rightarrow> compositional_action_record \<Rightarrow> compositional_custody \<Rightarrow>
   trust_consultation list"
where
  "release_consultations command original custody =
     [release_consultation TRUST_POLICY command original custody,
      release_consultation TRUST_IDENTITY command original custody]"

theorem zero_destination_release_consults_identity_about_the_prior_holder:
  assumes "reversal_destination command = 0"
      and "custody_prior_holder custody = abstract_subject original"
  shows "consultation_subject (release_consultation TRUST_IDENTITY command original custody) =
           custody_prior_holder custody \<and>
         consultation_destination (release_consultation TRUST_IDENTITY command original custody) =
           custody_prior_holder custody \<and>
         release_consultation TRUST_IDENTITY command original custody \<in>
           set (release_consultations command original custody)"
  using assms
  by (simp add: release_consultation_def release_consultations_def release_effective_destination_def)

section \<open>Assume-guarantee: the same-holder judgment\<close>

text \<open>The operation codes whose IDENTITY consultation is a same-holder judgment:
  RELEASE (0x81) and REKEY, the wallet replacement of the holding operations (0x42).\<close>

definition holder_judgment_operation :: "nat \<Rightarrow> bool" where
  "holder_judgment_operation code \<longleftrightarrow> code = 129 \<or> code = 66"

definition identity_holder_judgment_sound ::
  "(trust_address \<Rightarrow> 'holder) \<Rightarrow> trust_dependency_answers \<Rightarrow> bool"
where
  "identity_holder_judgment_sound holder_of answers \<longleftrightarrow>
     (\<forall>consultation.
        consultation_kind consultation = TRUST_IDENTITY \<and>
        holder_judgment_operation (consultation_operation consultation) \<and>
        consultation_applicable answers consultation \<longrightarrow>
        holder_of (consultation_destination consultation) =
          holder_of (consultation_subject consultation))"

text \<open>
  Completeness of the holder judgment about a replaced wallet: a dependency
  that judges holders keeps judging a wallet that a REKEY replaced as an
  account of the holder it belonged to.  About that wallet as the subject, it
  answers a same-holder judgment as applicable for every account of the same
  holder that may hold the tokens.  The predicate takes the replaced wallet as
  a parameter and asks nothing about consultations whose subject is another
  account.  It speaks of one holder map for the time before and after a REKEY;
  the receivable predicate stands for the eligibility part of the judgment,
  which the model does not define.
\<close>

definition identity_holder_judgment_keeps_retired ::
  "(trust_address \<Rightarrow> 'holder) \<Rightarrow> (trust_address \<Rightarrow> bool) \<Rightarrow> trust_dependency_answers \<Rightarrow>
   trust_address \<Rightarrow> bool"
where
  "identity_holder_judgment_keeps_retired holder_of receivable answers retired \<longleftrightarrow>
     (\<forall>consultation.
        consultation_kind consultation = TRUST_IDENTITY \<and>
        holder_judgment_operation (consultation_operation consultation) \<and>
        consultation_subject consultation = retired \<and>
        holder_of (consultation_destination consultation) = holder_of retired \<and>
        receivable (consultation_destination consultation) \<longrightarrow>
        consultation_applicable answers consultation)"

text \<open>
  Guarantee.  The assumption is required only of an IDENTITY binding that
  recorded that its dependency judges holders: without that record the
  endpoint admits no nonzero destination, and the declared prior holder is an
  account of itself.
\<close>

theorem release_destination_keeps_ownership:
  assumes ADM: "reversal_admissible state command"
      and KIND: "reversal_kind command = TRUST_RELEASE"
      and REC: "reversal_original state command = Some original"
      and CUREC: "custody_records state (abstract_case original) = Some custody"
      and HOLDER: "custody_prior_holder custody = abstract_subject original"
      and CONSULTED: "consultation_applicable answers
                        (release_consultation TRUST_IDENTITY command original custody)"
      and SOUND: "identity_judges_holders state \<Longrightarrow>
                  identity_holder_judgment_sound holder_of answers"
  shows "holder_of (release_effective_destination command custody) =
         holder_of (custody_prior_holder custody)"
proof (cases "reversal_destination command = 0")
  case True
  then show ?thesis by (simp add: release_effective_destination_def)
next
  case False
  let ?c = "release_consultation TRUST_IDENTITY command original custody"
  have JUDGES: "identity_judges_holders state"
    by (rule release_destination_requires_holder_judging_identity[OF ADM KIND False])
  have S: "identity_holder_judgment_sound holder_of answers" by (rule SOUND[OF JUDGES])
  have STEP: "consultation_kind ?c = TRUST_IDENTITY \<and>
              holder_judgment_operation (consultation_operation ?c) \<and>
              consultation_applicable answers ?c"
    using CONSULTED
    by (simp add: release_consultation_def reversal_operation_code_def holder_judgment_operation_def)
  have SAME: "holder_of (consultation_destination ?c) = holder_of (consultation_subject ?c)"
    using S STEP unfolding identity_holder_judgment_sound_def by blast
  show ?thesis using SAME HOLDER by (simp add: release_consultation_def)
qed

text \<open>
  A RELEASE is consulted when the bound dependencies answer both of its
  consultations as applicable.  The endpoint rules and the consultations are
  separate conditions of an applied RELEASE: the admission predicate of the
  kernel model holds the endpoint rules, and this predicate holds the answers.
  A reversal step of a linked run carries no answers, so the ownership
  theorems speak of one consulted RELEASE and the model claims no holder-wise
  total over a run.
\<close>

definition release_consulted ::
  "trust_dependency_answers \<Rightarrow> trust_compositional_state \<Rightarrow> trust_reversal_command \<Rightarrow> bool"
where
  "release_consulted answers st command \<longleftrightarrow>
     (case reversal_original st command of
        Some original \<Rightarrow>
          (case custody_records st (abstract_case original) of
             Some custody \<Rightarrow>
               list_all (consultation_applicable answers)
                 (release_consultations command original custody)
           | None \<Rightarrow> False)
      | None \<Rightarrow> False)"

theorem consulted_release_was_approved_by_policy_and_identity:
  assumes "release_consulted answers state command"
      and "reversal_original state command = Some original"
      and "custody_records state (abstract_case original) = Some custody"
  shows "consultation_applicable answers
           (release_consultation TRUST_POLICY command original custody) \<and>
         consultation_applicable answers
           (release_consultation TRUST_IDENTITY command original custody)"
  using assms by (simp add: release_consulted_def release_consultations_def)

theorem release_denied_by_a_dependency_is_not_consulted:
  assumes "reversal_original state command = Some original"
      and "custody_records state (abstract_case original) = Some custody"
      and "\<not> consultation_applicable answers
               (release_consultation TRUST_POLICY command original custody) \<or>
           \<not> consultation_applicable answers
               (release_consultation TRUST_IDENTITY command original custody)"
  shows "\<not> release_consulted answers state command"
  using assms by (auto simp: release_consulted_def release_consultations_def)

theorem consulted_release_keeps_ownership:
  assumes ADM: "reversal_admissible state command"
      and KIND: "reversal_kind command = TRUST_RELEASE"
      and REC: "reversal_original state command = Some original"
      and CUREC: "custody_records state (abstract_case original) = Some custody"
      and HOLDER: "custody_prior_holder custody = abstract_subject original"
      and CONSULTED: "release_consulted answers state command"
      and SOUND: "identity_judges_holders state \<Longrightarrow>
                  identity_holder_judgment_sound holder_of answers"
  shows "holder_of (release_effective_destination command custody) =
         holder_of (custody_prior_holder custody)"
proof -
  have IDENTITY: "consultation_applicable answers
      (release_consultation TRUST_IDENTITY command original custody)"
    using consulted_release_was_approved_by_policy_and_identity[OF CONSULTED REC CUREC] by simp
  show ?thesis
    by (rule release_destination_keeps_ownership[OF ADM KIND REC CUREC HOLDER IDENTITY SOUND])
qed

text \<open>
  For every holder map there are answers that satisfy both assumptions: they
  refuse a same-holder judgment exactly when the two accounts have different
  holders and approve every other consultation.  The assumptions are therefore
  satisfiable whatever the holders are, and neither is vacuous.
\<close>

definition strict_holder_answers ::
  "(trust_address \<Rightarrow> 'holder) \<Rightarrow> trust_dependency_answers"
where
  "strict_holder_answers holder_of consultation =
     (if consultation_kind consultation = TRUST_IDENTITY \<and>
         holder_judgment_operation (consultation_operation consultation) \<and>
         holder_of (consultation_destination consultation) \<noteq>
           holder_of (consultation_subject consultation)
      then Dependency_Rejected else Dependency_Applicable 0)"

theorem strict_holder_answers_are_sound_and_complete:
  "identity_holder_judgment_sound holder_of (strict_holder_answers holder_of) \<and>
   identity_holder_judgment_keeps_retired holder_of receivable (strict_holder_answers holder_of)
     retired"
  by (auto simp: identity_holder_judgment_sound_def identity_holder_judgment_keeps_retired_def
      strict_holder_answers_def consultation_applicable_def)

theorem strict_holder_answers_approve_every_other_consultation:
  assumes "consultation_kind consultation \<noteq> TRUST_IDENTITY \<or>
           \<not> holder_judgment_operation (consultation_operation consultation)"
  shows "consultation_applicable (strict_holder_answers holder_of) consultation"
  using assms by (auto simp: strict_holder_answers_def consultation_applicable_def)

text \<open>
  The assumption is load-bearing: answers that approve every consultation are
  not a sound same-holder judgment when two accounts have different holders.
  The model therefore does not establish that a bound dependency judges
  correctly.
\<close>

theorem approving_everything_is_not_a_sound_holder_judgment:
  assumes "holder_of first \<noteq> holder_of second"
  shows "\<not> identity_holder_judgment_sound holder_of (\<lambda>_. Dependency_Applicable evidence)"
proof
  assume SOUND: "identity_holder_judgment_sound holder_of (\<lambda>_. Dependency_Applicable evidence)"
  let ?c = "\<lparr>consultation_kind = TRUST_IDENTITY,
             consultation_operation = reversal_operation_code TRUST_RELEASE,
             consultation_subject = second, consultation_destination = first,
             consultation_amount = 0\<rparr>"
  have STEP: "consultation_kind ?c = TRUST_IDENTITY \<and>
              holder_judgment_operation (consultation_operation ?c) \<and>
              consultation_applicable (\<lambda>_. Dependency_Applicable evidence) ?c"
    by (simp add: consultation_applicable_def reversal_operation_code_def holder_judgment_operation_def)
  have "holder_of (consultation_destination ?c) = holder_of (consultation_subject ?c)"
    using SOUND STEP unfolding identity_holder_judgment_sound_def by blast
  then show False using assms by simp
qed

section \<open>The read of the holder-judgment declaration when a dependency is bound\<close>

record holder_judgment_observation =
  judgment_gas_received :: bool
  judgment_call_ok :: bool
  judgment_length :: nat
  judgment_word :: nat

definition holder_judgment_tag :: nat where
  "holder_judgment_tag =
     18413660843132805060594523445045929208782968958792343287403912605981218270551"

datatype holder_judgment_read =
    Judgment_Recorded bool
  | Judgment_Bind_Reverts

definition classify_holder_judgment :: "holder_judgment_observation \<Rightarrow> holder_judgment_read" where
  "classify_holder_judgment observation =
     (if \<not> judgment_gas_received observation then Judgment_Bind_Reverts
      else Judgment_Recorded
        (judgment_call_ok observation \<and>
         judgment_length observation = 32 \<and>
         judgment_word observation = holder_judgment_tag))"

theorem holder_judgment_read_fails_closed:
  assumes "classify_holder_judgment observation = Judgment_Recorded True"
  shows "judgment_gas_received observation \<and> judgment_call_ok observation \<and>
         judgment_length observation = 32 \<and> judgment_word observation = holder_judgment_tag"
  using assms by (auto simp: classify_holder_judgment_def split: if_splits)

theorem missing_or_foreign_declaration_records_no_judgment:
  assumes "judgment_gas_received observation"
      and "\<not> judgment_call_ok observation \<or> judgment_length observation \<noteq> 32 \<or>
           judgment_word observation \<noteq> holder_judgment_tag"
  shows "classify_holder_judgment observation = Judgment_Recorded False"
  using assms by (auto simp: classify_holder_judgment_def)

theorem short_gas_read_reverts_the_bind:
  assumes "\<not> judgment_gas_received observation"
  shows "classify_holder_judgment observation = Judgment_Bind_Reverts"
  using assms by (simp add: classify_holder_judgment_def)

section \<open>The holder judgment is part of the binding hash and of the dependency root\<close>

text \<open>
  The binding hash of the native profile commits to the kind, the dependency
  address, the runtime code, the configuration digest, the schema, the holder
  judgment, and the per-kind epoch, in this order after the domain.  The
  dependency root commits to the four binding hashes ordered by kind, with
  zero for a kind that has no binding.  The model takes both hashes as
  injective encodings of their preimage words, which is all it needs from
  them; it does not claim the value of either hash.
\<close>

fun binding_kind_code :: "trust_binding_kind \<Rightarrow> nat" where
  "binding_kind_code TRUST_POLICY = 0"
| "binding_kind_code TRUST_IDENTITY = 1"
| "binding_kind_code TRUST_SETTLEMENT = 2"
| "binding_kind_code TRUST_ENTITLEMENT = 3"

definition binding_hash_preimage ::
  "trust_hash \<Rightarrow> trust_binding_kind \<Rightarrow> compositional_binding \<Rightarrow> nat list"
where
  "binding_hash_preimage domain kind binding =
     [domain, binding_kind_code kind, binding_endpoint binding, binding_code_id binding,
      binding_configuration binding, binding_schema binding,
      (if binding_judges_holders binding then 1 else 0), binding_epoch binding]"

definition binding_commitment ::
  "trust_hash \<Rightarrow> trust_binding_kind \<Rightarrow> compositional_binding \<Rightarrow> trust_hash"
where
  "binding_commitment domain kind binding = list_encode (binding_hash_preimage domain kind binding)"

definition binding_hash_wf ::
  "trust_hash \<Rightarrow> trust_binding_kind \<Rightarrow> compositional_binding \<Rightarrow> bool"
where
  "binding_hash_wf domain kind binding \<longleftrightarrow>
     binding_hash binding = binding_commitment domain kind binding"

definition bound_hash :: "trust_compositional_state \<Rightarrow> trust_binding_kind \<Rightarrow> trust_hash" where
  "bound_hash st kind =
     (case compositional_bindings st kind of
        Some binding \<Rightarrow> binding_hash binding
      | None \<Rightarrow> 0)"

definition dependency_root_tag :: nat where
  "dependency_root_tag =
     21750229272335490375079969617165208780074702283360040695997780044533461221012"

definition dependency_root_commitment ::
  "trust_hash \<Rightarrow> (trust_binding_kind \<Rightarrow> trust_hash) \<Rightarrow> trust_hash"
where
  "dependency_root_commitment domain hashes =
     list_encode [domain, dependency_root_tag, hashes TRUST_POLICY, hashes TRUST_IDENTITY,
       hashes TRUST_SETTLEMENT, hashes TRUST_ENTITLEMENT]"

definition dependency_root_recomputed :: "trust_hash \<Rightarrow> trust_compositional_state \<Rightarrow> bool" where
  "dependency_root_recomputed domain st \<longleftrightarrow>
     dependency_root st = dependency_root_commitment domain (bound_hash st)"

theorem binding_commitment_is_injective:
  assumes "binding_commitment d1 k1 b1 = binding_commitment d2 k2 b2"
  shows "d1 = d2 \<and> k1 = k2 \<and> binding_endpoint b1 = binding_endpoint b2 \<and>
         binding_code_id b1 = binding_code_id b2 \<and>
         binding_configuration b1 = binding_configuration b2 \<and>
         binding_schema b1 = binding_schema b2 \<and>
         binding_judges_holders b1 = binding_judges_holders b2 \<and>
         binding_epoch b1 = binding_epoch b2"
proof -
  have CODE: "binding_kind_code k1 = binding_kind_code k2 \<Longrightarrow> k1 = k2"
    by (cases k1; cases k2) simp_all
  show ?thesis
    using assms CODE
    by (auto simp: binding_commitment_def binding_hash_preimage_def split: if_splits)
qed

theorem holder_judgment_is_bound_by_the_binding_hash:
  assumes "binding_hash_wf domain kind first"
      and "binding_hash_wf domain kind second"
      and "binding_judges_holders first \<noteq> binding_judges_holders second"
  shows "binding_hash first \<noteq> binding_hash second"
  using assms
  by (auto simp: binding_hash_wf_def binding_commitment_def binding_hash_preimage_def
      split: if_splits)

theorem dependency_root_commitment_is_injective:
  assumes "dependency_root_commitment d1 h1 = dependency_root_commitment d2 h2"
  shows "d1 = d2 \<and> h1 = h2"
proof -
  have EACH: "\<And>kind. h1 kind = h2 kind"
  proof -
    fix kind show "h1 kind = h2 kind"
      using assms by (cases kind) (simp_all add: dependency_root_commitment_def)
  qed
  have FUN: "h1 = h2" using EACH by (simp add: fun_eq_iff)
  have DOM: "d1 = d2" using assms by (simp add: dependency_root_commitment_def)
  show ?thesis using FUN DOM by simp
qed

text \<open>
  Binding a dependency.  For an IDENTITY binding the endpoint reads the
  holder-judgment declaration and records its result; for every other kind it
  records that the dependency does not judge holders.  A read that could not
  receive its gas reverts the bind.  Otherwise the bind stores the binding
  with its hash, recomputes the dependency root, and advances the dependency
  epoch by one.  The state write of the bind takes the result of the read; the
  rebind of the kernel model reads no declaration and records that the
  dependency does not judge holders, so the holder judgment of the IDENTITY
  binding is set only by a bind from the declaration it read.
\<close>

definition bound_binding ::
  "trust_hash \<Rightarrow> trust_binding_kind \<Rightarrow> compositional_binding \<Rightarrow> bool \<Rightarrow> compositional_binding"
where
  "bound_binding domain kind candidate judges =
     (candidate\<lparr>binding_judges_holders := judges\<rparr>)
       \<lparr>binding_hash :=
          binding_commitment domain kind (candidate\<lparr>binding_judges_holders := judges\<rparr>)\<rparr>"

definition bind_with_judgment ::
  "trust_hash \<Rightarrow> trust_compositional_state \<Rightarrow> trust_binding_kind \<Rightarrow> compositional_binding \<Rightarrow>
   bool \<Rightarrow> trust_compositional_state"
where
  "bind_with_judgment domain st kind candidate judges =
     st\<lparr>compositional_bindings :=
          (compositional_bindings st)(kind := Some (bound_binding domain kind candidate judges)),
        dependency_epoch := dependency_epoch st + 1,
        dependency_root :=
          dependency_root_commitment domain
            (\<lambda>other. if other = kind
               then binding_hash (bound_binding domain kind candidate judges)
               else bound_hash st other)\<rparr>"

definition bind_dependency ::
  "trust_hash \<Rightarrow> trust_compositional_state \<Rightarrow> trust_binding_kind \<Rightarrow> compositional_binding \<Rightarrow>
   holder_judgment_observation \<Rightarrow> trust_compositional_state option"
where
  "bind_dependency domain st kind candidate observation =
     (case (if kind = TRUST_IDENTITY then classify_holder_judgment observation
            else Judgment_Recorded False) of
        Judgment_Bind_Reverts \<Rightarrow> None
      | Judgment_Recorded judges \<Rightarrow> Some (bind_with_judgment domain st kind candidate judges))"

lemma bound_binding_fields:
  "binding_judges_holders (bound_binding domain kind candidate judges) = judges \<and>
   binding_endpoint (bound_binding domain kind candidate judges) = binding_endpoint candidate \<and>
   binding_code_id (bound_binding domain kind candidate judges) = binding_code_id candidate \<and>
   binding_configuration (bound_binding domain kind candidate judges) =
     binding_configuration candidate \<and>
   binding_schema (bound_binding domain kind candidate judges) = binding_schema candidate \<and>
   binding_epoch (bound_binding domain kind candidate judges) = binding_epoch candidate \<and>
   binding_hash_wf domain kind (bound_binding domain kind candidate judges)"
  by (simp add: bound_binding_def binding_hash_wf_def binding_commitment_def
      binding_hash_preimage_def)

lemma bind_with_judgment_state:
  "compositional_bindings (bind_with_judgment domain st kind candidate judges) kind =
     Some (bound_binding domain kind candidate judges) \<and>
   (\<forall>other. other \<noteq> kind \<longrightarrow>
      compositional_bindings (bind_with_judgment domain st kind candidate judges) other =
      compositional_bindings st other) \<and>
   dependency_epoch (bind_with_judgment domain st kind candidate judges) = dependency_epoch st + 1 \<and>
   dependency_root_recomputed domain (bind_with_judgment domain st kind candidate judges)"
proof -
  let ?post = "bind_with_judgment domain st kind candidate judges"
  have HASHES: "bound_hash ?post =
      (\<lambda>other. if other = kind
         then binding_hash (bound_binding domain kind candidate judges)
         else bound_hash st other)"
    by (auto simp: bound_hash_def bind_with_judgment_def rebind_dependency_def fun_eq_iff)
  have ROOT: "dependency_root ?post =
      dependency_root_commitment domain
        (\<lambda>other. if other = kind
           then binding_hash (bound_binding domain kind candidate judges)
           else bound_hash st other)"
    by (simp add: bind_with_judgment_def rebind_dependency_def)
  show ?thesis
    using HASHES ROOT
    by (simp add: bind_with_judgment_def rebind_dependency_def dependency_root_recomputed_def)
qed

lemma bind_dependency_result:
  assumes "bind_dependency domain st kind candidate observation = Some post"
  shows "\<exists>judges. post = bind_with_judgment domain st kind candidate judges \<and>
           (kind = TRUST_IDENTITY \<longrightarrow>
              classify_holder_judgment observation = Judgment_Recorded judges) \<and>
           (kind \<noteq> TRUST_IDENTITY \<longrightarrow> \<not> judges)"
  using assms
  by (cases "kind = TRUST_IDENTITY"; cases "classify_holder_judgment observation")
     (auto simp: bind_dependency_def)

theorem bind_reverts_exactly_on_a_short_gas_identity_read:
  "bind_dependency domain st kind candidate observation = None \<longleftrightarrow>
     kind = TRUST_IDENTITY \<and> \<not> judgment_gas_received observation"
  by (auto simp: bind_dependency_def classify_holder_judgment_def)

theorem bound_identity_judges_holders_exactly_on_the_declared_tag:
  assumes "bind_dependency domain st TRUST_IDENTITY candidate observation = Some post"
  shows "identity_judges_holders post \<longleftrightarrow>
           judgment_call_ok observation \<and> judgment_length observation = 32 \<and>
           judgment_word observation = holder_judgment_tag"
proof -
  obtain judges where POST: "post = bind_with_judgment domain st TRUST_IDENTITY candidate judges"
    and READ: "classify_holder_judgment observation = Judgment_Recorded judges"
    using bind_dependency_result[OF assms] by auto
  have "identity_judges_holders post = judges"
    using POST bind_with_judgment_state[of domain st TRUST_IDENTITY candidate judges]
      bound_binding_fields[of domain TRUST_IDENTITY candidate judges]
    by (simp add: identity_judges_holders_def)
  then show ?thesis
    using READ by (auto simp: classify_holder_judgment_def split: if_splits)
qed

theorem binding_of_another_kind_records_no_holder_judgment:
  assumes BOUND: "bind_dependency domain st kind candidate observation = Some post"
      and OTHER: "kind \<noteq> TRUST_IDENTITY"
  shows "map_option binding_judges_holders (compositional_bindings post kind) = Some False \<and>
         identity_judges_holders post = identity_judges_holders st"
proof -
  obtain judges where POST: "post = bind_with_judgment domain st kind candidate judges"
    and NOT: "\<not> judges"
    using bind_dependency_result[OF BOUND] OTHER by auto
  show ?thesis
    using POST NOT OTHER bind_with_judgment_state[of domain st kind candidate judges]
      bound_binding_fields[of domain kind candidate judges]
    by (simp add: identity_judges_holders_def)
qed

theorem bind_establishes_the_hash_the_root_and_the_epoch:
  assumes "bind_dependency domain st kind candidate observation = Some post"
  shows "\<exists>bound. compositional_bindings post kind = Some bound \<and>
           binding_hash_wf domain kind bound \<and>
           binding_endpoint bound = binding_endpoint candidate \<and>
           binding_code_id bound = binding_code_id candidate \<and>
           binding_configuration bound = binding_configuration candidate \<and>
           binding_schema bound = binding_schema candidate \<and>
           binding_epoch bound = binding_epoch candidate"
    and "dependency_root_recomputed domain post"
    and "dependency_epoch post = dependency_epoch st + 1"
proof -
  obtain judges where POST: "post = bind_with_judgment domain st kind candidate judges"
    using bind_dependency_result[OF assms] by auto
  note STATE = bind_with_judgment_state[of domain st kind candidate judges]
  note FIELDS = bound_binding_fields[of domain kind candidate judges]
  show "\<exists>bound. compositional_bindings post kind = Some bound \<and>
           binding_hash_wf domain kind bound \<and>
           binding_endpoint bound = binding_endpoint candidate \<and>
           binding_code_id bound = binding_code_id candidate \<and>
           binding_configuration bound = binding_configuration candidate \<and>
           binding_schema bound = binding_schema candidate \<and>
           binding_epoch bound = binding_epoch candidate"
    using POST STATE FIELDS by simp
  show "dependency_root_recomputed domain post" using POST STATE by simp
  show "dependency_epoch post = dependency_epoch st + 1" using POST STATE by simp
qed

theorem binding_without_the_declaration_refuses_a_release_to_another_account:
  assumes BOUND: "bind_dependency domain st TRUST_IDENTITY candidate observation = Some post"
      and MISSING: "\<not> judgment_call_ok observation \<or> judgment_length observation \<noteq> 32 \<or>
                    judgment_word observation \<noteq> holder_judgment_tag"
      and KIND: "reversal_kind command = TRUST_RELEASE"
      and DEST: "reversal_destination command \<noteq> 0"
  shows "\<not> reversal_admissible post command"
proof -
  have "\<not> identity_judges_holders post"
    using bound_identity_judges_holders_exactly_on_the_declared_tag[OF BOUND] MISSING by blast
  then show ?thesis
    by (rule release_to_another_account_is_not_admissible_without_holder_judgment[OF KIND DEST])
qed

text \<open>
  A change of the holder judgment is a rebind.  When a bind replaces the
  IDENTITY binding by one whose judgment record differs, the binding hash
  differs, the recomputed dependency root differs, the endpoint reads the new
  record, and no command that carries the previous root is current.  The
  premises are on the state before the bind: its IDENTITY binding carries its
  hash, and its root is recomputed from the binding hashes.
\<close>

theorem holder_judgment_change_is_rebind:
  assumes OLD: "compositional_bindings st TRUST_IDENTITY = Some old"
      and OLDWF: "binding_hash_wf domain TRUST_IDENTITY old"
      and ROOT0: "dependency_root_recomputed domain st"
      and CHANGED: "judges \<noteq> binding_judges_holders old"
  shows "binding_hash (bound_binding domain TRUST_IDENTITY candidate judges) \<noteq> binding_hash old \<and>
         dependency_root (bind_with_judgment domain st TRUST_IDENTITY candidate judges) \<noteq>
           dependency_root st \<and>
         identity_judges_holders (bind_with_judgment domain st TRUST_IDENTITY candidate judges) =
           judges \<and>
         (\<forall>command. forward_dependency_root command = dependency_root st \<longrightarrow>
            \<not> forward_current_dependency
                (bind_with_judgment domain st TRUST_IDENTITY candidate judges) command) \<and>
         (\<forall>command. reversal_dependency_root command = dependency_root st \<longrightarrow>
            \<not> reversal_current_dependency
                (bind_with_judgment domain st TRUST_IDENTITY candidate judges) command)"
proof -
  let ?new = "bound_binding domain TRUST_IDENTITY candidate judges"
  let ?post = "bind_with_judgment domain st TRUST_IDENTITY candidate judges"
  have FIELDS: "binding_judges_holders ?new = judges \<and> binding_hash_wf domain TRUST_IDENTITY ?new"
    using bound_binding_fields[of domain TRUST_IDENTITY candidate judges] by simp
  have NEWWF: "binding_hash_wf domain TRUST_IDENTITY ?new" using FIELDS by simp
  have DIFF: "binding_judges_holders ?new \<noteq> binding_judges_holders old"
    using FIELDS CHANGED by simp
  have HASH: "binding_hash ?new \<noteq> binding_hash old"
    by (rule holder_judgment_is_bound_by_the_binding_hash[OF NEWWF OLDWF DIFF])
  note STATE = bind_with_judgment_state[of domain st TRUST_IDENTITY candidate judges]
  have ROOT1: "dependency_root_recomputed domain ?post" using STATE by simp
  have BOUND0: "bound_hash st TRUST_IDENTITY = binding_hash old"
    using OLD by (simp add: bound_hash_def)
  have BOUND1: "bound_hash ?post TRUST_IDENTITY = binding_hash ?new"
    using STATE by (simp add: bound_hash_def)
  have ROOT: "dependency_root ?post \<noteq> dependency_root st"
  proof
    assume SAME: "dependency_root ?post = dependency_root st"
    have "dependency_root_commitment domain (bound_hash ?post) =
          dependency_root_commitment domain (bound_hash st)"
      using SAME ROOT0 ROOT1 by (simp add: dependency_root_recomputed_def)
    then have "bound_hash ?post = bound_hash st"
      using dependency_root_commitment_is_injective by blast
    then have "bound_hash ?post TRUST_IDENTITY = bound_hash st TRUST_IDENTITY" by simp
    then show False using BOUND0 BOUND1 HASH by simp
  qed
  have JUDGE: "identity_judges_holders ?post = judges"
    using STATE FIELDS by (simp add: identity_judges_holders_def)
  show ?thesis
    using HASH ROOT JUDGE
    by (auto simp: forward_current_dependency_def reversal_current_dependency_def)
qed

text \<open>The premises of the rebind theorem hold for two binds of the IDENTITY dependency
  that follow each other: the bind operation establishes the hashes and the roots.\<close>

theorem rebinding_identity_with_a_changed_declaration_changes_the_root:
  assumes FIRST: "bind_dependency domain st TRUST_IDENTITY first_candidate first_observation =
                    Some middle"
      and SECOND: "bind_dependency domain middle TRUST_IDENTITY second_candidate
                     second_observation = Some post"
      and CHANGED: "identity_judges_holders post \<noteq> identity_judges_holders middle"
  shows "dependency_root post \<noteq> dependency_root middle \<and>
         dependency_epoch post = dependency_epoch middle + 1 \<and>
         (\<forall>command. forward_current_dependency middle command \<longrightarrow>
            \<not> forward_current_dependency post command) \<and>
         (\<forall>command. reversal_current_dependency middle command \<longrightarrow>
            \<not> reversal_current_dependency post command)"
proof -
  obtain old where OLD: "compositional_bindings middle TRUST_IDENTITY = Some old"
    and OLDWF: "binding_hash_wf domain TRUST_IDENTITY old"
    using bind_establishes_the_hash_the_root_and_the_epoch(1)[OF FIRST] by blast
  have ROOT0: "dependency_root_recomputed domain middle"
    by (rule bind_establishes_the_hash_the_root_and_the_epoch(2)[OF FIRST])
  obtain new where NEW: "compositional_bindings post TRUST_IDENTITY = Some new"
    and NEWWF: "binding_hash_wf domain TRUST_IDENTITY new"
    using bind_establishes_the_hash_the_root_and_the_epoch(1)[OF SECOND] by blast
  have ROOT1: "dependency_root_recomputed domain post"
    by (rule bind_establishes_the_hash_the_root_and_the_epoch(2)[OF SECOND])
  have EPOCH: "dependency_epoch post = dependency_epoch middle + 1"
    by (rule bind_establishes_the_hash_the_root_and_the_epoch(3)[OF SECOND])
  have DIFF: "binding_judges_holders new \<noteq> binding_judges_holders old"
    using CHANGED OLD NEW by (simp add: identity_judges_holders_def)
  have HASH: "binding_hash new \<noteq> binding_hash old"
    by (rule holder_judgment_is_bound_by_the_binding_hash[OF NEWWF OLDWF DIFF])
  have ROOT: "dependency_root post \<noteq> dependency_root middle"
  proof
    assume SAME: "dependency_root post = dependency_root middle"
    have "dependency_root_commitment domain (bound_hash post) =
          dependency_root_commitment domain (bound_hash middle)"
      using SAME ROOT0 ROOT1 by (simp add: dependency_root_recomputed_def)
    then have "bound_hash post = bound_hash middle"
      using dependency_root_commitment_is_injective by blast
    then have "bound_hash post TRUST_IDENTITY = bound_hash middle TRUST_IDENTITY" by simp
    then show False using OLD NEW HASH by (simp add: bound_hash_def)
  qed
  show ?thesis
    using ROOT EPOCH
    by (auto simp: forward_current_dependency_def reversal_current_dependency_def)
qed

end
