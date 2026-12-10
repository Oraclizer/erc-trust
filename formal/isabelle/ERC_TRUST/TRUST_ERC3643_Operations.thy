(*
  The commands, holding operations and resynchronisation of an ERC-3643
  adapter, and their refinement of the kernel transitions (row 2 of the
  profile draft's theorem table).

  A successful adapter operation is a kernel-admitted operation on the view;
  the view after it is the kernel's success state, so the upstream call
  changed the balances and the supply exactly as the kernel effect says; no
  recorded movement is left; and every account the operation acted on carries
  an upstream frozen amount equal to its frozen target saturated at its
  balance and an address freeze equal to its restriction flag.
*)

theory TRUST_ERC3643_Operations
  imports TRUST_ERC3643_Adapter
begin

section \<open>Kernel effects on the balances\<close>

lemma forward_success_balances:
  "physical_balances (forward_success_state st command witness) =
     (if forward_moves (forward_action command)
      then move_balance (physical_balances st) (forward_source command) (forward_target command)
             (forward_amount command)
      else physical_balances st)"
  by (cases "forward_action command")
     (simp_all add: forward_success_state_def base_forward_success_def forward_moves_def
        forward_target_def Let_def)

lemma reversal_success_balances:
  assumes "reversal_original st command = Some original"
  shows "physical_balances (reversal_success_state st command witness) =
     (case reversal_kind command of
        TRUST_RELEASE \<Rightarrow>
          (case custody_records st (abstract_case original) of
             None \<Rightarrow> physical_balances st
           | Some custody \<Rightarrow>
               move_balance (physical_balances st) (custody_custodian custody)
                 (release_effective_destination command custody) (custody_amount custody))
      | _ \<Rightarrow> physical_balances st)"
  using assms
  by (cases "reversal_kind command")
     (auto simp: reversal_success_state_def Let_def split: option.splits)

section \<open>The administration of the suite is outside every adapter operation\<close>

definition same_administration :: "trex_suite \<Rightarrow> trex_suite \<Rightarrow> bool" where
  "same_administration s s' \<longleftrightarrow>
     sx_token s' = sx_token s \<and> sx_bridged s' = sx_bridged s \<and>
     sx_compliance s' = sx_compliance s \<and> sx_registry s' = sx_registry s \<and>
     sx_route_open s' = sx_route_open s \<and> sx_stored_identity s' = sx_stored_identity s \<and>
     sx_factory_links s' = sx_factory_links s \<and> sx_factory_identity s' = sx_factory_identity s \<and>
     sx_factory_revoked s' = sx_factory_revoked s \<and> sx_claims_ok s' = sx_claims_ok s \<and>
     sx_checks_disabled s' = sx_checks_disabled s \<and> sx_modules s' = sx_modules s \<and>
     sx_members s' = sx_members s \<and> sx_role_admin s' = sx_role_admin s \<and>
     sx_beacon_owner s' = sx_beacon_owner s \<and> sx_beacon_code s' = sx_beacon_code s \<and>
     sx_proxy_code s' = sx_proxy_code s"

lemma same_administration_refl: "same_administration s s"
  by (simp add: same_administration_def)

lemma same_administration_trans:
  assumes "same_administration s s1" and "same_administration s1 s2"
  shows "same_administration s s2"
  using assms by (simp add: same_administration_def)

lemma mirrored_all_same_administration:
  "same_administration s (mirrored_all st accounts s) \<and>
   sx_paused (mirrored_all st accounts s) = sx_paused s \<and>
   sx_revoked (mirrored_all st accounts s) = sx_revoked s \<and>
   sx_balance (mirrored_all st accounts s) = sx_balance s \<and>
   sx_native_supply (mirrored_all st accounts s) = sx_native_supply s"
  using mirrored_all_frame[of st accounts s] by (simp add: same_administration_def)

section \<open>Writing the kernel state and the mirrors\<close>

definition adapter_settle ::
  "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_address list \<Rightarrow> adapter_state \<Rightarrow>
   trex_suite \<Rightarrow> (adapter_state \<times> trex_suite) option"
where
  "adapter_settle self k touched ad s =
     (case adapter_mirror_all self k touched s of
        None \<Rightarrow> None
      | Some s2 \<Rightarrow>
          Some (ad\<lparr>ad_kernel := k,
                   ad_applied :=
                     (\<lambda>account. if account \<in> set touched then sx_frozen s2 account
                                else ad_applied ad account)\<rparr>, s2))"

lemma adapter_settle_result:
  assumes "adapter_settle self k touched ad s = Some (ad', s')"
  shows "s' = mirrored_all k touched s"
    and "ad' = ad\<lparr>ad_kernel := k,
                   ad_applied :=
                     (\<lambda>account. if account \<in> set touched then sx_frozen s' account
                                else ad_applied ad account)\<rparr>"
proof -
  obtain s2 where W: "adapter_mirror_all self k touched s = Some s2"
    using assms by (auto simp: adapter_settle_def split: option.splits)
  have S2: "s2 = mirrored_all k touched s" by (rule adapter_mirror_all_result[OF W])
  show "s' = mirrored_all k touched s" using assms W S2 by (simp add: adapter_settle_def)
  show "ad' = ad\<lparr>ad_kernel := k,
                   ad_applied :=
                     (\<lambda>account. if account \<in> set touched then sx_frozen s' account
                                else ad_applied ad account)\<rparr>"
    using assms W by (auto simp: adapter_settle_def)
qed

lemma adapter_settle_facts:
  assumes OK: "adapter_settle self k touched ad s = Some (ad', s')"
  shows "ad_kernel ad' = k" and "ad_recorded ad' = ad_recorded ad"
    and "ad_custody_identity ad' = ad_custody_identity ad"
    and "sx_balance s' = sx_balance s" and "sx_native_supply s' = sx_native_supply s"
    and "same_administration s s'" and "sx_paused s' = sx_paused s" and "sx_revoked s' = sx_revoked s"
    and "\<forall>account\<in>set touched.
           sx_frozen s' account = min (frozen_targets k account) (sx_balance s' account) \<and>
           sx_address_frozen s' account = restriction_flags k account \<and>
           adapter_owned ad' s' account"
    and "\<forall>account. account \<notin> set touched \<longrightarrow>
           sx_frozen s' account = sx_frozen s account \<and>
           sx_address_frozen s' account = sx_address_frozen s account \<and>
           ad_applied ad' account = ad_applied ad account"
proof -
  note R = adapter_settle_result[OF OK]
  note F = mirrored_all_same_administration[of s k touched]
  show "ad_kernel ad' = k" and "ad_recorded ad' = ad_recorded ad"
    and "ad_custody_identity ad' = ad_custody_identity ad"
    using R(2) by simp_all
  show BAL: "sx_balance s' = sx_balance s" using R(1) F by simp
  show "sx_native_supply s' = sx_native_supply s" using R(1) F by simp
  show "same_administration s s'" using R(1) F by simp
  show "sx_paused s' = sx_paused s" using R(1) F by simp
  show "sx_revoked s' = sx_revoked s" using R(1) F by simp
  show "\<forall>account\<in>set touched.
           sx_frozen s' account = min (frozen_targets k account) (sx_balance s' account) \<and>
           sx_address_frozen s' account = restriction_flags k account \<and>
           adapter_owned ad' s' account"
  proof
    fix account assume IN: "account \<in> set touched"
    note I = mirrored_all_inside[OF IN, of k s]
    have A: "ad_applied ad' account = sx_frozen s' account" using R(2) IN by simp
    have K: "ad_kernel ad' = k" using R(2) by simp
    show "sx_frozen s' account = min (frozen_targets k account) (sx_balance s' account) \<and>
          sx_address_frozen s' account = restriction_flags k account \<and>
          adapter_owned ad' s' account"
      using I R(1) BAL A K by (simp add: adapter_owned_def)
  qed
  show "\<forall>account. account \<notin> set touched \<longrightarrow>
           sx_frozen s' account = sx_frozen s account \<and>
           sx_address_frozen s' account = sx_address_frozen s account \<and>
           ad_applied ad' account = ad_applied ad account"
  proof (intro allI impI)
    fix account assume OUT: "account \<notin> set touched"
    note O = mirrored_all_outside[OF OUT, of k s]
    have "ad_applied ad' account = ad_applied ad account" using R(2) OUT by simp
    then show "sx_frozen s' account = sx_frozen s account \<and>
          sx_address_frozen s' account = sx_address_frozen s account \<and>
          ad_applied ad' account = ad_applied ad account"
      using O R(1) by simp
  qed
qed

section \<open>Typed commands\<close>

definition forward_touched :: "trust_forward_command \<Rightarrow> trust_address list" where
  "forward_touched command =
     (if forward_moves (forward_action command)
      then [forward_source command, forward_target command]
      else [forward_subject command])"

lemma forward_keeps_regulation_outside_touched:
  assumes "account \<notin> set (forward_touched command)"
  shows "frozen_targets (forward_success_state st command witness) account = frozen_targets st account \<and>
         restriction_flags (forward_success_state st command witness) account = restriction_flags st account"
  using assms
  by (cases "forward_action command")
     (simp_all add: forward_touched_def forward_moves_def forward_success_state_def base_forward_success_def Let_def)

definition forward_movement :: "trust_forward_command \<Rightarrow> trex_movement" where
  "forward_movement command =
     \<lparr>move_source = forward_source command, move_destination = forward_target command,
      move_amount = forward_amount command, move_kind = Move_Forced\<rparr>"

text \<open>An action: the live conditions, the kernel's checks on the view, the profile's
  narrowing of SEIZE, the registry's judgment, the pause read, the ownership check, then the
  recorded upstream call, and the kernel state with the mirrors of the accounts acted on.
  A SEIZE records the identity the registry returns for the subject.\<close>

definition adapter_forward ::
  "erc3643_unit \<Rightarrow> issuer_modules \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_forward_command \<Rightarrow>
   trust_success_witness \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> (adapter_state \<times> trex_suite) option"
where
  "adapter_forward U env sender time command witness state =
     (case state of (ad, s) \<Rightarrow>
        (let self = unit_adapter U;
             view = unit_view ad s;
             action = forward_action command;
             touched = forward_touched command
         in if \<not> unit_live U s \<or> \<not> forward_admitted view sender time command witness \<or>
               (action = Legal_Seize \<and> forward_custodian command \<noteq> self) \<or>
               \<not> adapter_forward_judgment U ad s command \<or>
               (forward_moves action \<and> sx_paused s) \<or>
               \<not> list_all (adapter_owned ad s) touched \<or> ad_recorded ad \<noteq> None
            then None
            else (case (if forward_moves action
                        then adapter_move U env (forward_movement command) 0 ad s
                        else Some (s, ad)) of
                    None \<Rightarrow> None
                  | Some (s1, ad1) \<Rightarrow>
                      adapter_settle self (forward_success_state view command witness) touched
                        (ad1\<lparr>ad_custody_identity :=
                               (if action = Legal_Seize
                                then (ad_custody_identity ad1)
                                       (forward_case command :=
                                          trex_identity_of s (forward_subject command))
                                else ad_custody_identity ad1)\<rparr>) s1)))"

theorem adapter_forward_refines_kernel:
  assumes OK: "adapter_forward U env sender time command witness (ad, s) = Some (ad', s')"
  shows "forward_admitted (unit_view ad s) sender time command witness"
    and "unit_view ad' s' = forward_success_state (unit_view ad s) command witness"
    and "ad_recorded ad' = None"
    and "\<forall>account\<in>set (forward_touched command).
           sx_frozen s' account = min (frozen_targets (ad_kernel ad') account) (sx_balance s' account) \<and>
           sx_address_frozen s' account = restriction_flags (ad_kernel ad') account \<and>
           adapter_owned ad' s' account"
    and "same_administration s s' \<and> sx_paused s' = sx_paused s \<and> sx_revoked s' = sx_revoked s"
    and "\<forall>account. account \<notin> set (forward_touched command) \<longrightarrow>
           sx_balance s' account = sx_balance s account \<and>
           sx_frozen s' account = sx_frozen s account \<and>
           sx_address_frozen s' account = sx_address_frozen s account \<and>
           ad_applied ad' account = ad_applied ad account"
proof -
  let ?self = "unit_adapter U"
  let ?view = "unit_view ad s"
  let ?k = "forward_success_state ?view command witness"
  let ?touched = "forward_touched command"
  let ?m = "forward_movement command"
  have GUARD: "forward_admitted ?view sender time command witness" "ad_recorded ad = None"
    using OK by (auto simp: adapter_forward_def Let_def split: if_splits)
  obtain s1 ad1 where MOVE:
      "(if forward_moves (forward_action command) then adapter_move U env ?m 0 ad s
        else Some (s, ad)) = Some (s1, ad1)"
    and SETTLE: "adapter_settle ?self ?k ?touched
        (ad1\<lparr>ad_custody_identity :=
               (if forward_action command = Legal_Seize
                then (ad_custody_identity ad1)
                       (forward_case command := trex_identity_of s (forward_subject command))
                else ad_custody_identity ad1)\<rparr>) s1 = Some (ad', s')"
    using OK by (auto simp: adapter_forward_def Let_def split: if_splits option.splits)
  have KIND: "move_kind ?m = Move_Forced" by (simp add: forward_movement_def)
  have FACTS: "sx_balance s1 =
                 (if forward_moves (forward_action command)
                  then move_balance (sx_balance s) (forward_source command) (forward_target command)
                         (forward_amount command)
                  else sx_balance s) \<and>
               sx_native_supply s1 = sx_native_supply s \<and> ad_recorded ad1 = None \<and>
               same_administration s s1 \<and> sx_paused s1 = sx_paused s \<and> sx_revoked s1 = sx_revoked s \<and>
               (\<forall>account. account \<notin> set ?touched \<longrightarrow>
                  sx_balance s1 account = sx_balance s account \<and>
                  sx_frozen s1 account = sx_frozen s account \<and>
                  sx_address_frozen s1 account = sx_address_frozen s account) \<and>
               ad_applied ad1 = ad_applied ad"
  proof (cases "forward_moves (forward_action command)")
    case True
    have M: "adapter_move U env ?m 0 ad s = Some (s1, ad1)" using MOVE True by simp
    note F = adapter_forced_move[OF M KIND]
    have TOUCHED: "set ?touched = {forward_source command, forward_target command}"
      using True by (simp add: forward_touched_def)
    have SRC: "move_source ?m = forward_source command" "move_destination ?m = forward_target command"
        "move_amount ?m = forward_amount command"
      by (simp_all add: forward_movement_def)
    have S1: "s1 = s\<lparr>sx_balance := move_balance (sx_balance s) (forward_source command)
                                       (forward_target command) (forward_amount command),
                       sx_frozen := (sx_frozen s)
                         (forward_source command :=
                            min (sx_frozen s (forward_source command))
                                (sx_balance s (forward_source command) - forward_amount command))\<rparr>"
      using F(2) SRC by simp
    have OUT: "\<forall>account. account \<notin> set ?touched \<longrightarrow>
                  sx_balance s1 account = sx_balance s account \<and>
                  sx_frozen s1 account = sx_frozen s account \<and>
                  sx_address_frozen s1 account = sx_address_frozen s account"
      unfolding TOUCHED S1 by (simp add: move_balance_def)
    have ADMIN: "same_administration s s1 \<and> sx_paused s1 = sx_paused s \<and> sx_revoked s1 = sx_revoked s \<and>
                 sx_native_supply s1 = sx_native_supply s"
      unfolding S1 by (simp add: same_administration_def)
    have BAL: "sx_balance s1 = move_balance (sx_balance s) (forward_source command)
                                 (forward_target command) (forward_amount command)"
      unfolding S1 by simp
    show ?thesis using BAL ADMIN OUT F(1) True by simp
  next
    case False
    have "s1 = s \<and> ad1 = ad" using MOVE False by simp
    then show ?thesis using False GUARD(2) by (simp add: same_administration_refl)
  qed
  have S1: "sx_balance s1 =
              (if forward_moves (forward_action command)
               then move_balance (sx_balance s) (forward_source command) (forward_target command)
                      (forward_amount command)
               else sx_balance s)"
    and SUP1: "sx_native_supply s1 = sx_native_supply s"
    and REC1: "ad_recorded ad1 = None"
    and ADM1: "same_administration s s1 \<and> sx_paused s1 = sx_paused s \<and> sx_revoked s1 = sx_revoked s"
    and OUT1: "\<forall>account. account \<notin> set ?touched \<longrightarrow>
                 sx_balance s1 account = sx_balance s account \<and>
                 sx_frozen s1 account = sx_frozen s account \<and>
                 sx_address_frozen s1 account = sx_address_frozen s account"
    and APP1: "ad_applied ad1 = ad_applied ad"
    using FACTS by blast+
  note T = adapter_settle_facts[OF SETTLE]
  have KBAL: "physical_balances ?k = sx_balance s1"
    using S1 by (simp add: forward_success_balances unit_view_fields)
  have KSUP: "compositional_total_supply ?k = sx_native_supply s1"
    using SUP1 by (simp add: forward_success_preserves_total_supply unit_view_fields)
  show "forward_admitted ?view sender time command witness" by (rule GUARD(1))
  show "unit_view ad' s' = ?k"
    by (rule unit_view_of_kernel_state[OF T(1)]) (use T(4,5) KBAL KSUP in simp_all)
  show "ad_recorded ad' = None" using T(2) REC1 by simp
  show "\<forall>account\<in>set ?touched.
           sx_frozen s' account = min (frozen_targets (ad_kernel ad') account) (sx_balance s' account) \<and>
           sx_address_frozen s' account = restriction_flags (ad_kernel ad') account \<and>
           adapter_owned ad' s' account"
    using T(9) T(1) by simp
  show "same_administration s s' \<and> sx_paused s' = sx_paused s \<and> sx_revoked s' = sx_revoked s"
    using ADM1 T(6,7,8) same_administration_trans by auto
  show "\<forall>account. account \<notin> set ?touched \<longrightarrow>
           sx_balance s' account = sx_balance s account \<and>
           sx_frozen s' account = sx_frozen s account \<and>
           sx_address_frozen s' account = sx_address_frozen s account \<and>
           ad_applied ad' account = ad_applied ad account"
    using OUT1 T(4,10) APP1 by simp
qed

section \<open>Reversals\<close>

definition custody_confined :: "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> bool" where
  "custody_confined self st \<longleftrightarrow>
     (\<forall>case_id custody. custody_records st case_id = Some custody \<and> custody_active custody \<longrightarrow>
        custody_custodian custody = self)"

definition reversal_touched ::
  "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_reversal_command \<Rightarrow> trust_address list"
where
  "reversal_touched self st command =
     (case reversal_original st command of
        None \<Rightarrow> []
      | Some original \<Rightarrow>
          (case reversal_kind command of
             TRUST_RELEASE \<Rightarrow>
               (case custody_records st (abstract_case original) of
                  None \<Rightarrow> []
                | Some custody \<Rightarrow> [self, release_effective_destination command custody])
           | _ \<Rightarrow> [abstract_subject original]))"

lemma reversal_keeps_regulation_outside_touched:
  assumes "account \<notin> set (reversal_touched self st command)"
  shows "frozen_targets (reversal_success_state st command witness) account = frozen_targets st account \<and>
         restriction_flags (reversal_success_state st command witness) account = restriction_flags st account"
  using assms
  by (cases "reversal_kind command")
     (auto simp: reversal_touched_def reversal_success_state_def Let_def split: option.splits)

definition reversal_movement ::
  "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_reversal_command \<Rightarrow> trex_movement option"
where
  "reversal_movement self st command =
     (case reversal_original st command of
        None \<Rightarrow> None
      | Some original \<Rightarrow>
          (case custody_records st (abstract_case original) of
             None \<Rightarrow> None
           | Some custody \<Rightarrow>
               Some \<lparr>move_source = self,
                     move_destination = release_effective_destination command custody,
                     move_amount = custody_amount custody, move_kind = Move_Forced\<rparr>))"

definition adapter_reversal ::
  "erc3643_unit \<Rightarrow> issuer_modules \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_reversal_command \<Rightarrow>
   trust_reversal_witness \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> (adapter_state \<times> trex_suite) option"
where
  "adapter_reversal U env sender time command witness state =
     (case state of (ad, s) \<Rightarrow>
        (let self = unit_adapter U;
             view = unit_view ad s;
             release = (reversal_kind command = TRUST_RELEASE);
             touched = reversal_touched self view command
         in if \<not> unit_live U s \<or> \<not> reversal_admitted view sender time command witness \<or>
               \<not> adapter_reversal_judgment U ad s command \<or> (release \<and> sx_paused s) \<or>
               \<not> list_all (adapter_owned ad s) touched \<or> ad_recorded ad \<noteq> None
            then None
            else (case (if release
                        then (case reversal_movement self view command of
                                None \<Rightarrow> None
                              | Some m \<Rightarrow> adapter_move U env m 0 ad s)
                        else Some (s, ad)) of
                    None \<Rightarrow> None
                  | Some (s1, ad1) \<Rightarrow>
                      adapter_settle self (reversal_success_state view command witness) touched
                        ad1 s1)))"

theorem adapter_reversal_refines_kernel:
  assumes OK: "adapter_reversal U env sender time command witness (ad, s) = Some (ad', s')"
      and CONFINED: "custody_confined (unit_adapter U) (ad_kernel ad)"
  shows "reversal_admitted (unit_view ad s) sender time command witness"
    and "unit_view ad' s' = reversal_success_state (unit_view ad s) command witness"
    and "ad_recorded ad' = None"
    and "\<forall>account\<in>set (reversal_touched (unit_adapter U) (unit_view ad s) command).
           sx_frozen s' account = min (frozen_targets (ad_kernel ad') account) (sx_balance s' account) \<and>
           sx_address_frozen s' account = restriction_flags (ad_kernel ad') account \<and>
           adapter_owned ad' s' account"
    and "same_administration s s' \<and> sx_paused s' = sx_paused s \<and> sx_revoked s' = sx_revoked s"
    and "ad_custody_identity ad' = ad_custody_identity ad"
    and "\<forall>account. account \<notin> set (reversal_touched (unit_adapter U) (unit_view ad s) command) \<longrightarrow>
           sx_balance s' account = sx_balance s account \<and>
           sx_frozen s' account = sx_frozen s account \<and>
           sx_address_frozen s' account = sx_address_frozen s account \<and>
           ad_applied ad' account = ad_applied ad account"
proof -
  let ?self = "unit_adapter U"
  let ?view = "unit_view ad s"
  let ?k = "reversal_success_state ?view command witness"
  let ?touched = "reversal_touched ?self ?view command"
  have GUARD: "reversal_admitted ?view sender time command witness" "ad_recorded ad = None"
    using OK by (auto simp: adapter_reversal_def Let_def split: if_splits)
  have ADMISSIBLE: "reversal_admissible ?view command"
    using GUARD(1) by (simp add: reversal_admitted_def)
  obtain original where ORIG: "reversal_original ?view command = Some original"
    and EFFECT: "reversal_current_effect ?view command original"
    using ADMISSIBLE by (auto simp: reversal_admissible_def split: option.splits)
  obtain s1 ad1 where MOVE:
      "(if reversal_kind command = TRUST_RELEASE
        then (case reversal_movement ?self ?view command of
                None \<Rightarrow> None
              | Some m \<Rightarrow> adapter_move U env m 0 ad s)
        else Some (s, ad)) = Some (s1, ad1)"
    and SETTLE: "adapter_settle ?self ?k ?touched ad1 s1 = Some (ad', s')"
    using OK by (auto simp: adapter_reversal_def Let_def split: if_splits option.splits)
  have FACTS: "physical_balances ?k = sx_balance s1 \<and> sx_native_supply s1 = sx_native_supply s \<and>
               ad_recorded ad1 = None \<and> ad_custody_identity ad1 = ad_custody_identity ad \<and>
               same_administration s s1 \<and> sx_paused s1 = sx_paused s \<and> sx_revoked s1 = sx_revoked s \<and>
               (\<forall>account. account \<notin> set ?touched \<longrightarrow>
                  sx_balance s1 account = sx_balance s account \<and>
                  sx_frozen s1 account = sx_frozen s account \<and>
                  sx_address_frozen s1 account = sx_address_frozen s account \<and>
                  ad_applied ad1 account = ad_applied ad account)"
  proof (cases "reversal_kind command = TRUST_RELEASE")
    case True
    obtain custody where CUST: "custody_records ?view (abstract_case original) = Some custody"
        and ACTIVE: "custody_active custody"
      using EFFECT True by (auto simp: reversal_current_effect_def Let_def split: option.splits)
    have SELF: "custody_custodian custody = ?self"
      using CONFINED CUST ACTIVE unfolding custody_confined_def by (simp add: unit_view_fields)
    let ?m = "\<lparr>move_source = ?self,
               move_destination = release_effective_destination command custody,
               move_amount = custody_amount custody, move_kind = Move_Forced\<rparr>"
    have MV: "reversal_movement ?self ?view command = Some ?m"
      using ORIG CUST by (simp add: reversal_movement_def)
    have M: "adapter_move U env ?m 0 ad s = Some (s1, ad1)" using MOVE True MV by simp
    note F = adapter_forced_move[OF M]
    have KBAL: "physical_balances ?k =
                move_balance (sx_balance s) ?self (release_effective_destination command custody)
                  (custody_amount custody)"
      using reversal_success_balances[OF ORIG, of witness] True CUST SELF
      by (simp add: unit_view_fields)
    show ?thesis
      using F(1,2) KBAL True ORIG CUST
      by (auto simp: same_administration_def reversal_touched_def move_balance_def)
  next
    case False
    have SAME: "s1 = s \<and> ad1 = ad" using MOVE False by simp
    have "physical_balances ?k = sx_balance s"
      using reversal_success_balances[OF ORIG, of witness] False
      by (cases "reversal_kind command") (simp_all add: unit_view_fields)
    then show ?thesis using SAME GUARD(2) by (simp add: same_administration_refl)
  qed
  note T = adapter_settle_facts[OF SETTLE]
  have KSUP: "compositional_total_supply ?k = sx_native_supply s1"
    using FACTS by (simp add: reversal_success_preserves_total_supply unit_view_fields)
  show "reversal_admitted ?view sender time command witness" by (rule GUARD(1))
  show "unit_view ad' s' = ?k"
    by (rule unit_view_of_kernel_state[OF T(1)]) (use T(4,5) FACTS KSUP in simp_all)
  show "ad_recorded ad' = None" using T(2) FACTS by simp
  show "\<forall>account\<in>set ?touched.
           sx_frozen s' account = min (frozen_targets (ad_kernel ad') account) (sx_balance s' account) \<and>
           sx_address_frozen s' account = restriction_flags (ad_kernel ad') account \<and>
           adapter_owned ad' s' account"
    using T(9) T(1) by simp
  show "same_administration s s' \<and> sx_paused s' = sx_paused s \<and> sx_revoked s' = sx_revoked s"
    using FACTS T(6,7,8) same_administration_trans by auto
  show "ad_custody_identity ad' = ad_custody_identity ad" using T(3) FACTS by simp
  show "\<forall>account. account \<notin> set ?touched \<longrightarrow>
           sx_balance s' account = sx_balance s account \<and>
           sx_frozen s' account = sx_frozen s account \<and>
           sx_address_frozen s' account = sx_address_frozen s account \<and>
           ad_applied ad' account = ad_applied ad account"
    using FACTS T(4,10) by auto
qed

section \<open>Typed holding operations\<close>

definition supply_touched :: "trust_holding_command \<Rightarrow> trust_address list" where
  "supply_touched command =
     (case holding_operation command of
        TRUST_REKEY \<Rightarrow> [holding_account command, holding_counterparty command]
      | _ \<Rightarrow> [holding_account command])"

lemma supply_touched_is_kernel_support:
  "set (supply_touched command) = holding_support command"
  by (cases "holding_operation command") (simp_all add: supply_touched_def holding_support_def)

definition supply_movement :: "trex_suite \<Rightarrow> trust_holding_command \<Rightarrow> trex_movement" where
  "supply_movement s command =
     (case holding_operation command of
        TRUST_ISSUE \<Rightarrow>
          \<lparr>move_source = 0, move_destination = holding_account command,
           move_amount = holding_amount command, move_kind = Move_Mint\<rparr>
      | TRUST_REDEEM \<Rightarrow>
          \<lparr>move_source = holding_account command, move_destination = 0,
           move_amount = holding_amount command, move_kind = Move_Burn\<rparr>
      | TRUST_REKEY \<Rightarrow>
          \<lparr>move_source = holding_account command, move_destination = holding_counterparty command,
           move_amount = sx_balance s (holding_account command), move_kind = Move_Recovery\<rparr>)"

lemma supply_movement_uses_the_kernel_amount:
  "move_amount (supply_movement s command) = holding_moved_amount (unit_view ad s) command"
  by (cases "holding_operation command")
     (simp_all add: supply_movement_def holding_moved_amount_def unit_view_fields(1))

text \<open>A holding operation: the kernel's checks on the view with the answers of the registry
  and of the compliance contract, the reported supply limit for an ISSUE,
  the pause read of a REKEY, the
  ownership check, and the recorded upstream call (mint, burn, or wallet recovery with the
  identity the registry returns for the replaced wallet).\<close>

definition adapter_supply ::
  "erc3643_unit \<Rightarrow> issuer_modules \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command \<Rightarrow>
   trust_holding_witness \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> (adapter_state \<times> trex_suite) option"
where
  "adapter_supply U env sender time command witness state =
     (case state of (ad, s) \<Rightarrow>
        (let self = unit_adapter U;
             view = unit_view ad s;
             rekey = (holding_operation command = TRUST_REKEY);
             touched = supply_touched command
         in if \<not> unit_live U s \<or>
               \<not> holding_admitted self (adapter_answers U env ad s) view sender time command \<or>
               (holding_operation command = TRUST_ISSUE \<and>
                trex_total_supply s + holding_amount command > uint256_limit) \<or>
               (rekey \<and> sx_paused s) \<or>
               \<not> list_all (adapter_owned ad s) touched \<or> ad_recorded ad \<noteq> None
            then None
            else (case adapter_move U env (supply_movement s command)
                         (trex_identity_of s (holding_account command)) ad s of
                    None \<Rightarrow> None
                  | Some (s1, ad1) \<Rightarrow>
                      adapter_settle self (holding_success_state view command witness) touched
                        ad1 s1)))"

text \<open>What the registry's judgment of an admitted REKEY establishes.\<close>

lemma adapter_rekey_judgment:
  assumes AD: "holding_admitted (unit_adapter U) (adapter_answers U env ad s) (unit_view ad s) sender time command"
      and KIND: "holding_operation command = TRUST_REKEY"
  shows "trex_verified s (holding_counterparty command)"
    and "trex_identity_of s (holding_account command) \<noteq> 0"
    and "trex_identity_of s (holding_counterparty command) = trex_identity_of s (holding_account command)"
proof -
  note C = rekey_consults_identity_only[OF AD KIND]
  have APPLICABLE: "consultation_applicable (adapter_answers U env ad s)
                      (rekey_consultation (unit_view ad s) command)"
    using C by blast
  have V: "trex_verified s (holding_counterparty command) \<and>
           trex_identity_of s (holding_account command) \<noteq> 0 \<and>
           trex_identity_of s (holding_counterparty command) = trex_identity_of s (holding_account command)"
    using APPLICABLE
    by (simp add: adapter_answer_applicable rekey_consultation_def holding_operation_code_def)
  show "trex_verified s (holding_counterparty command)"
    and "trex_identity_of s (holding_account command) \<noteq> 0"
    and "trex_identity_of s (holding_counterparty command) = trex_identity_of s (holding_account command)"
    using V by simp_all
qed

theorem adapter_supply_refines_kernel:
  assumes OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
  shows "holding_admitted (unit_adapter U) (adapter_answers U env ad s) (unit_view ad s) sender time command"
    and "unit_view ad' s' = holding_success_state (unit_view ad s) command witness"
    and "ad_recorded ad' = None"
    and "\<forall>account\<in>set (supply_touched command).
           sx_frozen s' account = min (frozen_targets (ad_kernel ad') account) (sx_balance s' account) \<and>
           sx_address_frozen s' account = restriction_flags (ad_kernel ad') account \<and>
           adapter_owned ad' s' account"
    and "same_administration s s' \<and> sx_paused s' = sx_paused s"
    and "ad_custody_identity ad' = ad_custody_identity ad"
    and "sx_revoked s' =
           (if holding_operation command = TRUST_REKEY \<and> trex_locally_active s (holding_account command)
            then (sx_revoked s)(holding_account command := True) else sx_revoked s)"
    and "\<forall>account. account \<notin> set (supply_touched command) \<longrightarrow>
           sx_balance s' account = sx_balance s account \<and>
           sx_frozen s' account = sx_frozen s account \<and>
           sx_address_frozen s' account = sx_address_frozen s account \<and>
           ad_applied ad' account = ad_applied ad account"
proof -
  let ?self = "unit_adapter U"
  let ?view = "unit_view ad s"
  let ?answers = "adapter_answers U env ad s"
  let ?k = "holding_success_state ?view command witness"
  let ?touched = "supply_touched command"
  let ?m = "supply_movement s command"
  let ?account = "holding_account command"
  let ?holder = "trex_identity_of s ?account"
  have GUARD: "holding_admitted ?self ?answers ?view sender time command" "ad_recorded ad = None"
    using OK by (auto simp: adapter_supply_def Let_def split: if_splits)
  obtain s1 ad1 where MOVE: "adapter_move U env ?m ?holder ad s = Some (s1, ad1)"
    and SETTLE: "adapter_settle ?self ?k ?touched ad1 s1 = Some (ad', s')"
    using OK by (auto simp: adapter_supply_def Let_def split: if_splits option.splits)
  note E = holding_success_exact_effects[of ?view command witness]
  have FACTS: "physical_balances ?k = sx_balance s1 \<and>
               compositional_total_supply ?k = sx_native_supply s1 \<and>
               ad1 = ad\<lparr>ad_recorded := None\<rparr> \<and>
               same_administration s s1 \<and> sx_paused s1 = sx_paused s \<and>
               sx_revoked s1 =
                 (if holding_operation command = TRUST_REKEY \<and> trex_locally_active s ?account
                  then (sx_revoked s)(?account := True) else sx_revoked s) \<and>
               (\<forall>account. account \<notin> set ?touched \<longrightarrow>
                  sx_balance s1 account = sx_balance s account \<and>
                  sx_frozen s1 account = sx_frozen s account \<and>
                  sx_address_frozen s1 account = sx_address_frozen s account \<and>
                  ad_applied ad1 account = ad_applied ad account)"
  proof (cases "holding_operation command")
    case TRUST_ISSUE
    have K: "move_kind ?m = Move_Mint" "move_source ?m = 0"
      using TRUST_ISSUE by (simp_all add: supply_movement_def)
    note F = adapter_mint_move[OF MOVE K]
    show ?thesis
      using F E TRUST_ISSUE
      by (auto simp: supply_movement_def supply_touched_def unit_view_fields same_administration_def)
  next
    case TRUST_REDEEM
    have K: "move_kind ?m = Move_Burn" "move_destination ?m = 0"
      using TRUST_REDEEM by (simp_all add: supply_movement_def)
    note F = adapter_burn_move[OF MOVE K]
    show ?thesis
      using F E TRUST_REDEEM
      by (auto simp: supply_movement_def supply_touched_def unit_view_fields same_administration_def)
  next
    case TRUST_REKEY
    note J = adapter_rekey_judgment[OF GUARD(1) TRUST_REKEY]
    have KNOWN: "trex_contains s (move_destination ?m)"
      using J TRUST_REKEY by (simp add: supply_movement_def U8_contains_is_attribution)
    have K: "move_kind ?m = Move_Recovery" "move_amount ?m = sx_balance s (move_source ?m)"
      using TRUST_REKEY by (simp_all add: supply_movement_def)
    note F = adapter_recovery_move[OF MOVE K KNOWN]
    show ?thesis
      using F(1,2) E TRUST_REKEY
      by (auto simp: supply_movement_def supply_touched_def unit_view_fields same_administration_def move_balance_def)
  qed
  note T = adapter_settle_facts[OF SETTLE]
  show "holding_admitted ?self ?answers ?view sender time command" by (rule GUARD(1))
  show "unit_view ad' s' = ?k"
    by (rule unit_view_of_kernel_state[OF T(1)]) (use T(4,5) FACTS in simp_all)
  show "ad_recorded ad' = None" using T(2) FACTS by simp
  show "\<forall>account\<in>set ?touched.
           sx_frozen s' account = min (frozen_targets (ad_kernel ad') account) (sx_balance s' account) \<and>
           sx_address_frozen s' account = restriction_flags (ad_kernel ad') account \<and>
           adapter_owned ad' s' account"
    using T(9) T(1) by simp
  show "same_administration s s' \<and> sx_paused s' = sx_paused s"
    using FACTS T(6,7) same_administration_trans by auto
  show "ad_custody_identity ad' = ad_custody_identity ad" using T(3) FACTS by simp
  show "sx_revoked s' =
           (if holding_operation command = TRUST_REKEY \<and> trex_locally_active s ?account
            then (sx_revoked s)(?account := True) else sx_revoked s)"
    using FACTS T(8) by simp
  show "\<forall>account. account \<notin> set ?touched \<longrightarrow>
           sx_balance s' account = sx_balance s account \<and>
           sx_frozen s' account = sx_frozen s account \<and>
           sx_address_frozen s' account = sx_address_frozen s account \<and>
           ad_applied ad' account = ad_applied ad account"
    using FACTS T(4,10) by auto
qed

lemma adapter_supply_request_is_identified:
  assumes "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
  shows "holding_domain command = trust_domain_v3 \<and>
         (\<exists>chain. holding_operation_id command =
            holding_operation_id_derivation (unit_adapter U) chain command) \<and>
         holding_operation_id command \<noteq> 0"
  by (rule admitted_holding_carries_the_domain_and_a_derived_identifier)
     (rule adapter_supply_refines_kernel(1)[OF assms])

theorem adapter_supply_reported_supply:
  assumes OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
  shows "sx_bridged s' = sx_bridged s"
    and "trex_total_supply s' =
          (case holding_operation command of
             TRUST_ISSUE \<Rightarrow> trex_total_supply s + holding_amount command
           | TRUST_REDEEM \<Rightarrow> (sx_native_supply s - holding_amount command) + sx_bridged s
           | TRUST_REKEY \<Rightarrow> trex_total_supply s)"
    and "holding_operation command = TRUST_ISSUE \<Longrightarrow> trex_total_supply s' \<le> uint256_limit"
proof -
  note R = adapter_supply_refines_kernel[OF OK]
  show BRIDGED: "sx_bridged s' = sx_bridged s"
    using R(5) by (simp add: same_administration_def)
  have LOCAL: "sx_native_supply s' =
               compositional_total_supply (holding_success_state (unit_view ad s) command witness)"
    using R(2) by (metis unit_view_fields(2))
  note E = holding_success_exact_effects[of "unit_view ad s" command witness]
  show REPORTED: "trex_total_supply s' =
          (case holding_operation command of
             TRUST_ISSUE \<Rightarrow> trex_total_supply s + holding_amount command
           | TRUST_REDEEM \<Rightarrow> (sx_native_supply s - holding_amount command) + sx_bridged s
           | TRUST_REKEY \<Rightarrow> trex_total_supply s)"
    using E LOCAL BRIDGED
    by (cases "holding_operation command") (simp_all add: U12_reported_total_supply unit_view_fields ac_simps)
  assume KIND: "holding_operation command = TRUST_ISSUE"
  have "trex_total_supply s + holding_amount command \<le> uint256_limit"
    using OK KIND by (auto simp: adapter_supply_def Let_def split: if_splits)
  then show "trex_total_supply s' \<le> uint256_limit" using REPORTED KIND by simp
qed

text \<open>The burn branch does not trigger upstream automatic unfreezing when the incoming
  mirror is bounded by the frozen target. That bound holds for a maintained mirror,
  including one whose upstream display lags a deposit.\<close>

theorem adapter_redeem_keeps_the_frozen_amount_during_burn:
  assumes OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
      and KIND: "holding_operation command = TRUST_REDEEM"
      and UPPER: "sx_frozen s (holding_account command) \<le>
                     frozen_targets (unit_view ad s) (holding_account command)"
  obtains s1 ad1 where
      "adapter_move U env (supply_movement s command)
        (trex_identity_of s (holding_account command)) ad s = Some (s1, ad1)"
      "sx_frozen s1 = sx_frozen s"
      "holding_amount command \<le> ordinary_available (unit_view ad s) (holding_account command)"
proof -
  let ?view = "unit_view ad s"
  let ?account = "holding_account command"
  let ?m = "supply_movement s command"
  let ?holder = "trex_identity_of s ?account"
  note AD = adapter_supply_refines_kernel(1)[OF OK]
  note CAP = redeem_stops_at_the_ordinary_capacity[OF AD KIND]
  have CAPACITY: "holding_amount command \<le>
                sx_balance s ?account - custody_backing ?view ?account - frozen_targets ?view ?account"
    using CAP by (simp add: ordinary_available_is_the_ordinary_capacity unit_view_fields(1))
  have POS: "0 < holding_amount command"
    using AD by (simp add: holding_admitted_def holding_field_rules_def)
  have ROOM: "sx_frozen s ?account \<le> sx_balance s ?account - holding_amount command"
    using UPPER CAPACITY POS by arith
  obtain s1 ad1 where MOVE: "adapter_move U env ?m ?holder ad s = Some (s1, ad1)"
    using OK by (auto simp: adapter_supply_def Let_def split: if_splits option.splits)
  have M: "move_kind ?m = Move_Burn" "move_destination ?m = 0"
    using KIND by (simp_all add: supply_movement_def)
  have FROZEN: "sx_frozen s1 = sx_frozen s"
    using adapter_burn_move(2)[OF MOVE M] KIND ROOM
    by (simp add: supply_movement_def min.absorb1)
  show thesis by (rule that[OF MOVE FROZEN CAP])
qed

theorem adapter_rekey_checks_both_wallets:
  assumes OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
      and KIND: "holding_operation command = TRUST_REKEY"
  shows "\<forall>wallet\<in>{holding_account command, holding_counterparty command}.
           wallet \<noteq> unit_adapter U \<and>
           \<not> active_custodian (unit_view ad s) wallet \<and>
           \<not> restriction_flags (unit_view ad s) wallet \<and>
           head_action (freeze_heads (unit_view ad s) wallet) = None \<and>
           head_action (restriction_heads (unit_view ad s) wallet) = None \<and>
           frozen_targets (unit_view ad s) wallet = 0 \<and>
           adapter_owned ad s wallet \<and> \<not> sx_address_frozen s wallet"
    and "custody_backing (unit_view ad s) (holding_account command) = 0"
    and "0 < holding_amount command \<and> holding_amount command \<le> sx_balance s (holding_account command)"
    and "trex_contains s (holding_counterparty command) \<and> trex_verified s (holding_counterparty command) \<and>
         trex_identity_of s (holding_account command) \<noteq> 0 \<and>
         trex_identity_of s (holding_counterparty command) = trex_identity_of s (holding_account command)"
    and "\<not> sx_paused s"
proof -
  let ?view = "unit_view ad s"
  let ?old = "holding_account command"
  let ?new = "holding_counterparty command"
  note AD = adapter_supply_refines_kernel(1)[OF OK]
  note CLEAR = rekey_requires_a_clear_account[OF AD KIND]
  note ROLE = rekey_requires_the_role_rules[OF AD KIND]
  note SAME = adapter_rekey_judgment[OF AD KIND]
  have OWNED: "list_all (adapter_owned ad s) (supply_touched command)"
    using OK by (auto simp: adapter_supply_def Let_def split: if_splits)
  show "\<forall>wallet\<in>{?old, ?new}.
           wallet \<noteq> unit_adapter U \<and> \<not> active_custodian ?view wallet \<and>
           \<not> restriction_flags ?view wallet \<and>
           head_action (freeze_heads ?view wallet) = None \<and>
           head_action (restriction_heads ?view wallet) = None \<and>
           frozen_targets ?view wallet = 0 \<and> adapter_owned ad s wallet \<and> \<not> sx_address_frozen s wallet"
    using CLEAR ROLE OWNED KIND by (auto simp: supply_touched_def adapter_owned_def unit_view_fields(4))
  show "custody_backing ?view ?old = 0" using CLEAR by simp
  have "0 < holding_amount command"
    using AD by (simp add: holding_admitted_def holding_field_rules_def)
  then show "0 < holding_amount command \<and> holding_amount command \<le> sx_balance s ?old"
    using CLEAR by (simp add: unit_view_fields(1))
  show "trex_contains s ?new \<and> trex_verified s ?new \<and>
        trex_identity_of s ?old \<noteq> 0 \<and> trex_identity_of s ?new = trex_identity_of s ?old"
    using SAME by (simp add: U8_contains_is_attribution)
  show "\<not> sx_paused s"
    using OK KIND by (auto simp: adapter_supply_def Let_def split: if_splits)
qed

lemma adapter_rekey_has_clear_upstream_wallets:
  assumes OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
      and KIND: "holding_operation command = TRUST_REKEY"
      and UPPER: "\<And>wallet. adapter_owned ad s wallet \<Longrightarrow>
                    sx_frozen s wallet \<le> frozen_targets (unit_view ad s) wallet"
  shows "\<forall>wallet\<in>{holding_account command, holding_counterparty command}.
           sx_frozen s wallet = 0 \<and> \<not> sx_address_frozen s wallet"
proof
  fix wallet
  assume "wallet \<in> {holding_account command, holding_counterparty command}"
  then have "adapter_owned ad s wallet" "frozen_targets (unit_view ad s) wallet = 0"
    "\<not> sx_address_frozen s wallet"
    using adapter_rekey_checks_both_wallets(1)[OF OK KIND] by auto
  then show "sx_frozen s wallet = 0 \<and> \<not> sx_address_frozen s wallet"
    using UPPER by fastforce
qed

theorem rekey_via_recovery_frame:
  assumes OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
      and KIND: "holding_operation command = TRUST_REKEY"
  shows "sx_balance s' (holding_account command) = 0 \<and>
         sx_balance s' (holding_counterparty command) =
           sx_balance s (holding_counterparty command) + sx_balance s (holding_account command)"
    and "sx_native_supply s' = sx_native_supply s \<and> trex_total_supply s' = trex_total_supply s"
    and "\<forall>wallet\<in>{holding_account command, holding_counterparty command}.
           sx_frozen s' wallet = 0 \<and> \<not> sx_address_frozen s' wallet \<and> adapter_owned ad' s' wallet"
    and "freeze_heads (ad_kernel ad') = freeze_heads (ad_kernel ad) \<and>
         restriction_heads (ad_kernel ad') = restriction_heads (ad_kernel ad) \<and>
         frozen_targets (ad_kernel ad') = frozen_targets (ad_kernel ad) \<and>
         restriction_flags (ad_kernel ad') = restriction_flags (ad_kernel ad) \<and>
         custody_records (ad_kernel ad') = custody_records (ad_kernel ad) \<and>
         custody_backing (ad_kernel ad') = custody_backing (ad_kernel ad) \<and>
         action_records (ad_kernel ad') = action_records (ad_kernel ad) \<and>
         case_records (ad_kernel ad') = case_records (ad_kernel ad) \<and>
         ad_custody_identity ad' = ad_custody_identity ad"
    and "\<not> trex_locally_active s' (holding_account command)"
proof -
  let ?view = "unit_view ad s"
  let ?next = "unit_view ad' s'"
  let ?k = "holding_success_state ?view command witness"
  let ?old = "holding_account command"
  let ?new = "holding_counterparty command"
  note R = adapter_supply_refines_kernel[OF OK]
  note C = rekey_requires_a_clear_account[OF R(1) KIND]
  note F = holding_success_regulatory_frame[of ?view command witness]
  have DISTINCT: "?new \<noteq> ?old" using C by simp
  show "sx_balance s' ?old = 0 \<and> sx_balance s' ?new = sx_balance s ?new + sx_balance s ?old"
    using rekey_moves_the_whole_balance[OF KIND DISTINCT, of ?view witness] R(2)
    by (metis unit_view_fields(1))
  have LOCAL: "sx_native_supply s' = sx_native_supply s"
    using rekey_keeps_the_total_supply[OF KIND, of ?view witness] R(2)
    by (metis unit_view_fields(2))
  show "sx_native_supply s' = sx_native_supply s \<and> trex_total_supply s' = trex_total_supply s"
    using LOCAL adapter_supply_reported_supply(2)[OF OK] KIND by simp
  have FROZEN: "frozen_targets (ad_kernel ad') = frozen_targets (ad_kernel ad)"
    using R(2) F by (metis unit_view_fields(3))
  have RESTRICTIONS: "restriction_flags (ad_kernel ad') = restriction_flags (ad_kernel ad)"
    using R(2) F by (metis unit_view_fields(4))
  show "\<forall>wallet\<in>{?old, ?new}.
           sx_frozen s' wallet = 0 \<and> \<not> sx_address_frozen s' wallet \<and> adapter_owned ad' s' wallet"
    using R(4) C FROZEN RESTRICTIONS KIND by (auto simp: supply_touched_def unit_view_fields(3,4))
  have HEADS: "freeze_heads ?next = freeze_heads ?view" "restriction_heads ?next = restriction_heads ?view"
    using R(2) F by simp_all
  have CUSTODY: "custody_records ?next = custody_records ?view" "custody_backing ?next = custody_backing ?view"
    using R(2) F by simp_all
  have ORIGINAL: "action_records ?next = action_records ?view" "case_records ?next = case_records ?view"
    using R(2) F by simp_all
  show "freeze_heads (ad_kernel ad') = freeze_heads (ad_kernel ad) \<and>
        restriction_heads (ad_kernel ad') = restriction_heads (ad_kernel ad) \<and>
        frozen_targets (ad_kernel ad') = frozen_targets (ad_kernel ad) \<and>
        restriction_flags (ad_kernel ad') = restriction_flags (ad_kernel ad) \<and>
        custody_records (ad_kernel ad') = custody_records (ad_kernel ad) \<and>
        custody_backing (ad_kernel ad') = custody_backing (ad_kernel ad) \<and>
        action_records (ad_kernel ad') = action_records (ad_kernel ad) \<and>
        case_records (ad_kernel ad') = case_records (ad_kernel ad) \<and>
        ad_custody_identity ad' = ad_custody_identity ad"
    using HEADS FROZEN RESTRICTIONS CUSTODY ORIGINAL R(6) by (simp add: unit_view_def)
  show "\<not> trex_locally_active s' ?old"
    using R(5,7) KIND by (auto simp: same_administration_def U8_locally_active)
qed

section \<open>Resynchronisation\<close>

text \<open>Any account can call it.  It writes the upstream frozen amount of one account to the
  frozen target saturated at the balance, checks the live unit and both owned upstream
  fields, and changes no regulatory state.\<close>

definition adapter_resync ::
  "erc3643_unit \<Rightarrow> trust_address \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> (adapter_state \<times> trex_suite) option"
where
  "adapter_resync U account state =
     (case state of (ad, s) \<Rightarrow>
        (if \<not> unit_live U s \<or> \<not> adapter_owned ad s account \<or> ad_recorded ad \<noteq> None then None
         else (case adapter_frozen_write (unit_adapter U) (ad_kernel ad) account s of
                 None \<Rightarrow> None
               | Some s1 \<Rightarrow>
                   Some (ad\<lparr>ad_applied := (ad_applied ad)(account := sx_frozen s1 account)\<rparr>, s1))))"

lemma adapter_resync_applies:
  fixes s1
  assumes "unit_live U s" and "adapter_owned ad s account" and "ad_recorded ad = None"
      and "unit_adapter U \<in> sx_members s Perm_Partial_Freezer"
  defines "s1 \<equiv> frozen_mirrored (ad_kernel ad) account s"
  shows "adapter_resync U account (ad, s) =
           Some (ad\<lparr>ad_applied := (ad_applied ad)(account := sx_frozen s1 account)\<rparr>, s1)"
  unfolding s1_def
  using assms(1-3) adapter_frozen_write_succeeds[OF assms(4), of "ad_kernel ad" account]
  by (simp add: adapter_resync_def)

theorem adapter_resync_effect:
  assumes OK: "adapter_resync U account (ad, s) = Some (ad', s')"
  shows "unit_view ad' s' = unit_view ad s"
    and "ad_kernel ad' = ad_kernel ad" and "ad_recorded ad' = ad_recorded ad"
    and "ad_custody_identity ad' = ad_custody_identity ad"
    and "s' = frozen_mirrored (ad_kernel ad) account s"
    and "sx_frozen s' account = min (frozen_targets (ad_kernel ad) account) (sx_balance s account)"
    and "sx_frozen s' account = ad_applied ad' account"
    and "same_administration s s' \<and> sx_paused s' = sx_paused s \<and> sx_revoked s' = sx_revoked s"
    and "adapter_owned ad' s' account"
proof -
  have GUARD: "unit_live U s" "adapter_owned ad s account" "ad_recorded ad = None"
    using OK by (auto simp: adapter_resync_def split: if_splits)
  obtain s1 where W: "adapter_frozen_write (unit_adapter U) (ad_kernel ad) account s = Some s1"
    using OK GUARD
    by (cases "adapter_frozen_write (unit_adapter U) (ad_kernel ad) account s")
       (simp_all add: adapter_resync_def)
  have RESULT: "(ad', s') =
                (ad\<lparr>ad_applied := (ad_applied ad)(account := sx_frozen s1 account)\<rparr>, s1)"
    using OK GUARD W by (auto simp: adapter_resync_def)
  have AD': "ad' = ad\<lparr>ad_applied := (ad_applied ad)(account := sx_frozen s1 account)\<rparr>"
    and S': "s' = s1"
    using RESULT by simp_all
  have S1: "s1 = frozen_mirrored (ad_kernel ad) account s" by (rule adapter_frozen_write_result[OF W])
  show "unit_view ad' s' = unit_view ad s" using AD' S' S1 by (simp add: unit_view_def frozen_mirrored_def)
  show "ad_kernel ad' = ad_kernel ad" and "ad_recorded ad' = ad_recorded ad"
    and "ad_custody_identity ad' = ad_custody_identity ad"
    using AD' by simp_all
  show "s' = frozen_mirrored (ad_kernel ad) account s" using S' S1 by simp
  show "sx_frozen s' account = min (frozen_targets (ad_kernel ad) account) (sx_balance s account)"
    using S' S1 by (simp add: frozen_mirrored_def)
  show "sx_frozen s' account = ad_applied ad' account" using AD' S' by simp
  show "same_administration s s' \<and> sx_paused s' = sx_paused s \<and> sx_revoked s' = sx_revoked s"
    using S' S1 by (simp add: same_administration_def frozen_mirrored_def)
  show "adapter_owned ad' s' account"
    using GUARD(2) AD' S' S1 by (simp add: adapter_owned_def frozen_mirrored_def)
qed

lemma adapter_resync_frame_outside_account:
  assumes "adapter_resync U account (ad, s) = Some (ad', s')" and "other \<noteq> account"
  shows "sx_balance s' other = sx_balance s other \<and>
         sx_frozen s' other = sx_frozen s other \<and>
         sx_address_frozen s' other = sx_address_frozen s other \<and>
         ad_applied ad' other = ad_applied ad other"
proof -
  have "ad_applied ad' other = ad_applied ad other"
    using assms by (auto simp: adapter_resync_def split: if_splits option.splits)
  then show ?thesis
    using adapter_resync_effect(5)[OF assms(1)] assms(2) by (simp add: frozen_mirrored_def)
qed

theorem resync_of_an_unowned_account_changes_nothing:
  assumes "sx_frozen s account \<noteq> ad_applied ad account"
  shows "adapter_resync U account (ad, s) = None"
  using assms by (simp add: adapter_resync_def adapter_owned_def)

theorem resync_rejects_an_address_freeze_mismatch:
  assumes "sx_address_frozen s account \<noteq> restriction_flags (ad_kernel ad) account"
  shows "adapter_resync U account (ad, s) = None"
  using assms by (simp add: adapter_resync_def adapter_owned_def)

section \<open>Custody stays with the adapter\<close>

lemma close_custody_active_record:
  assumes "close_custody st closed case_id = Some custody" and "custody_active custody"
  shows "custody_records st case_id = Some custody"
  using assms by (auto simp: close_custody_def split: option.splits if_splits)

lemma forward_keeps_custody_confined:
  assumes CONF: "custody_confined self st"
      and SEIZE: "forward_action command = Legal_Seize \<longrightarrow> forward_custodian command = self"
  shows "custody_confined self (forward_success_state st command witness)"
proof -
  let ?post = "forward_success_state st command witness"
  have OLD_OR_NEW: "\<And>case_id custody.
      custody_records ?post case_id = Some custody \<Longrightarrow> custody_active custody \<Longrightarrow>
      custody_records st case_id = Some custody \<or>
      (forward_action command = Legal_Seize \<and> custody_custodian custody = forward_custodian command)"
  proof -
    fix case_id custody
    assume REC: "custody_records ?post case_id = Some custody" and ACT: "custody_active custody"
    show "custody_records st case_id = Some custody \<or>
          (forward_action command = Legal_Seize \<and> custody_custodian custody = forward_custodian command)"
    proof (cases "forward_action command")
      case Legal_Freeze
      then show ?thesis using REC
        by (simp add: forward_success_state_def base_forward_success_def Let_def)
    next
      case Legal_Restrict
      then show ?thesis using REC
        by (simp add: forward_success_state_def base_forward_success_def Let_def)
    next
      case Legal_Seize
      then show ?thesis using REC
        by (auto simp: forward_success_state_def base_forward_success_def Let_def split: if_splits)
    next
      case Legal_Confiscate
      have D: "forward_action command = Legal_Confiscate \<or> forward_action command = Legal_Liquidate \<or>
               forward_action command = Legal_Recover" using Legal_Confiscate by simp
      have BASE: "close_custody (base_forward_success st command witness) (forward_case command) =
                  close_custody st (forward_case command)"
        by (simp add: close_custody_def base_forward_success_def split: option.splits)
      have BASE_RECORDS: "custody_records (base_forward_success st command witness) =
                          custody_records st"
        by (simp add: base_forward_success_def)
      have "custody_records ?post =
            (if uses_active_custody st command then close_custody st (forward_case command)
             else custody_records st)"
        by (simp add: disposition_success_state[OF D] Let_def BASE BASE_RECORDS)
      then show ?thesis using REC ACT close_custody_active_record by (auto split: if_splits)
    next
      case Legal_Liquidate
      have D: "forward_action command = Legal_Confiscate \<or> forward_action command = Legal_Liquidate \<or>
               forward_action command = Legal_Recover" using Legal_Liquidate by simp
      have BASE: "close_custody (base_forward_success st command witness) (forward_case command) =
                  close_custody st (forward_case command)"
        by (simp add: close_custody_def base_forward_success_def split: option.splits)
      have BASE_RECORDS: "custody_records (base_forward_success st command witness) =
                          custody_records st"
        by (simp add: base_forward_success_def)
      have "custody_records ?post =
            (if uses_active_custody st command then close_custody st (forward_case command)
             else custody_records st)"
        by (simp add: disposition_success_state[OF D] Let_def BASE BASE_RECORDS)
      then show ?thesis using REC ACT close_custody_active_record by (auto split: if_splits)
    next
      case Legal_Recover
      have D: "forward_action command = Legal_Confiscate \<or> forward_action command = Legal_Liquidate \<or>
               forward_action command = Legal_Recover" using Legal_Recover by simp
      have BASE: "close_custody (base_forward_success st command witness) (forward_case command) =
                  close_custody st (forward_case command)"
        by (simp add: close_custody_def base_forward_success_def split: option.splits)
      have BASE_RECORDS: "custody_records (base_forward_success st command witness) =
                          custody_records st"
        by (simp add: base_forward_success_def)
      have "custody_records ?post =
            (if uses_active_custody st command then close_custody st (forward_case command)
             else custody_records st)"
        by (simp add: disposition_success_state[OF D] Let_def BASE BASE_RECORDS)
      then show ?thesis using REC ACT close_custody_active_record by (auto split: if_splits)
    qed
  qed
  show ?thesis
    unfolding custody_confined_def
  proof (intro allI impI)
    fix case_id custody
    assume A: "custody_records ?post case_id = Some custody \<and> custody_active custody"
    then have "custody_records st case_id = Some custody \<or>
      (forward_action command = Legal_Seize \<and> custody_custodian custody = forward_custodian command)"
      using OLD_OR_NEW by blast
    then show "custody_custodian custody = self"
      using A CONF SEIZE unfolding custody_confined_def by blast
  qed
qed

lemma reversal_keeps_custody_confined:
  assumes CONF: "custody_confined self st"
  shows "custody_confined self (reversal_success_state st command witness)"
proof -
  let ?post = "reversal_success_state st command witness"
  have OLD: "\<And>case_id custody.
      custody_records ?post case_id = Some custody \<Longrightarrow> custody_active custody \<Longrightarrow>
      custody_records st case_id = Some custody"
  proof -
    fix case_id custody
    assume REC: "custody_records ?post case_id = Some custody" and ACT: "custody_active custody"
    show "custody_records st case_id = Some custody"
    proof (cases "reversal_original st command")
      case None
      then show ?thesis using REC by (simp add: reversal_success_state_def)
    next
      case (Some original)
      show ?thesis
      proof (cases "reversal_kind command")
        case TRUST_UNFREEZE
        then show ?thesis using REC Some by (simp add: reversal_success_state_def Let_def)
      next
        case TRUST_UNRESTRICT
        then show ?thesis using REC Some by (simp add: reversal_success_state_def Let_def)
      next
        case TRUST_RELEASE
        show ?thesis
        proof (cases "custody_records st (abstract_case original)")
          case None
          then show ?thesis using REC Some TRUST_RELEASE by (simp add: reversal_success_state_def Let_def)
        next
          case (Some held)
          have "custody_records ?post = close_custody st (abstract_case original)"
            using \<open>reversal_original st command = Some original\<close> TRUST_RELEASE Some
            by (simp add: reversal_success_state_def Let_def close_custody_def)
          then show ?thesis using REC ACT close_custody_active_record by auto
        qed
      qed
    qed
  qed
  show ?thesis
    unfolding custody_confined_def
  proof (intro allI impI)
    fix case_id custody
    assume A: "custody_records ?post case_id = Some custody \<and> custody_active custody"
    then have "custody_records st case_id = Some custody" using OLD by blast
    then show "custody_custodian custody = self"
      using A CONF unfolding custody_confined_def by blast
  qed
qed

lemma supply_keeps_custody_confined:
  assumes "custody_confined self st"
  shows "custody_confined self (holding_success_state st command witness)"
  using assms holding_success_regulatory_frame[of st command witness]
  by (simp add: custody_confined_def)

lemma view_custody_confined:
  "custody_confined self (unit_view ad s) = custody_confined self (ad_kernel ad)"
  by (simp add: custody_confined_def unit_view_fields)

end
