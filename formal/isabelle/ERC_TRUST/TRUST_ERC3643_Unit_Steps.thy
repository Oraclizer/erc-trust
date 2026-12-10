(*
  The transactions of an ERC-3643 conformance unit.

  A step is one top-level call: a typed command, holding operation or
  resynchronisation through the adapter; an operation of the issuer gate or of
  the authority registers through the governor; an ordinary transfer; a call
  of any other account to a function of the token suite; a cross-chain
  message; or a change of the claims of an identity.  The contracts of the
  unit act only through the code modelled here, so a top-level call to the
  suite names another caller.

  Every successful step, taken where both TRUST modules are bound and no
  recorded movement is pending, is a kernel transition on the view, an
  ordinary transfer the kernel allows, a change of an authority register or a
  binding, the credit of a holding recalled from another chain, or leaves the
  view as it was.
*)

theory TRUST_ERC3643_Unit_Steps
  imports TRUST_ERC3643_Operations
begin

section \<open>Calls\<close>

datatype gate_call =
    Gate_Register trust_address trex_identity
  | Gate_Delete trust_address
  | Gate_Module trust_address bool compositional_binding
  | Gate_Rule_Values "trex_identity \<Rightarrow> bool" bool compositional_binding
  | Gate_Add_Claim bool

datatype director_call =
    Direct_Authority trust_authority_ref trust_address bool
  | Direct_Issuer_Authority trust_authority_ref trust_address bool

datatype suite_call =
    Suite_Freeze trust_address nat
  | Suite_Unfreeze trust_address nat
  | Suite_Address_Freeze trust_address bool
  | Suite_Pause bool
  | Suite_Register trust_address trex_identity
  | Suite_Delete trust_address
  | Suite_Rule_Values "trex_identity \<Rightarrow> bool" bool
  | Suite_Module trust_address bool
  | Suite_Set_Compliance trust_address
  | Suite_Set_Registry trust_address
  | Suite_Set_Route bool
  | Suite_Grant trex_permission trust_address
  | Suite_Revoke trex_permission trust_address
  | Suite_Renounce trex_permission
  | Suite_Role_Admin trex_permission trex_permission
  | Suite_Upgrade nat trust_hash
  | Suite_Beacon_Owner nat trust_address
  | Suite_Recall trust_address nat
  | Suite_Factory_Link trust_address trex_identity
  | Suite_Claims "trex_identity \<Rightarrow> bool"

datatype unit_call =
    Unit_Forward issuer_modules trust_address nat trust_forward_command trust_success_witness
  | Unit_Reversal issuer_modules trust_address nat trust_reversal_command trust_reversal_witness
  | Unit_Holding issuer_modules trust_address nat trust_holding_command trust_holding_witness
  | Unit_Resync trust_address
  | Unit_Gate trust_address gate_call
  | Unit_Direct trust_address director_call
  | Unit_Transfer issuer_modules trust_address trust_address nat
  | Unit_Mint issuer_modules trust_address trust_address nat
  | Unit_Burn issuer_modules trust_address trust_address nat
  | Unit_Forced issuer_modules trust_address trust_address trust_address nat
  | Unit_Recovery issuer_modules trust_address trust_address trust_address trex_identity
  | Unit_Delegate issuer_modules trust_address trust_address nat
  | Unit_Settle issuer_modules trust_address nat
  | Unit_Suite trust_address suite_call

definition adapter_call :: "unit_call \<Rightarrow> bool" where
  "adapter_call call \<longleftrightarrow>
     (case call of
        Unit_Forward _ _ _ _ _ \<Rightarrow> True
      | Unit_Reversal _ _ _ _ _ \<Rightarrow> True
      | Unit_Holding _ _ _ _ _ \<Rightarrow> True
      | Unit_Resync _ \<Rightarrow> True
      | _ \<Rightarrow> False)"

section \<open>Suite functions that involve no module\<close>

text \<open>The claims of an identity change without any permission of the suite: their issuers
  revoke or remove them and they expire.  The recall of a holding and a factory link need no
  permission of the suite either.\<close>

definition suite_step :: "trust_address \<Rightarrow> suite_call \<Rightarrow> trex_suite \<Rightarrow> trex_suite option" where
  "suite_step caller call s =
     (case call of
        Suite_Freeze account amount \<Rightarrow> trex_freeze_partial caller account amount s
      | Suite_Unfreeze account amount \<Rightarrow> trex_unfreeze_partial caller account amount s
      | Suite_Address_Freeze account flag \<Rightarrow> trex_set_address_frozen caller account flag s
      | Suite_Pause flag \<Rightarrow> trex_set_paused caller flag s
      | Suite_Register wallet identity \<Rightarrow> trex_register caller wallet identity s
      | Suite_Delete wallet \<Rightarrow> trex_delete_registration caller wallet s
      | Suite_Rule_Values claims disabled \<Rightarrow> trex_set_rule_values caller claims disabled s
      | Suite_Module module bound \<Rightarrow> trex_set_module caller module bound s
      | Suite_Set_Compliance compliance \<Rightarrow> trex_set_compliance caller compliance s
      | Suite_Set_Registry registry \<Rightarrow> trex_set_registry caller registry s
      | Suite_Set_Route open_route \<Rightarrow> trex_set_route caller open_route s
      | Suite_Grant permission account \<Rightarrow> trex_grant caller permission account s
      | Suite_Revoke permission account \<Rightarrow> trex_revoke caller permission account s
      | Suite_Renounce permission \<Rightarrow> trex_renounce caller permission s
      | Suite_Role_Admin permission admin \<Rightarrow> trex_set_role_admin caller permission admin s
      | Suite_Upgrade beacon code \<Rightarrow> trex_upgrade_beacon caller beacon code s
      | Suite_Beacon_Owner beacon owner \<Rightarrow> trex_transfer_beacon caller beacon owner s
      | Suite_Recall dst amount \<Rightarrow> trex_recall dst amount s
      | Suite_Factory_Link wallet identity \<Rightarrow> trex_factory_link wallet identity s
      | Suite_Claims claims \<Rightarrow> Some (s\<lparr>sx_claims_ok := claims\<rparr>))"

lemmas suite_facts = U6_freeze_partial U6_unfreeze_partial U6_set_address_frozen U16_pause
  U8_register U8_delete_registration U8_rule_values U7_set_module U11_set_compliance
  U11_set_registry U11_set_route U9_grant U9_revoke U9_renounce U9_set_role_admin
  U10_upgrade_beacon U10_transfer_beacon U12_recall U14_factory_link

lemma suite_step_balances:
  assumes "suite_step caller call s = Some s'"
  shows "sx_token s' = sx_token s \<and>
         ((sx_balance s' = sx_balance s \<and> sx_native_supply s' = sx_native_supply s) \<or>
          (\<exists>dst amount. call = Suite_Recall dst amount \<and>
             sx_balance s' = (sx_balance s)(dst := sx_balance s dst + amount) \<and>
             sx_native_supply s' = sx_native_supply s + amount))"
  using assms by (cases call) (auto simp: suite_step_def suite_facts)

section \<open>The governor: issuer gate and authority registers\<close>

text \<open>After the seal the governor offers the issuer the gate and nothing else.  A change of
  the compliance contract's modules or of the registry's rule values rebinds the
  corresponding dependency of the adapter; after a change of the rule values and after an
  added claim the gate reverts unless the registry still reports the adapter verified.\<close>

text \<open>The candidate carries the upstream configuration observation. The unit keeps the
  dependency address, increments the binding's own epoch, and commits both the binding and
  its root with the kernel's version 3 binding operation. The registry implements the
  profile's same-holder judgment; the policy binding has no such judgment.\<close>

definition next_unit_binding ::
  "trust_compositional_state \<Rightarrow> trust_binding_kind \<Rightarrow> compositional_binding \<Rightarrow>
   compositional_binding"
where
  "next_unit_binding st kind candidate =
     (case compositional_bindings st kind of
        None \<Rightarrow> candidate\<lparr>binding_epoch := 1\<rparr>
      | Some old \<Rightarrow> candidate\<lparr>binding_endpoint := binding_endpoint old,
                                  binding_epoch := Suc (binding_epoch old)\<rparr>)"

definition unit_rebound_kernel ::
  "trust_compositional_state \<Rightarrow> trust_binding_kind \<Rightarrow> compositional_binding \<Rightarrow>
   trust_compositional_state"
where
  "unit_rebound_kernel st kind candidate =
     bind_with_judgment trust_domain_v3 st kind (next_unit_binding st kind candidate)
       (kind = TRUST_IDENTITY)"

lemma unit_rebound_kernel_writes_binding:
  "compositional_bindings (unit_rebound_kernel st kind candidate) kind =
     Some (bound_binding trust_domain_v3 kind (next_unit_binding st kind candidate)
             (kind = TRUST_IDENTITY))"
  "dependency_epoch (unit_rebound_kernel st kind candidate) = Suc (dependency_epoch st)"
  "dependency_root_recomputed trust_domain_v3 (unit_rebound_kernel st kind candidate)"
  using bind_with_judgment_state[of trust_domain_v3 st kind "next_unit_binding st kind candidate"
          "kind = TRUST_IDENTITY"]
  by (simp_all add: unit_rebound_kernel_def)

theorem unit_rebound_kernel_changes_committed_root:
  assumes OLD: "compositional_bindings st kind = Some old"
      and HASH: "binding_hash_wf trust_domain_v3 kind old"
      and ROOT: "dependency_root_recomputed trust_domain_v3 st"
  shows "dependency_root (unit_rebound_kernel st kind candidate) \<noteq> dependency_root st"
proof
  let ?post = "unit_rebound_kernel st kind candidate"
  let ?next = "next_unit_binding st kind candidate"
  let ?bound = "bound_binding trust_domain_v3 kind ?next (kind = TRUST_IDENTITY)"
  assume SAME: "dependency_root ?post = dependency_root st"
  have "dependency_root_commitment trust_domain_v3 (bound_hash ?post) =
          dependency_root_commitment trust_domain_v3 (bound_hash st)"
    using SAME ROOT unit_rebound_kernel_writes_binding(3)[of st kind candidate]
    by (simp add: dependency_root_recomputed_def)
  then have "bound_hash ?post = bound_hash st"
    using dependency_root_commitment_is_injective by blast
  then have "bound_hash ?post kind = bound_hash st kind" by simp
  then have "binding_hash ?bound = binding_hash old"
    using OLD unit_rebound_kernel_writes_binding(1)[of st kind candidate]
    by (simp add: bound_hash_def)
  then have "binding_commitment trust_domain_v3 kind ?bound =
               binding_commitment trust_domain_v3 kind old"
    using HASH bound_binding_fields[of trust_domain_v3 kind ?next "kind = TRUST_IDENTITY"]
    by (simp add: binding_hash_wf_def)
  then have "binding_epoch ?bound = binding_epoch old"
    using binding_commitment_is_injective by blast
  moreover have "binding_epoch ?bound = Suc (binding_epoch old)"
    using OLD by (simp add: bound_binding_def next_unit_binding_def)
  ultimately show False by simp
qed

theorem unit_rebound_kernel_stales_current_requests:
  "forward_current_dependency st forward \<Longrightarrow>
     \<not> forward_current_dependency (unit_rebound_kernel st kind candidate) forward"
  "reversal_current_dependency st reversal \<Longrightarrow>
     \<not> reversal_current_dependency (unit_rebound_kernel st kind candidate) reversal"
  "holding_current_dependency st holding \<Longrightarrow>
     \<not> holding_current_dependency (unit_rebound_kernel st kind candidate) holding"
  by (simp_all add: forward_current_dependency_def reversal_current_dependency_def
      holding_current_dependency_def unit_rebound_kernel_writes_binding(2))

definition unit_gate ::
  "erc3643_unit \<Rightarrow> trust_address \<Rightarrow> gate_call \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow>
   (adapter_state \<times> trex_suite) option"
where
  "unit_gate U caller call state =
     (case state of (ad, s) \<Rightarrow>
        (if \<not> unit_sealed_suite U \<or> caller \<noteq> unit_issuer U then None
         else (case call of
                 Gate_Register wallet identity \<Rightarrow>
                   map_option (Pair ad) (trex_register (unit_governor U) wallet identity s)
               | Gate_Delete wallet \<Rightarrow>
                   (if wallet = unit_adapter U then None
                    else map_option (Pair ad) (trex_delete_registration (unit_governor U) wallet s))
               | Gate_Module module bound binding \<Rightarrow>
                   (if module = unit_rule_module U \<or> module = unit_tracker_module U then None
                    else (case trex_set_module (unit_governor U) module bound s of
                            None \<Rightarrow> None
                          | Some s1 \<Rightarrow>
                              Some (ad\<lparr>ad_kernel :=
                                         unit_rebound_kernel (ad_kernel ad) TRUST_POLICY binding\<rparr>,
                                    s1)))
               | Gate_Rule_Values claims disabled binding \<Rightarrow>
                   (case trex_set_rule_values (unit_governor U) claims disabled s of
                      None \<Rightarrow> None
                    | Some s1 \<Rightarrow>
                        (if \<not> trex_verified s1 (unit_adapter U)
                         then None
                         else Some (ad\<lparr>ad_kernel :=
                                         unit_rebound_kernel (ad_kernel ad) TRUST_IDENTITY binding\<rparr>,
                                    s1)))
               | Gate_Add_Claim valid \<Rightarrow>
                   (let s1 = s\<lparr>sx_claims_ok := (sx_claims_ok s)
                                   (sx_stored_identity s (unit_adapter U) := valid)\<rparr>
                    in if \<not> trex_verified s1 (unit_adapter U) then None else Some (ad, s1)))))"

theorem issuer_gate_module_rebinds_once:
  assumes "unit_gate U caller (Gate_Module module bound binding) (ad, s) = Some (ad', s')"
  shows "module \<noteq> unit_rule_module U \<and> module \<noteq> unit_tracker_module U"
    and "ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) TRUST_POLICY binding"
    and "dependency_epoch (ad_kernel ad') = Suc (dependency_epoch (ad_kernel ad))"
proof -
  have EFFECT: "module \<noteq> unit_rule_module U \<and> module \<noteq> unit_tracker_module U \<and>
                ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) TRUST_POLICY binding"
    using assms by (auto simp: unit_gate_def split: if_splits option.splits)
  then show "module \<noteq> unit_rule_module U \<and> module \<noteq> unit_tracker_module U" by blast
  show "ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) TRUST_POLICY binding"
    using EFFECT by blast
  show "dependency_epoch (ad_kernel ad') = Suc (dependency_epoch (ad_kernel ad))"
    using EFFECT by (simp add: unit_rebound_kernel_writes_binding(2))
qed

theorem issuer_gate_rule_values_rebind_once:
  assumes "unit_gate U caller (Gate_Rule_Values claims disabled binding) (ad, s) = Some (ad', s')"
  shows "trex_verified s' (unit_adapter U)"
    and "ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) TRUST_IDENTITY binding"
    and "dependency_epoch (ad_kernel ad') = Suc (dependency_epoch (ad_kernel ad))"
    and "identity_judges_holders (ad_kernel ad')"
proof -
  have EFFECT: "trex_verified s' (unit_adapter U) \<and>
                ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) TRUST_IDENTITY binding"
    using assms by (auto simp: unit_gate_def split: if_splits option.splits)
  then show "trex_verified s' (unit_adapter U)" by blast
  show KERNEL: "ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) TRUST_IDENTITY binding"
    using EFFECT by blast
  show "dependency_epoch (ad_kernel ad') = Suc (dependency_epoch (ad_kernel ad))"
    using KERNEL by (simp add: unit_rebound_kernel_writes_binding(2))
  show "identity_judges_holders (ad_kernel ad')"
    by (simp add: KERNEL identity_judges_holders_def unit_rebound_kernel_writes_binding(1)
        bound_binding_def)
qed

theorem issuer_gate_addition_preserves_adapter_verification:
  assumes "unit_gate U caller (Gate_Add_Claim valid) (ad, s) = Some (ad', s')"
  shows "trex_verified s' (unit_adapter U)" and "ad' = ad"
  using assms by (auto simp: unit_gate_def Let_def split: if_splits)

theorem issuer_gate_protects_adapter_registration:
  "unit_gate U caller (Gate_Delete (unit_adapter U)) state = None"
  by (cases state) (simp add: unit_gate_def)

definition unit_direct ::
  "erc3643_unit \<Rightarrow> trust_address \<Rightarrow> director_call \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow>
   (adapter_state \<times> trex_suite) option"
where
  "unit_direct U caller call state =
     (case state of (ad, s) \<Rightarrow>
        (if caller \<noteq> unit_director U then None
         else (case call of
                 Direct_Authority ref account active \<Rightarrow>
                   Some (ad\<lparr>ad_kernel := rotate_authority (ad_kernel ad) ref account active\<rparr>, s)
               | Direct_Issuer_Authority ref account active \<Rightarrow>
                   Some (ad\<lparr>ad_kernel := rotate_issuer_authority (ad_kernel ad) ref account active\<rparr>,
                         s))))"

section \<open>Steps\<close>

definition unit_contract :: "erc3643_unit \<Rightarrow> trex_suite \<Rightarrow> trust_address \<Rightarrow> bool" where
  "unit_contract U s account \<longleftrightarrow>
     account = unit_adapter U \<or> account = unit_governor U \<or> account = sx_token s \<or>
     account = unit_registry U \<or> account = unit_compliance U \<or>
     account = unit_rule_module U \<or> account = unit_tracker_module U"

definition outsider :: "erc3643_unit \<Rightarrow> trex_suite \<Rightarrow> trust_address \<Rightarrow> bool" where
  "outsider U s caller \<longleftrightarrow> caller \<noteq> 0 \<and> \<not> unit_contract U s caller"

definition unit_step ::
  "erc3643_unit \<Rightarrow> unit_call \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> (adapter_state \<times> trex_suite) option"
where
  "unit_step U call state =
     (case state of (ad, s) \<Rightarrow>
        (case call of
           Unit_Forward env sender time command witness \<Rightarrow>
             adapter_forward U env sender time command witness (ad, s)
         | Unit_Reversal env sender time command witness \<Rightarrow>
             adapter_reversal U env sender time command witness (ad, s)
         | Unit_Holding env sender time command witness \<Rightarrow>
             adapter_supply U env sender time command witness (ad, s)
         | Unit_Resync account \<Rightarrow> adapter_resync U account (ad, s)
         | Unit_Gate caller gate \<Rightarrow> unit_gate U caller gate (ad, s)
         | Unit_Direct caller direct \<Rightarrow> unit_direct U caller direct (ad, s)
         | Unit_Transfer env src dst amount \<Rightarrow>
             map_option prod.swap (trex_transfer (unit_hooks U env) src dst amount s ad)
         | Unit_Mint env caller dst amount \<Rightarrow>
             (if outsider U s caller
              then map_option prod.swap (trex_mint (unit_hooks U env) caller dst amount s ad)
              else None)
         | Unit_Burn env caller src amount \<Rightarrow>
             (if outsider U s caller
              then map_option prod.swap (trex_burn (unit_hooks U env) caller src amount s ad)
              else None)
         | Unit_Forced env caller src dst amount \<Rightarrow>
             (if outsider U s caller
              then map_option prod.swap
                     (trex_forced_transfer (unit_hooks U env) caller src dst amount s ad)
              else None)
         | Unit_Recovery env caller lost new holder \<Rightarrow>
             (if outsider U s caller
              then map_option prod.swap
                     (trex_recovery (unit_hooks U env) caller lost new holder s ad)
              else None)
         | Unit_Delegate env caller holder amount \<Rightarrow>
             (if outsider U s caller
              then map_option prod.swap
                     (trex_delegate_out (unit_hooks U env) caller holder amount s ad)
              else None)
         | Unit_Settle env dst amount \<Rightarrow>
             map_option prod.swap (trex_settle (unit_hooks U env) dst amount s ad)
         | Unit_Suite caller suite \<Rightarrow>
             (if outsider U s caller then map_option (Pair ad) (suite_step caller suite s)
              else None)))"

section \<open>Atomic composition of unit steps\<close>

fun unit_atomic_steps ::
  "erc3643_unit \<Rightarrow> unit_call list \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow>
   (adapter_state \<times> trex_suite) option"
where
  "unit_atomic_steps U [] start = Some start"
| "unit_atomic_steps U (call # rest) start =
     (case unit_step U call start of
        None \<Rightarrow> None
      | Some middle \<Rightarrow> unit_atomic_steps U rest middle)"

lemma unit_atomic_steps_append:
  "unit_atomic_steps U (first @ rest) start =
     (case unit_atomic_steps U first start of
        None \<Rightarrow> None
      | Some middle \<Rightarrow> unit_atomic_steps U rest middle)"
  by (induction first arbitrary: start) (simp_all split: option.split)

definition unit_transaction_state ::
  "erc3643_unit \<Rightarrow> unit_call list \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow>
   adapter_state \<times> trex_suite"
where
  "unit_transaction_state U calls start =
     (case unit_atomic_steps U calls start of None \<Rightarrow> start | Some final \<Rightarrow> final)"

theorem rejected_unit_transaction_is_full_state_stutter:
  assumes "unit_atomic_steps U calls start = None"
  shows "unit_transaction_state U calls start = start"
  using assms by (simp add: unit_transaction_state_def)

section \<open>Row 3: the rule module and an ordinary transfer\<close>

theorem rule_module_answer:
  "trust_rule_limit st \<lparr>move_source = src, move_destination = dst, move_amount = amount,
                         move_kind = kind\<rparr> =
     (if restriction_flags st dst \<or> (src \<noteq> 0 \<and> restriction_flags st src) then Some 0
      else if src \<noteq> 0 \<and> (frozen_targets st src \<noteq> 0 \<or> custody_backing st src \<noteq> 0)
           then Some (ordinary_available st src)
      else None)"
  by (simp add: trust_rule_limit_def Let_def)

text \<open>An ordinary transfer that the rule module admits.  A positive amount is an ordinary
  transfer the kernel allows; an amount of zero passes a rule module whose answer is zero
  and moves nothing.\<close>

theorem ordinary_transfer_through_the_rule_module:
  assumes BOUND: "unit_rule_module U \<in> sx_modules s"
      and OK: "trex_transfer (unit_hooks U env) src dst amount s ad = Some (s', ad')"
  shows "amount_within amount
           (trust_rule_limit (unit_view ad s)
              \<lparr>move_source = src, move_destination = dst, move_amount = amount,
               move_kind = Move_Transfer\<rparr>)"
    and "0 < amount \<Longrightarrow> ordinary_transfer_allowed (unit_view ad s) src dst amount"
    and "unit_view ad' s' = ordinary_transfer_state (unit_view ad s) src dst amount"
    and "ad' = ad"
    and "s' = s\<lparr>sx_balance := move_balance (sx_balance s) src dst amount\<rparr>"
proof -
  let ?view = "unit_view ad s"
  let ?m = "\<lparr>move_source = src, move_destination = dst, move_amount = amount,
             move_kind = Move_Transfer\<rparr>"
  note F = OK[unfolded U5_ordinary_transfer]
  have CAN: "trex_can_transfer (unit_hooks U env) ad s ?m" using F by simp
  have RULE: "amount_within amount (trust_rule_limit ?view ?m)"
    using CAN BOUND by (simp add: U7_can_transfer unit_hooks_def amount_within_limit_min)
  have TR: "hook_tracker (unit_hooks U env) s ?m ad = Some ad'" using F by simp
  have SAME: "ad' = ad" using TR by (auto simp: unit_hooks_def trust_tracker_def split: if_splits)
  have POST: "s' = s\<lparr>sx_balance := move_balance (sx_balance s) src dst amount\<rparr>" using F by simp
  show "amount_within amount (trust_rule_limit ?view ?m)" by (rule RULE)
  show "ad' = ad" by (rule SAME)
  show "s' = s\<lparr>sx_balance := move_balance (sx_balance s) src dst amount\<rparr>" by (rule POST)
  show "unit_view ad' s' = ordinary_transfer_state ?view src dst amount"
    using SAME POST by (simp add: unit_view_def ordinary_transfer_state_def)
  show "ordinary_transfer_allowed ?view src dst amount" if POSITIVE: "0 < amount"
  proof -
    have NZ: "src \<noteq> 0" "dst \<noteq> 0" using F by simp_all
    have FREE: "amount \<le> sx_balance s src - sx_frozen s src" using F by simp
    have ANSWER: "amount_within amount
        (if restriction_flags ?view dst \<or> (src \<noteq> 0 \<and> restriction_flags ?view src) then Some 0
         else if src \<noteq> 0 \<and> (frozen_targets ?view src \<noteq> 0 \<or> custody_backing ?view src \<noteq> 0)
              then Some (ordinary_available ?view src)
         else None)"
      using RULE by (simp add: trust_rule_limit_def Let_def)
    have FLAGS: "\<not> restriction_flags ?view src \<and> \<not> restriction_flags ?view dst"
      using ANSWER POSITIVE NZ by (auto simp: U7_amount_within split: if_splits)
    have ROOM: "amount \<le> physical_balances ?view src" using FREE by (simp add: unit_view_fields)
    have CAP: "amount \<le> ordinary_available ?view src"
    proof (cases "frozen_targets ?view src \<noteq> 0 \<or> custody_backing ?view src \<noteq> 0")
      case True
      then show ?thesis using ANSWER FLAGS NZ by (simp add: U7_amount_within)
    next
      case False
      then have "ordinary_available ?view src = physical_balances ?view src"
        by (simp add: ordinary_available_def required_floor_def own_frozen_floor_def)
      then show ?thesis using ROOM by simp
    qed
    show ?thesis using NZ FLAGS ROOM CAP by (simp add: ordinary_transfer_allowed_def)
  qed
qed

lemma zero_transfer_changes_no_balance:
  "move_balance balances src dst 0 = balances"
  by (auto simp: move_balance_def fun_eq_iff)

section \<open>Row 4 at the level of a step: a privileged call no command recorded\<close>

definition unit_guarded :: "erc3643_unit \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> bool" where
  "unit_guarded U state \<longleftrightarrow>
     (case state of (ad, s) \<Rightarrow>
        unit_rule_module U \<in> sx_modules s \<and> unit_tracker_module U \<in> sx_modules s \<and>
        ad_recorded ad = None \<and> custody_confined (unit_adapter U) (ad_kernel ad))"

theorem unrecorded_privileged_calls_fail:
  assumes BOUND: "unit_tracker_module U \<in> sx_modules s" and BOUNDARY: "ad_recorded ad = None"
  shows "trex_mint (unit_hooks U env) caller dst amount s ad = None"
    and "trex_burn (unit_hooks U env) caller src amount s ad = None"
    and "trex_forced_transfer (unit_hooks U env) caller src dst amount s ad = None"
    and "trex_recovery (unit_hooks U env) caller lost new holder s ad = None"
    and "trex_settle (unit_hooks U env) dst amount s ad = None"
    and "trex_delegate_out (unit_hooks U env) caller holder amount s ad = None"
proof -
  have REFUSED: "\<And>m. privileged_kind (move_kind m) \<Longrightarrow> hook_tracker (unit_hooks U env) s m ad = None"
    using tracker_refuses_unrecorded_privileged_movement[OF BOUND] BOUNDARY by simp
  show "trex_mint (unit_hooks U env) caller dst amount s ad = None"
  proof (cases "trex_mint (unit_hooks U env) caller dst amount s ad")
    case None then show ?thesis .
  next
    case (Some result)
    obtain s' ad' where "result = (s', ad')" by (cases result)
    then have "hook_tracker (unit_hooks U env) s
        \<lparr>move_source = 0, move_destination = dst, move_amount = amount, move_kind = Move_Mint\<rparr> ad =
        Some ad'" using Some by (simp add: U3_issuance)
    then show ?thesis using REFUSED[of "\<lparr>move_source = 0, move_destination = dst,
        move_amount = amount, move_kind = Move_Mint\<rparr>"] by (simp add: privileged_kind_def)
  qed
  show "trex_burn (unit_hooks U env) caller src amount s ad = None"
  proof (cases "trex_burn (unit_hooks U env) caller src amount s ad")
    case None then show ?thesis .
  next
    case (Some result)
    obtain s' ad' where "result = (s', ad')" by (cases result)
    then have "hook_tracker (unit_hooks U env) s
        \<lparr>move_source = src, move_destination = 0, move_amount = amount, move_kind = Move_Burn\<rparr> ad =
        Some ad'" using Some by (simp add: U4_burn)
    then show ?thesis using REFUSED[of "\<lparr>move_source = src, move_destination = 0,
        move_amount = amount, move_kind = Move_Burn\<rparr>"] by (simp add: privileged_kind_def)
  qed
  show "trex_forced_transfer (unit_hooks U env) caller src dst amount s ad = None"
  proof (cases "trex_forced_transfer (unit_hooks U env) caller src dst amount s ad")
    case None then show ?thesis .
  next
    case (Some result)
    obtain s' ad' where "result = (s', ad')" by (cases result)
    then have "hook_tracker (unit_hooks U env) s
        \<lparr>move_source = src, move_destination = dst, move_amount = amount, move_kind = Move_Forced\<rparr>
        ad = Some ad'" using Some by (simp add: U1_forced_transfer)
    then show ?thesis using REFUSED[of "\<lparr>move_source = src, move_destination = dst,
        move_amount = amount, move_kind = Move_Forced\<rparr>"] by (simp add: privileged_kind_def)
  qed
  show "trex_recovery (unit_hooks U env) caller lost new holder s ad = None"
  proof (cases "trex_recovery (unit_hooks U env) caller lost new holder s ad")
    case None then show ?thesis .
  next
    case (Some result)
    obtain s' ad' where R: "result = (s', ad')" by (cases result)
    have "hook_tracker (unit_hooks U env) s
        \<lparr>move_source = lost, move_destination = new, move_amount = sx_balance s lost,
         move_kind = Move_Recovery\<rparr> ad = Some ad'"
      using U2_recovery_gates[of "unit_hooks U env" caller lost new holder s ad s' ad'] Some R by simp
    then show ?thesis using REFUSED[of "\<lparr>move_source = lost, move_destination = new,
        move_amount = sx_balance s lost, move_kind = Move_Recovery\<rparr>"] by (simp add: privileged_kind_def)
  qed
  show "trex_settle (unit_hooks U env) dst amount s ad = None"
  proof (cases "trex_settle (unit_hooks U env) dst amount s ad")
    case None then show ?thesis .
  next
    case (Some result)
    obtain s' ad' where "result = (s', ad')" by (cases result)
    then have "hook_tracker (unit_hooks U env) s
        \<lparr>move_source = 0, move_destination = dst, move_amount = amount,
         move_kind = Move_Cross_Chain\<rparr> ad = Some ad'" using Some by (simp add: U12_settlement)
    then show ?thesis using REFUSED[of "\<lparr>move_source = 0, move_destination = dst,
        move_amount = amount, move_kind = Move_Cross_Chain\<rparr>"] by (simp add: privileged_kind_def)
  qed
  show "trex_delegate_out (unit_hooks U env) caller holder amount s ad = None"
  proof (cases "trex_delegate_out (unit_hooks U env) caller holder amount s ad")
    case None then show ?thesis .
  next
    case (Some result)
    obtain s' ad' where "result = (s', ad')" by (cases result)
    then have "hook_tracker (unit_hooks U env) s
        \<lparr>move_source = holder, move_destination = holder, move_amount = amount,
         move_kind = Move_Delegation\<rparr> ad = Some ad'" using Some by (simp add: U12_delegation)
    then show ?thesis
      using tracker_refuses_every_delegation[OF BOUND, of "\<lparr>move_source = holder,
        move_destination = holder, move_amount = amount, move_kind = Move_Delegation\<rparr>" env ad]
      by simp
  qed
qed

section \<open>The projection of a step to the kernel\<close>

definition kernel_projection ::
  "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_compositional_state \<Rightarrow> bool"
where
  "kernel_projection endpoint k k' \<longleftrightarrow>
     k' = k \<or>
     (\<exists>sender time command witness.
        forward_admitted k sender time command witness \<and>
        k' = forward_success_state k command witness) \<or>
     (\<exists>sender time command witness.
        reversal_admitted k sender time command witness \<and>
        k' = reversal_success_state k command witness) \<or>
     (\<exists>answers sender time command witness.
        holding_admitted endpoint answers k sender time command \<and>
        k' = holding_success_state k command witness) \<or>
     (\<exists>src dst amount.
        ordinary_transfer_allowed k src dst amount \<and> k' = ordinary_transfer_state k src dst amount) \<or>
     (\<exists>kind binding. k' = unit_rebound_kernel k kind binding) \<or>
     (\<exists>ref account active. k' = rotate_authority k ref account active) \<or>
     (\<exists>ref account active. k' = rotate_issuer_authority k ref account active) \<or>
     (\<exists>account amount. k' = issue_effect k account amount)"

lemma kernel_projection_same: "kernel_projection endpoint k k"
  by (simp add: kernel_projection_def)

lemma kernel_projection_forward:
  assumes "forward_admitted k sender time command witness"
      and "k' = forward_success_state k command witness"
  shows "kernel_projection endpoint k k'"
proof -
  have "\<exists>sender time command witness.
          forward_admitted k sender time command witness \<and>
          k' = forward_success_state k command witness"
    by (intro exI conjI) (rule assms)+
  then show ?thesis by (simp add: kernel_projection_def)
qed

lemma kernel_projection_reversal:
  assumes "reversal_admitted k sender time command witness"
      and "k' = reversal_success_state k command witness"
  shows "kernel_projection endpoint k k'"
proof -
  have "\<exists>sender time command witness.
          reversal_admitted k sender time command witness \<and>
          k' = reversal_success_state k command witness"
    by (intro exI conjI) (rule assms)+
  then show ?thesis by (simp add: kernel_projection_def)
qed

lemma kernel_projection_supply:
  assumes "holding_admitted endpoint answers k sender time command"
      and "k' = holding_success_state k command witness"
  shows "kernel_projection endpoint k k'"
proof -
  have "\<exists>answers sender time command witness.
          holding_admitted endpoint answers k sender time command \<and>
          k' = holding_success_state k command witness"
    by (intro exI conjI) (rule assms)+
  then show ?thesis by (simp add: kernel_projection_def)
qed

lemma kernel_projection_transfer:
  assumes "ordinary_transfer_allowed k src dst amount"
      and "k' = ordinary_transfer_state k src dst amount"
  shows "kernel_projection endpoint k k'"
proof -
  have "\<exists>src dst amount.
          ordinary_transfer_allowed k src dst amount \<and> k' = ordinary_transfer_state k src dst amount"
    by (intro exI conjI) (rule assms)+
  then show ?thesis by (simp add: kernel_projection_def)
qed

lemma kernel_projection_rebind:
  assumes "k' = unit_rebound_kernel k kind binding"
  shows "kernel_projection endpoint k k'"
proof -
  have "\<exists>kind binding. k' = unit_rebound_kernel k kind binding"
    by (intro exI) (rule assms)
  then show ?thesis by (simp add: kernel_projection_def)
qed

lemma kernel_projection_authority:
  assumes "k' = rotate_authority k ref account active"
  shows "kernel_projection endpoint k k'"
proof -
  have "\<exists>ref account active. k' = rotate_authority k ref account active"
    by (intro exI) (rule assms)
  then show ?thesis by (simp add: kernel_projection_def)
qed

lemma kernel_projection_issuer_authority:
  assumes "k' = rotate_issuer_authority k ref account active"
  shows "kernel_projection endpoint k k'"
proof -
  have "\<exists>ref account active. k' = rotate_issuer_authority k ref account active"
    by (intro exI) (rule assms)
  then show ?thesis by (simp add: kernel_projection_def)
qed

lemma kernel_projection_recall:
  assumes "k' = issue_effect k account amount"
  shows "kernel_projection endpoint k k'"
proof -
  have "\<exists>account amount. k' = issue_effect k account amount"
    by (intro exI) (rule assms)
  then show ?thesis by (simp add: kernel_projection_def)
qed

lemma bound_hash_after_balance_view:
  "bound_hash (st\<lparr>physical_balances := balances, compositional_total_supply := supply\<rparr>) kind =
     bound_hash st kind"
  by (simp add: bound_hash_def)

lemma unit_rebound_kernel_balance_frame:
  "unit_rebound_kernel (st\<lparr>physical_balances := balances, compositional_total_supply := supply\<rparr>)
       kind candidate =
     (unit_rebound_kernel st kind candidate)
       \<lparr>physical_balances := balances, compositional_total_supply := supply\<rparr>"
  by (simp add: unit_rebound_kernel_def bind_with_judgment_def next_unit_binding_def
      bound_hash_after_balance_view cong: if_cong)

lemma unit_view_kernel_update:
  assumes "sx_balance s' = sx_balance s" and "sx_native_supply s' = sx_native_supply s"
  shows "unit_view (ad\<lparr>ad_kernel := unit_rebound_kernel (ad_kernel ad) kind binding\<rparr>) s' =
           unit_rebound_kernel (unit_view ad s) kind binding"
    and "unit_view (ad\<lparr>ad_kernel := rotate_authority (ad_kernel ad) ref account active\<rparr>) s' =
           rotate_authority (unit_view ad s) ref account active"
    and "unit_view (ad\<lparr>ad_kernel := rotate_issuer_authority (ad_kernel ad) ref account active\<rparr>) s' =
           rotate_issuer_authority (unit_view ad s) ref account active"
  using assms
  by (simp_all add: unit_view_def unit_rebound_kernel_balance_frame rotate_authority_def
      rotate_issuer_authority_def)

lemma unit_view_same:
  assumes "sx_balance s' = sx_balance s" and "sx_native_supply s' = sx_native_supply s"
  shows "unit_view ad s' = unit_view ad s"
  using assms by (simp add: unit_view_def)

lemma governance_keeps_custody_confined:
  "custody_confined self (unit_rebound_kernel st kind binding) = custody_confined self st"
  "custody_confined self (rotate_authority st ref account active) = custody_confined self st"
  "custody_confined self (rotate_issuer_authority st ref account active) = custody_confined self st"
  by (simp_all add: custody_confined_def unit_rebound_kernel_def bind_with_judgment_def next_unit_binding_def rotate_authority_def
      rotate_issuer_authority_def)

lemma adapter_forward_narrowing:
  assumes "adapter_forward U env sender time command witness (ad, s) = Some (ad', s')"
  shows "forward_action command = Legal_Seize \<longrightarrow> forward_custodian command = unit_adapter U"
  using assms by (auto simp: adapter_forward_def Let_def split: if_splits)

lemma gate_step_effect:
  assumes OK: "unit_gate U caller call (ad, s) = Some (ad', s')"
  shows "sx_balance s' = sx_balance s \<and> sx_native_supply s' = sx_native_supply s \<and>
         sx_token s' = sx_token s \<and> ad_recorded ad' = ad_recorded ad \<and>
         ad_custody_identity ad' = ad_custody_identity ad \<and> ad_applied ad' = ad_applied ad \<and>
         sx_frozen s' = sx_frozen s \<and> sx_address_frozen s' = sx_address_frozen s \<and>
         (ad_kernel ad' = ad_kernel ad \<or>
          (\<exists>kind binding. ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) kind binding))"
proof (cases call)
  case (Gate_Register wallet identity)
  then show ?thesis using OK by (auto simp: unit_gate_def U8_register split: if_splits)
next
  case (Gate_Delete wallet)
  then show ?thesis using OK by (auto simp: unit_gate_def U8_delete_registration split: if_splits)
next
  case (Gate_Module module bound binding)
  obtain s1 where S1: "trex_set_module (unit_governor U) module bound s = Some s1"
    using OK Gate_Module by (auto simp: unit_gate_def split: if_splits option.splits)
  have RESULT: "(ad', s') =
      (ad\<lparr>ad_kernel := unit_rebound_kernel (ad_kernel ad) TRUST_POLICY binding\<rparr>, s1)"
    using OK Gate_Module S1 by (auto simp: unit_gate_def split: if_splits)
  have K: "ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) TRUST_POLICY binding"
    using RESULT by simp
  have EX: "\<exists>kind binding. ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) kind binding"
    by (rule exI[of _ TRUST_POLICY], rule exI[of _ binding], rule K)
  have SUITE: "sx_balance s1 = sx_balance s \<and> sx_native_supply s1 = sx_native_supply s \<and>
               sx_token s1 = sx_token s \<and> sx_frozen s1 = sx_frozen s \<and>
               sx_address_frozen s1 = sx_address_frozen s"
    using S1 by (auto simp: U7_set_module)
  show ?thesis using RESULT SUITE EX by simp
next
  case (Gate_Rule_Values claims disabled binding)
  obtain s1 where S1: "trex_set_rule_values (unit_governor U) claims disabled s = Some s1"
    using OK Gate_Rule_Values by (auto simp: unit_gate_def split: if_splits option.splits)
  have RESULT: "(ad', s') =
      (ad\<lparr>ad_kernel := unit_rebound_kernel (ad_kernel ad) TRUST_IDENTITY binding\<rparr>, s1)"
    using OK Gate_Rule_Values S1 by (auto simp: unit_gate_def split: if_splits)
  have K: "ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) TRUST_IDENTITY binding"
    using RESULT by simp
  have EX: "\<exists>kind binding. ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) kind binding"
    by (rule exI[of _ TRUST_IDENTITY], rule exI[of _ binding], rule K)
  have SUITE: "sx_balance s1 = sx_balance s \<and> sx_native_supply s1 = sx_native_supply s \<and>
               sx_token s1 = sx_token s \<and> sx_frozen s1 = sx_frozen s \<and>
               sx_address_frozen s1 = sx_address_frozen s"
    using S1 by (auto simp: U8_rule_values)
  show ?thesis using RESULT SUITE EX by simp
next
  case (Gate_Add_Claim valid)
  then show ?thesis using OK by (auto simp: unit_gate_def Let_def split: if_splits)
qed

theorem unit_step_projects_to_the_kernel:
  assumes GUARDED: "unit_guarded U (ad, s)"
      and STEP: "unit_step U call (ad, s) = Some (ad', s')"
  shows "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')"
    and "ad_recorded ad' = None"
    and "custody_confined (unit_adapter U) (ad_kernel ad')"
    and "sx_token s' = sx_token s"
proof -
  let ?self = "unit_adapter U"
  have RULE: "unit_rule_module U \<in> sx_modules s" and TRACKER: "unit_tracker_module U \<in> sx_modules s"
    and BOUNDARY: "ad_recorded ad = None" and CONF: "custody_confined ?self (ad_kernel ad)"
    using GUARDED by (simp_all add: unit_guarded_def)
  have CONFV: "custody_confined ?self (unit_view ad s)" using CONF by (simp add: view_custody_confined)
  note FAILS = unrecorded_privileged_calls_fail[OF TRACKER BOUNDARY]
  have ALL: "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s') \<and> ad_recorded ad' = None \<and>
             custody_confined ?self (ad_kernel ad') \<and> sx_token s' = sx_token s"
  proof (cases call)
    case (Unit_Forward env sender time command witness)
    have OK: "adapter_forward U env sender time command witness (ad, s) = Some (ad', s')"
      using STEP Unit_Forward by (simp add: unit_step_def)
    note R = adapter_forward_refines_kernel[OF OK]
    have C: "custody_confined ?self (unit_view ad' s')"
      unfolding R(2) by (rule forward_keeps_custody_confined[OF CONFV adapter_forward_narrowing[OF OK]])
    have "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')"
      by (rule kernel_projection_forward[OF R(1) R(2)])
    then show ?thesis using R(3,5) C by (simp add: view_custody_confined same_administration_def)
  next
    case (Unit_Reversal env sender time command witness)
    have OK: "adapter_reversal U env sender time command witness (ad, s) = Some (ad', s')"
      using STEP Unit_Reversal by (simp add: unit_step_def)
    note R = adapter_reversal_refines_kernel[OF OK CONF]
    have C: "custody_confined ?self (unit_view ad' s')"
      unfolding R(2) by (rule reversal_keeps_custody_confined[OF CONFV])
    have "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')"
      by (rule kernel_projection_reversal[OF R(1) R(2)])
    then show ?thesis using R(3,5) C by (simp add: view_custody_confined same_administration_def)
  next
    case (Unit_Holding env sender time command witness)
    have OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
      using STEP Unit_Holding by (simp add: unit_step_def)
    note R = adapter_supply_refines_kernel[OF OK]
    have C: "custody_confined ?self (unit_view ad' s')"
      unfolding R(2) by (rule supply_keeps_custody_confined[OF CONFV])
    have "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')"
      by (rule kernel_projection_supply[OF R(1) R(2)])
    then show ?thesis using R(3,5) C by (simp add: view_custody_confined same_administration_def)
  next
    case (Unit_Resync account)
    have OK: "adapter_resync U account (ad, s) = Some (ad', s')"
      using STEP Unit_Resync by (simp add: unit_step_def)
    note R = adapter_resync_effect[OF OK]
    show ?thesis
      using R(1,2,3,8) BOUNDARY CONF by (simp add: kernel_projection_def same_administration_def)
  next
    case (Unit_Gate caller gate)
    have OK: "unit_gate U caller gate (ad, s) = Some (ad', s')"
      using STEP Unit_Gate by (simp add: unit_step_def)
    note G = gate_step_effect[OF OK]
    have BAL: "sx_balance s' = sx_balance s" "sx_native_supply s' = sx_native_supply s"
      using G by simp_all
    from G have "ad_kernel ad' = ad_kernel ad \<or>
        (\<exists>kind binding. ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) kind binding)"
      by blast
    then show ?thesis
    proof
      assume SAME: "ad_kernel ad' = ad_kernel ad"
      have "unit_view ad' s' = unit_view ad s" using SAME BAL by (simp add: unit_view_def)
      then show ?thesis using G SAME BOUNDARY CONF by (simp add: kernel_projection_def)
    next
      assume "\<exists>kind binding. ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) kind binding"
      then obtain kind binding root where
          K: "ad_kernel ad' = unit_rebound_kernel (ad_kernel ad) kind binding" by blast
      have "unit_view ad' s' = unit_rebound_kernel (unit_view ad s) kind binding"
        using K BAL by (simp add: unit_view_def unit_rebound_kernel_balance_frame)
      then have "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')"
        by (rule kernel_projection_rebind)
      then show ?thesis using G K BOUNDARY CONF by (simp add: governance_keeps_custody_confined)
    qed
  next
    case (Unit_Direct caller direct)
    have OK: "unit_direct U caller direct (ad, s) = Some (ad', s')"
      using STEP Unit_Direct by (simp add: unit_step_def)
    show ?thesis
    proof (cases direct)
      case (Direct_Authority ref account active)
      have P: "ad' = ad\<lparr>ad_kernel := rotate_authority (ad_kernel ad) ref account active\<rparr>" "s' = s"
        using OK Direct_Authority by (auto simp: unit_direct_def split: if_splits)
      have "unit_view ad' s' = rotate_authority (unit_view ad s) ref account active"
        using P by (simp add: unit_view_def rotate_authority_def)
      then have "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')"
        by (rule kernel_projection_authority)
      then show ?thesis using P BOUNDARY CONF by (simp add: governance_keeps_custody_confined)
    next
      case (Direct_Issuer_Authority ref account active)
      have P: "ad' = ad\<lparr>ad_kernel := rotate_issuer_authority (ad_kernel ad) ref account active\<rparr>"
          "s' = s"
        using OK Direct_Issuer_Authority by (auto simp: unit_direct_def split: if_splits)
      have "unit_view ad' s' = rotate_issuer_authority (unit_view ad s) ref account active"
        using P by (simp add: unit_view_def rotate_issuer_authority_def)
      then have "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')"
        by (rule kernel_projection_issuer_authority)
      then show ?thesis using P BOUNDARY CONF by (simp add: governance_keeps_custody_confined)
    qed
  next
    case (Unit_Transfer env src dst amount)
    have OK: "trex_transfer (unit_hooks U env) src dst amount s ad = Some (s', ad')"
      using STEP Unit_Transfer by (auto simp: unit_step_def)
    note T = ordinary_transfer_through_the_rule_module[OF RULE OK]
    have P: "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')"
    proof (cases "0 < amount")
      case True
      show ?thesis by (rule kernel_projection_transfer[OF T(2)[OF True] T(3)])
    next
      case False
      then have "unit_view ad' s' = unit_view ad s"
        using T(4,5) by (simp add: unit_view_def zero_transfer_changes_no_balance)
      then show ?thesis by (simp add: kernel_projection_def)
    qed
    show ?thesis using P T(4,5) BOUNDARY CONF by simp
  next
    case (Unit_Mint env caller dst amount)
    then show ?thesis using STEP FAILS(1) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Burn env caller src amount)
    then show ?thesis using STEP FAILS(2) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Forced env caller src dst amount)
    then show ?thesis using STEP FAILS(3) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Recovery env caller lost new holder)
    then show ?thesis using STEP FAILS(4) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Delegate env caller holder amount)
    then show ?thesis using STEP FAILS(6) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Settle env dst amount)
    then show ?thesis using STEP FAILS(5) by (simp add: unit_step_def)
  next
    case (Unit_Suite caller suite)
    have OK: "suite_step caller suite s = Some s'" and SAME: "ad' = ad"
      using STEP Unit_Suite by (auto simp: unit_step_def split: if_splits)
    note B = suite_step_balances[OF OK]
    have P: "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')"
    proof -
      from B have "(sx_balance s' = sx_balance s \<and> sx_native_supply s' = sx_native_supply s) \<or>
          (\<exists>dst amount. suite = Suite_Recall dst amount \<and>
             sx_balance s' = (sx_balance s)(dst := sx_balance s dst + amount) \<and>
             sx_native_supply s' = sx_native_supply s + amount)" by blast
      then show ?thesis
      proof
        assume "sx_balance s' = sx_balance s \<and> sx_native_supply s' = sx_native_supply s"
        then have "unit_view ad' s' = unit_view ad s" using SAME by (simp add: unit_view_def)
        then show ?thesis by (simp add: kernel_projection_def)
      next
        assume "\<exists>dst amount. suite = Suite_Recall dst amount \<and>
             sx_balance s' = (sx_balance s)(dst := sx_balance s dst + amount) \<and>
             sx_native_supply s' = sx_native_supply s + amount"
        then obtain dst amount where
            R: "sx_balance s' = (sx_balance s)(dst := sx_balance s dst + amount)"
               "sx_native_supply s' = sx_native_supply s + amount" by blast
        have "unit_view ad' s' = issue_effect (unit_view ad s) dst amount"
          using R SAME by (simp add: unit_view_def issue_effect_def)
        then show ?thesis by (rule kernel_projection_recall)
      qed
    qed
    show ?thesis using P SAME B BOUNDARY CONF by simp
  qed
  show "kernel_projection (unit_adapter U) (unit_view ad s) (unit_view ad' s')" using ALL by blast
  show "ad_recorded ad' = None" using ALL by blast
  show "custody_confined ?self (ad_kernel ad')" using ALL by blast
  show "sx_token s' = sx_token s" using ALL by blast
qed

end
