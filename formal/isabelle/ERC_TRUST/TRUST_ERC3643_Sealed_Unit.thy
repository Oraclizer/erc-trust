(*
  The sealed unit of the ERC-3643 Verified Full profile.

  The seal is a predicate on the state of the unit: the permissions that the
  adapter, the governor, the token and the Identity Registry hold are held by
  them and by no other account, every one of those permissions and every
  permission no account holds is administered by a role without holders, the
  beacons have no owner and point at the pinned code, the token names the
  pinned compliance contract and Identity Registry, both TRUST modules are
  bound, no cross-chain route is open, the identity factory binds no wallet,
  the adapter is registered, and no recorded movement is pending.

  Rows 5 and 6 of the profile draft's theorem table: every step of the unit
  keeps the seal, and a step that changes a balance, an upstream frozen amount
  or an address freeze is an operation of the adapter or an ordinary transfer
  that the rule module admitted.  The statement is about the seal, not about
  the live conditions an adapter can read: a state can meet every live
  condition while another account holds a permission.

  The code-pinned empty identity factory supplies no wallet binding. The
  suite state represents this with a disabled link transition and empty
  factory observations, which the seal preserves.
*)

theory TRUST_ERC3643_Sealed_Unit
  imports TRUST_ERC3643_Unit_Steps
begin

section \<open>The seal\<close>

definition locked_permission :: "trex_permission \<Rightarrow> bool" where
  "locked_permission permission \<longleftrightarrow>
     permission \<noteq> Perm_Token_Manager \<and> permission \<noteq> Perm_Pauser \<and> permission \<noteq> Perm_Issuer_Admin"

definition pinned_holders ::
  "erc3643_unit \<Rightarrow> trust_address \<Rightarrow> trex_permission \<Rightarrow> trust_address set"
where
  "pinned_holders U token permission =
     (case permission of
        Perm_Partial_Freezer \<Rightarrow> {unit_adapter U}
      | Perm_Address_Freezer \<Rightarrow> {unit_adapter U}
      | Perm_Forced_Transfer \<Rightarrow> {unit_adapter U}
      | Perm_Minter \<Rightarrow> {unit_adapter U}
      | Perm_Burner \<Rightarrow> {unit_adapter U}
      | Perm_Recovery \<Rightarrow> {unit_adapter U}
      | Perm_Registry_Agent \<Rightarrow> {unit_governor U, token}
      | Perm_Owner \<Rightarrow> {unit_governor U}
      | Perm_Storage_Writer \<Rightarrow> {unit_registry U}
      | _ \<Rightarrow> {})"

definition permissions_sealed :: "erc3643_unit \<Rightarrow> trex_suite \<Rightarrow> bool" where
  "permissions_sealed U s \<longleftrightarrow>
     (\<forall>permission. locked_permission permission \<longrightarrow>
        sx_members s permission = pinned_holders U (sx_token s) permission \<and>
        locked_permission (sx_role_admin s permission) \<and>
        pinned_holders U (sx_token s) (sx_role_admin s permission) = {}) \<and>
     (\<forall>permission. \<not> locked_permission permission \<longrightarrow>
        sx_role_admin s permission = Perm_Issuer_Admin)"

definition suite_sealed :: "erc3643_unit \<Rightarrow> trex_suite \<Rightarrow> bool" where
  "suite_sealed U s \<longleftrightarrow>
     permissions_sealed U s \<and>
     unit_beacons U = {..<5} \<and>
     (\<forall>i<5. sx_proxy_code s i = unit_pinned_proxy_code U i) \<and>
     (\<forall>beacon\<in>unit_beacons U.
        sx_beacon_owner s beacon = 0 \<and> sx_beacon_code s beacon = unit_pinned_code U beacon) \<and>
     sx_compliance s = unit_compliance U \<and> sx_registry s = unit_registry U \<and>
     unit_rule_module U \<in> sx_modules s \<and> unit_tracker_module U \<in> sx_modules s \<and>
     \<not> sx_route_open s \<and> sx_bridged s = 0 \<and>
     \<not> sx_factory_links s \<and> sx_factory_identity s = (\<lambda>_. 0) \<and> sx_factory_revoked s = (\<lambda>_. False) \<and>
     sx_stored_identity s (unit_adapter U) \<noteq> 0 \<and> \<not> sx_revoked s (unit_adapter U)"

definition unit_sealed :: "erc3643_unit \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow> bool" where
  "unit_sealed U state \<longleftrightarrow>
     (case state of (ad, s) \<Rightarrow>
        unit_sealed_suite U \<and> suite_sealed U s \<and> ad_recorded ad = None \<and>
        custody_confined (unit_adapter U) (ad_kernel ad))"

lemma sealed_unit_is_guarded:
  assumes "unit_sealed U (ad, s)"
  shows "unit_guarded U (ad, s)"
  using assms by (simp add: unit_sealed_def suite_sealed_def unit_guarded_def)

theorem sealed_unit_is_live:
  assumes "unit_sealed U (ad, s)"
  shows "unit_live U s"
  using assms by (simp add: unit_sealed_def suite_sealed_def unit_live_def)

theorem sealed_factory_refuses_all_links:
  assumes "unit_sealed U (ad, s)"
  shows "trex_factory_link wallet identity s = None"
    and "trex_identity_of s wallet = sx_stored_identity s wallet"
proof -
  have FACTORY: "\<not> sx_factory_links s"
                "sx_factory_identity s = (\<lambda>_. 0)" "sx_factory_revoked s = (\<lambda>_. False)"
    using assms by (simp_all add: unit_sealed_def suite_sealed_def)
  show "trex_factory_link wallet identity s = None"
    by (rule U15_factory_without_state_links_no_wallet[OF FACTORY(1)])
  show "trex_identity_of s wallet = sx_stored_identity s wallet"
    by (rule U15_storage_only_resolution(1)[OF FACTORY(2,3)])
qed

lemma pinned_holders_are_contracts:
  assumes "account \<in> pinned_holders U token permission"
  shows "account = unit_adapter U \<or> account = unit_governor U \<or> account = token \<or>
         account = unit_registry U"
  using assms by (cases permission) (auto simp: pinned_holders_def)

lemma sealed_outsider_holds_no_locked_permission:
  assumes PERM: "permissions_sealed U s" and OUT: "outsider U s caller"
      and LOCKED: "locked_permission permission"
  shows "caller \<notin> sx_members s permission"
proof
  assume "caller \<in> sx_members s permission"
  then have "caller \<in> pinned_holders U (sx_token s) permission"
    using PERM LOCKED by (simp add: permissions_sealed_def)
  then have "caller = unit_adapter U \<or> caller = unit_governor U \<or> caller = sx_token s \<or>
             caller = unit_registry U"
    by (rule pinned_holders_are_contracts)
  then show False using OUT by (auto simp: outsider_def unit_contract_def)
qed

lemma sealed_locked_permission_has_no_administrator:
  assumes PERM: "permissions_sealed U s" and LOCKED: "locked_permission permission"
  shows "sx_members s (sx_role_admin s permission) = {}"
proof -
  have ADMIN: "locked_permission (sx_role_admin s permission)"
    and EMPTY: "pinned_holders U (sx_token s) (sx_role_admin s permission) = {}"
    using PERM LOCKED unfolding permissions_sealed_def by blast+
  have "sx_members s (sx_role_admin s permission) =
        pinned_holders U (sx_token s) (sx_role_admin s permission)"
    using PERM ADMIN unfolding permissions_sealed_def by blast
  then show ?thesis using EMPTY by simp
qed

theorem sealed_issuer_role_administration:
  assumes "permissions_sealed U s"
  shows "sx_role_admin s Perm_Token_Manager = Perm_Issuer_Admin"
    and "sx_role_admin s Perm_Pauser = Perm_Issuer_Admin"
    and "sx_role_admin s Perm_Issuer_Admin = Perm_Issuer_Admin"
    and "locked_permission permission \<Longrightarrow>
         sx_role_admin s permission \<noteq> Perm_Issuer_Admin"
  using assms by (auto simp: permissions_sealed_def locked_permission_def)

lemma permissions_sealed_unlocked_update:
  assumes PERM: "permissions_sealed U s" and FREE: "\<not> locked_permission permission"
  shows "permissions_sealed U (s\<lparr>sx_members := (sx_members s)(permission := holders)\<rparr>)"
proof -
  have OTHER: "\<And>q. locked_permission q \<Longrightarrow> q \<noteq> permission" using FREE by auto
  show ?thesis using PERM OTHER by (simp add: permissions_sealed_def)
qed

lemma suite_sealed_frame:
  assumes SEALED: "suite_sealed U s" and SAME: "same_administration s s'"
      and KEPT: "sx_revoked s' (unit_adapter U) = sx_revoked s (unit_adapter U)"
  shows "suite_sealed U s'"
  using assms by (simp add: suite_sealed_def same_administration_def permissions_sealed_def)

section \<open>Steps that involve no module, taken by an account outside the unit\<close>

lemma sealed_suite_step:
  assumes SEALED: "suite_sealed U s" and OUT: "outsider U s caller"
      and OK: "suite_step caller call s = Some s'"
  shows "suite_sealed U s' \<and> sx_token s' = sx_token s \<and> sx_role_admin s' = sx_role_admin s \<and>
         sx_stored_identity s' = sx_stored_identity s \<and>
         sx_balance s' = sx_balance s \<and> sx_frozen s' = sx_frozen s \<and>
         sx_address_frozen s' = sx_address_frozen s \<and>
         (\<forall>permission. locked_permission permission \<longrightarrow>
            sx_members s' permission = sx_members s permission)"
proof -
  have PERM: "permissions_sealed U s" using SEALED by (simp add: suite_sealed_def)
  have NOPE: "\<And>permission. locked_permission permission \<Longrightarrow> caller \<notin> sx_members s permission"
    by (rule sealed_outsider_holds_no_locked_permission[OF PERM OUT])
  have NOADMIN: "\<And>permission. locked_permission permission \<Longrightarrow>
                   caller \<notin> sx_members s (sx_role_admin s permission)"
    using sealed_locked_permission_has_no_administrator[OF PERM] by simp
  have NZ: "caller \<noteq> 0" using OUT by (simp add: outsider_def)
  show ?thesis
  proof (cases call)
    case (Suite_Freeze account amount)
    have "caller \<in> sx_members s Perm_Partial_Freezer"
      using OK Suite_Freeze by (simp add: suite_step_def U6_freeze_partial)
    then show ?thesis using NOPE[of Perm_Partial_Freezer] by (simp add: locked_permission_def)
  next
    case (Suite_Unfreeze account amount)
    have "caller \<in> sx_members s Perm_Partial_Freezer"
      using OK Suite_Unfreeze by (simp add: suite_step_def U6_unfreeze_partial)
    then show ?thesis using NOPE[of Perm_Partial_Freezer] by (simp add: locked_permission_def)
  next
    case (Suite_Address_Freeze account flag)
    have "caller \<in> sx_members s Perm_Address_Freezer"
      using OK Suite_Address_Freeze by (simp add: suite_step_def U6_set_address_frozen)
    then show ?thesis using NOPE[of Perm_Address_Freezer] by (simp add: locked_permission_def)
  next
    case (Suite_Pause flag)
    have "s' = s\<lparr>sx_paused := flag\<rparr>" using OK Suite_Pause by (simp add: suite_step_def U16_pause)
    then show ?thesis using SEALED by (simp add: suite_sealed_def permissions_sealed_def)
  next
    case (Suite_Register wallet identity)
    have "caller \<in> sx_members s Perm_Registry_Agent"
      using OK Suite_Register by (simp add: suite_step_def U8_register)
    then show ?thesis using NOPE[of Perm_Registry_Agent] by (simp add: locked_permission_def)
  next
    case (Suite_Delete wallet)
    have "caller \<in> sx_members s Perm_Registry_Agent"
      using OK Suite_Delete by (simp add: suite_step_def U8_delete_registration)
    then show ?thesis using NOPE[of Perm_Registry_Agent] by (simp add: locked_permission_def)
  next
    case (Suite_Rule_Values claims disabled)
    have "caller \<in> sx_members s Perm_Owner"
      using OK Suite_Rule_Values by (simp add: suite_step_def U8_rule_values)
    then show ?thesis using NOPE[of Perm_Owner] by (simp add: locked_permission_def)
  next
    case (Suite_Module module bound)
    have "caller \<in> sx_members s Perm_Owner"
      using OK Suite_Module by (simp add: suite_step_def U7_set_module)
    then show ?thesis using NOPE[of Perm_Owner] by (simp add: locked_permission_def)
  next
    case (Suite_Set_Compliance compliance)
    have "caller \<in> sx_members s Perm_Identity_Manager"
      using OK Suite_Set_Compliance by (simp add: suite_step_def U11_set_compliance)
    then show ?thesis using NOPE[of Perm_Identity_Manager] by (simp add: locked_permission_def)
  next
    case (Suite_Set_Registry registry)
    have "caller \<in> sx_members s Perm_Identity_Manager"
      using OK Suite_Set_Registry by (simp add: suite_step_def U11_set_registry)
    then show ?thesis using NOPE[of Perm_Identity_Manager] by (simp add: locked_permission_def)
  next
    case (Suite_Set_Route open_route)
    have "caller \<in> sx_members s Perm_Identity_Manager"
      using OK Suite_Set_Route by (simp add: suite_step_def U11_set_route)
    then show ?thesis using NOPE[of Perm_Identity_Manager] by (simp add: locked_permission_def)
  next
    case (Suite_Grant permission account)
    have G: "caller \<in> sx_members s (sx_role_admin s permission)"
        "s' = s\<lparr>sx_members := (sx_members s)
                   (permission := insert account (sx_members s permission))\<rparr>"
      using OK Suite_Grant by (simp_all add: suite_step_def U9_grant)
    have FREE: "\<not> locked_permission permission" using G(1) NOADMIN by blast
    have P': "permissions_sealed U s'"
      unfolding G(2) by (rule permissions_sealed_unlocked_update[OF PERM FREE])
    have KEPT: "\<forall>q. locked_permission q \<longrightarrow> sx_members s' q = sx_members s q"
      using G(2) FREE by auto
    show ?thesis using SEALED P' KEPT G(2) by (simp add: suite_sealed_def)
  next
    case (Suite_Revoke permission account)
    have G: "caller \<in> sx_members s (sx_role_admin s permission)"
        "s' = s\<lparr>sx_members := (sx_members s)(permission := sx_members s permission - {account})\<rparr>"
      using OK Suite_Revoke by (simp_all add: suite_step_def U9_revoke)
    have FREE: "\<not> locked_permission permission" using G(1) NOADMIN by blast
    have P': "permissions_sealed U s'"
      unfolding G(2) by (rule permissions_sealed_unlocked_update[OF PERM FREE])
    have KEPT: "\<forall>q. locked_permission q \<longrightarrow> sx_members s' q = sx_members s q"
      using G(2) FREE by auto
    show ?thesis using SEALED P' KEPT G(2) by (simp add: suite_sealed_def)
  next
    case (Suite_Renounce permission)
    have G: "caller \<in> sx_members s permission"
        "s' = s\<lparr>sx_members := (sx_members s)(permission := sx_members s permission - {caller})\<rparr>"
      using OK Suite_Renounce by (simp_all add: suite_step_def U9_renounce)
    have FREE: "\<not> locked_permission permission" using G(1) NOPE by blast
    have P': "permissions_sealed U s'"
      unfolding G(2) by (rule permissions_sealed_unlocked_update[OF PERM FREE])
    have KEPT: "\<forall>q. locked_permission q \<longrightarrow> sx_members s' q = sx_members s q"
      using G(2) FREE by auto
    show ?thesis using SEALED P' KEPT G(2) by (simp add: suite_sealed_def)
  next
    case (Suite_Role_Admin permission admin)
    have "caller \<in> sx_members s Perm_Manager_Admin"
      using OK Suite_Role_Admin by (simp add: suite_step_def U9_set_role_admin)
    then show ?thesis using NOPE[of Perm_Manager_Admin] by (simp add: locked_permission_def)
  next
    case (Suite_Upgrade beacon code)
    have G: "caller = sx_beacon_owner s beacon"
        "s' = s\<lparr>sx_beacon_code := (sx_beacon_code s)(beacon := code)\<rparr>"
      using OK Suite_Upgrade by (simp_all add: suite_step_def U10_upgrade_beacon)
    have OUTSIDE: "beacon \<notin> unit_beacons U" using G(1) NZ SEALED by (auto simp: suite_sealed_def)
    show ?thesis using SEALED G(2) OUTSIDE by (auto simp: suite_sealed_def permissions_sealed_def)
  next
    case (Suite_Beacon_Owner beacon owner)
    have G: "caller = sx_beacon_owner s beacon"
        "s' = s\<lparr>sx_beacon_owner := (sx_beacon_owner s)(beacon := owner)\<rparr>"
      using OK Suite_Beacon_Owner by (simp_all add: suite_step_def U10_transfer_beacon)
    have OUTSIDE: "beacon \<notin> unit_beacons U" using G(1) NZ SEALED by (auto simp: suite_sealed_def)
    show ?thesis using SEALED G(2) OUTSIDE by (auto simp: suite_sealed_def permissions_sealed_def)
  next
    case (Suite_Recall dst amount)
    have "sx_route_open s" using OK Suite_Recall by (simp add: suite_step_def U12_recall)
    then show ?thesis using SEALED by (simp add: suite_sealed_def)
  next
    case (Suite_Factory_Link wallet identity)
    have "sx_factory_links s" using OK Suite_Factory_Link by (simp add: suite_step_def U14_factory_link)
    then show ?thesis using SEALED by (simp add: suite_sealed_def)
  next
    case (Suite_Claims claims)
    have "s' = s\<lparr>sx_claims_ok := claims\<rparr>" using OK Suite_Claims by (simp add: suite_step_def)
    then show ?thesis using SEALED by (simp add: suite_sealed_def permissions_sealed_def)
  qed
qed

section \<open>The issuer gate keeps the seal\<close>

lemma sealed_gate_step:
  assumes SEALED: "suite_sealed U s"
      and OK: "unit_gate U caller call (ad, s) = Some (ad', s')"
  shows "suite_sealed U s' \<and> sx_token s' = sx_token s \<and> sx_role_admin s' = sx_role_admin s \<and>
         (\<forall>wallet. sx_stored_identity s wallet \<noteq> 0 \<longrightarrow>
            sx_stored_identity s' wallet = sx_stored_identity s wallet) \<and>
         sx_balance s' = sx_balance s \<and> sx_frozen s' = sx_frozen s \<and>
         sx_address_frozen s' = sx_address_frozen s \<and> sx_members s' = sx_members s"
proof (cases call)
  case (Gate_Register wallet identity)
  have G: "sx_stored_identity s wallet = 0"
      "s' = s\<lparr>sx_stored_identity := (sx_stored_identity s)(wallet := identity)\<rparr>"
    using OK Gate_Register by (auto simp: unit_gate_def U8_register split: if_splits)
  have NOT_ADAPTER: "wallet \<noteq> unit_adapter U" using G(1) SEALED by (auto simp: suite_sealed_def)
  show ?thesis
    using SEALED G NOT_ADAPTER by (auto simp: suite_sealed_def permissions_sealed_def)
next
  case (Gate_Delete wallet)
  have G: "wallet \<noteq> unit_adapter U" "s' = s\<lparr>sx_revoked := (sx_revoked s)(wallet := True)\<rparr>"
    using OK Gate_Delete by (auto simp: unit_gate_def U8_delete_registration split: if_splits)
  show ?thesis using SEALED G by (auto simp: suite_sealed_def permissions_sealed_def)
next
  case (Gate_Module module bound binding)
  have G: "module \<noteq> unit_rule_module U" "module \<noteq> unit_tracker_module U"
      "s' = s\<lparr>sx_modules := (if bound then insert module (sx_modules s)
                              else sx_modules s - {module})\<rparr>"
    using OK Gate_Module
    by (auto simp: unit_gate_def U7_set_module split: if_splits option.splits)
  show ?thesis using SEALED G by (auto simp: suite_sealed_def permissions_sealed_def)
next
  case (Gate_Rule_Values claims disabled binding)
  have G: "s' = s\<lparr>sx_claims_ok := claims, sx_checks_disabled := disabled\<rparr>"
    using OK Gate_Rule_Values
    by (auto simp: unit_gate_def U8_rule_values split: if_splits option.splits)
  show ?thesis using SEALED G by (auto simp: suite_sealed_def permissions_sealed_def)
next
  case (Gate_Add_Claim valid)
  have G: "s' = s\<lparr>sx_claims_ok := (sx_claims_ok s)
                     (sx_stored_identity s (unit_adapter U) := valid)\<rparr>"
    using OK Gate_Add_Claim by (auto simp: unit_gate_def Let_def split: if_splits)
  show ?thesis using SEALED G by (auto simp: suite_sealed_def permissions_sealed_def)
qed

section \<open>Row 5: every step keeps the seal\<close>

lemma adapter_supply_rekey_account_is_not_the_adapter:
  assumes "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
      and "holding_operation command = TRUST_REKEY"
  shows "holding_account command \<noteq> unit_adapter U"
proof -
  have "holding_admitted (unit_adapter U) (adapter_answers U env ad s)
          (unit_view ad s) sender time command"
    by (rule adapter_supply_refines_kernel(1)[OF assms(1)])
  then show ?thesis
    using assms(2) by (simp add: holding_admitted_def holding_field_rules_def)
qed

lemma sealed_step_suite:
  assumes SEALED: "unit_sealed U (ad, s)"
      and STEP: "unit_step U call (ad, s) = Some (ad', s')"
  shows "suite_sealed U s' \<and> sx_token s' = sx_token s \<and> sx_role_admin s' = sx_role_admin s \<and>
         (\<forall>wallet. sx_stored_identity s wallet \<noteq> 0 \<longrightarrow>
            sx_stored_identity s' wallet = sx_stored_identity s wallet) \<and>
         (\<forall>permission. locked_permission permission \<longrightarrow>
            sx_members s' permission = sx_members s permission) \<and>
         (adapter_call call \<or> (\<exists>env src dst amount. call = Unit_Transfer env src dst amount) \<or>
          (sx_balance s' = sx_balance s \<and> sx_frozen s' = sx_frozen s \<and>
           sx_address_frozen s' = sx_address_frozen s))"
proof -
  have SUITE: "suite_sealed U s" and CONF: "custody_confined (unit_adapter U) (ad_kernel ad)"
    and BOUNDARY: "ad_recorded ad = None"
    using SEALED by (simp_all add: unit_sealed_def)
  have TRACKER: "unit_tracker_module U \<in> sx_modules s" and RULE: "unit_rule_module U \<in> sx_modules s"
    using SUITE by (simp_all add: suite_sealed_def)
  note FAILS = unrecorded_privileged_calls_fail[OF TRACKER BOUNDARY]
  have FRAME: "\<And>t. same_administration s t \<Longrightarrow>
                 sx_revoked t (unit_adapter U) = sx_revoked s (unit_adapter U) \<Longrightarrow>
                 suite_sealed U t \<and> sx_token t = sx_token s \<and> sx_role_admin t = sx_role_admin s \<and>
                 (\<forall>wallet. sx_stored_identity s wallet \<noteq> 0 \<longrightarrow>
                    sx_stored_identity t wallet = sx_stored_identity s wallet) \<and>
                 (\<forall>permission. locked_permission permission \<longrightarrow>
                    sx_members t permission = sx_members s permission)"
    using suite_sealed_frame[OF SUITE] by (simp add: same_administration_def)
  show ?thesis
  proof (cases call)
    case (Unit_Forward env sender time command witness)
    have OK: "adapter_forward U env sender time command witness (ad, s) = Some (ad', s')"
      using STEP Unit_Forward by (simp add: unit_step_def)
    note R = adapter_forward_refines_kernel[OF OK]
    show ?thesis using FRAME[of s'] R(5) Unit_Forward by (simp add: adapter_call_def)
  next
    case (Unit_Reversal env sender time command witness)
    have OK: "adapter_reversal U env sender time command witness (ad, s) = Some (ad', s')"
      using STEP Unit_Reversal by (simp add: unit_step_def)
    note R = adapter_reversal_refines_kernel[OF OK CONF]
    show ?thesis using FRAME[of s'] R(5) Unit_Reversal by (simp add: adapter_call_def)
  next
    case (Unit_Holding env sender time command witness)
    have OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
      using STEP Unit_Holding by (simp add: unit_step_def)
    note R = adapter_supply_refines_kernel[OF OK]
    have KEPT: "sx_revoked s' (unit_adapter U) = sx_revoked s (unit_adapter U)"
      using R(7) adapter_supply_rekey_account_is_not_the_adapter[OF OK] by auto
    show ?thesis using FRAME[of s'] R(5) KEPT Unit_Holding by (simp add: adapter_call_def)
  next
    case (Unit_Resync account)
    have OK: "adapter_resync U account (ad, s) = Some (ad', s')"
      using STEP Unit_Resync by (simp add: unit_step_def)
    note R = adapter_resync_effect[OF OK]
    show ?thesis using FRAME[of s'] R(8) Unit_Resync by (simp add: adapter_call_def)
  next
    case (Unit_Gate caller gate)
    have OK: "unit_gate U caller gate (ad, s) = Some (ad', s')"
      using STEP Unit_Gate by (simp add: unit_step_def)
    show ?thesis using sealed_gate_step[OF SUITE OK] by simp
  next
    case (Unit_Direct caller direct)
    have "s' = s" using STEP Unit_Direct
      by (cases direct) (auto simp: unit_step_def unit_direct_def split: if_splits)
    then show ?thesis using SUITE by simp
  next
    case (Unit_Transfer env src dst amount)
    have OK: "trex_transfer (unit_hooks U env) src dst amount s ad = Some (s', ad')"
      using STEP Unit_Transfer by (auto simp: unit_step_def)
    note T = ordinary_transfer_through_the_rule_module[OF RULE OK]
    have "same_administration s s' \<and> sx_revoked s' = sx_revoked s"
      using T(5) by (simp add: same_administration_def)
    then show ?thesis using FRAME[of s'] Unit_Transfer by simp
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
    have OUT: "outsider U s caller" and OK: "suite_step caller suite s = Some s'"
      using STEP Unit_Suite by (auto simp: unit_step_def split: if_splits)
    show ?thesis using sealed_suite_step[OF SUITE OUT OK] by simp
  qed
qed

theorem sealed_permissions_fixed:
  assumes SEALED: "unit_sealed U (ad, s)"
      and STEP: "unit_step U call (ad, s) = Some (ad', s')"
  shows "unit_sealed U (ad', s')"
    and "\<forall>permission. locked_permission permission \<longrightarrow>
           sx_members s' permission = sx_members s permission"
    and "sx_role_admin s' = sx_role_admin s"
    and "\<forall>beacon\<in>unit_beacons U.
           sx_beacon_owner s' beacon = 0 \<and> sx_beacon_code s' beacon = sx_beacon_code s beacon"
    and "sx_compliance s' = sx_compliance s \<and> sx_registry s' = sx_registry s \<and>
         unit_rule_module U \<in> sx_modules s' \<and> unit_tracker_module U \<in> sx_modules s' \<and>
         \<not> sx_factory_links s' \<and> sx_factory_identity s' = sx_factory_identity s"
    and "\<forall>i<5. sx_proxy_code s' i = sx_proxy_code s i"
proof -
  note S = sealed_step_suite[OF SEALED STEP]
  note P = unit_step_projects_to_the_kernel[OF sealed_unit_is_guarded[OF SEALED] STEP]
  have BEFORE: "suite_sealed U s" and FULL: "unit_sealed_suite U"
    using SEALED by (simp_all add: unit_sealed_def)
  have AFTER: "suite_sealed U s'" using S by blast
  show "unit_sealed U (ad', s')" using AFTER P(2,3) FULL by (simp add: unit_sealed_def)
  show "\<forall>permission. locked_permission permission \<longrightarrow>
           sx_members s' permission = sx_members s permission"
    using S by simp
  show "sx_role_admin s' = sx_role_admin s" using S by simp
  show "\<forall>beacon\<in>unit_beacons U.
           sx_beacon_owner s' beacon = 0 \<and> sx_beacon_code s' beacon = sx_beacon_code s beacon"
    using BEFORE AFTER by (simp add: suite_sealed_def)
  show "sx_compliance s' = sx_compliance s \<and> sx_registry s' = sx_registry s \<and>
         unit_rule_module U \<in> sx_modules s' \<and> unit_tracker_module U \<in> sx_modules s' \<and>
         \<not> sx_factory_links s' \<and> sx_factory_identity s' = sx_factory_identity s"
    using BEFORE AFTER by (simp add: suite_sealed_def)
  show "\<forall>i<5. sx_proxy_code s' i = sx_proxy_code s i"
    using BEFORE AFTER by (auto simp: suite_sealed_def)
qed

theorem sealed_atomic_transaction_keeps_the_seal:
  assumes "unit_sealed U start"
      and "unit_atomic_steps U calls start = Some final"
  shows "unit_sealed U final"
  using assms
proof (induction calls arbitrary: start)
  case Nil
  then show ?case by simp
next
  case (Cons call rest)
  obtain middle where FIRST: "unit_step U call start = Some middle"
     and REST: "unit_atomic_steps U rest middle = Some final"
    using Cons.prems(2) by (auto split: option.splits)
  obtain ad s where START: "start = (ad, s)" by (cases start) simp
  obtain ad' s' where MIDDLE: "middle = (ad', s')" by (cases middle) simp
  have "unit_sealed U middle"
    using sealed_permissions_fixed(1)[OF Cons.prems(1)[unfolded START]
        FIRST[unfolded START MIDDLE]]
    by (simp add: MIDDLE)
  then show ?case using REST by (rule Cons.IH)
qed

corollary atomic_transaction_state_keeps_the_seal:
  assumes "unit_sealed U start"
  shows "unit_sealed U (unit_transaction_state U calls start)"
  using assms sealed_atomic_transaction_keeps_the_seal
  by (auto simp: unit_transaction_state_def split: option.splits)

corollary sealed_transaction_preserves_the_five_proxy_codes:
  assumes "unit_sealed U start" and "i < 5"
  shows "sx_proxy_code (snd (unit_transaction_state U calls start)) i = sx_proxy_code (snd start) i"
proof -
  have BEFORE: "suite_sealed U (snd start)"
    using assms(1) by (cases start) (simp add: unit_sealed_def)
  have AFTER: "suite_sealed U (snd (unit_transaction_state U calls start))"
    using atomic_transaction_state_keeps_the_seal[OF assms(1), of calls]
    by (cases "unit_transaction_state U calls start") (simp add: unit_sealed_def)
  show ?thesis using BEFORE AFTER assms(2) by (auto simp: suite_sealed_def)
qed

text \<open>Only the contracts the sealing transaction made hold a locked permission.\<close>

theorem sealed_permissions_are_held_by_the_unit:
  assumes "unit_sealed U (ad, s)" and "locked_permission permission"
      and "account \<in> sx_members s permission"
  shows "account = unit_adapter U \<or> account = unit_governor U \<or> account = sx_token s \<or>
         account = unit_registry U"
proof -
  have "account \<in> pinned_holders U (sx_token s) permission"
    using assms by (simp add: unit_sealed_def suite_sealed_def permissions_sealed_def)
  then show ?thesis by (rule pinned_holders_are_contracts)
qed

section \<open>Row 6: the privileged surface of a Verified Full unit\<close>

theorem verified_full_privileged_surface:
  assumes SEALED: "unit_sealed U (ad, s)"
      and STEP: "unit_step U call (ad, s) = Some (ad', s')"
      and CHANGED: "sx_balance s' \<noteq> sx_balance s \<or> sx_frozen s' \<noteq> sx_frozen s \<or>
                    sx_address_frozen s' \<noteq> sx_address_frozen s"
  shows "adapter_call call \<or>
         (\<exists>env src dst amount.
            call = Unit_Transfer env src dst amount \<and> 0 < amount \<and>
            amount_within amount
              (trust_rule_limit (unit_view ad s)
                 \<lparr>move_source = src, move_destination = dst, move_amount = amount,
                  move_kind = Move_Transfer\<rparr>) \<and>
            ordinary_transfer_allowed (unit_view ad s) src dst amount)"
proof -
  note S = sealed_step_suite[OF SEALED STEP]
  have RULE: "unit_rule_module U \<in> sx_modules s"
    using SEALED by (simp add: unit_sealed_def suite_sealed_def)
  from S have "adapter_call call \<or> (\<exists>env src dst amount. call = Unit_Transfer env src dst amount) \<or>
      (sx_balance s' = sx_balance s \<and> sx_frozen s' = sx_frozen s \<and>
       sx_address_frozen s' = sx_address_frozen s)" by blast
  then consider (Adapter) "adapter_call call"
    | (Transfer) env src dst amount where "call = Unit_Transfer env src dst amount"
    | (Nothing) "sx_balance s' = sx_balance s \<and> sx_frozen s' = sx_frozen s \<and>
                 sx_address_frozen s' = sx_address_frozen s"
    by blast
  then show ?thesis
  proof cases
    case Adapter
    then show ?thesis by simp
  next
    case (Transfer env src dst amount)
    have OK: "trex_transfer (unit_hooks U env) src dst amount s ad = Some (s', ad')"
      using STEP Transfer by (auto simp: unit_step_def)
    note T = ordinary_transfer_through_the_rule_module[OF RULE OK]
    have POSITIVE: "0 < amount"
    proof (rule ccontr)
      assume "\<not> 0 < amount"
      then have "s' = s" using T(5) by (simp add: zero_transfer_changes_no_balance)
      then show False using CHANGED by simp
    qed
    have "call = Unit_Transfer env src dst amount \<and> 0 < amount \<and>
          amount_within amount
            (trust_rule_limit (unit_view ad s)
               \<lparr>move_source = src, move_destination = dst, move_amount = amount,
                move_kind = Move_Transfer\<rparr>) \<and>
          ordinary_transfer_allowed (unit_view ad s) src dst amount"
      using Transfer POSITIVE T(1) T(2)[OF POSITIVE] by simp
    then show ?thesis by blast
  next
    case Nothing
    then show ?thesis using CHANGED by simp
  qed
qed

text \<open>The second half of the surface: no step changes the code, the compliance contract,
  the Identity Registry, the identity factory, or the TRUST modules of the unit.  It is the
  fourth and fifth conclusion of the theorem on the seal above.\<close>

section \<open>The antecedent is the seal, not the live conditions\<close>

text \<open>A state can meet every live condition while another account holds a permission.  In
  that state the other account changes an upstream frozen amount without the adapter.  The
  access manager has no view that lists the holders of a role, so an adapter cannot read
  the difference.\<close>

theorem live_conditions_do_not_establish_the_surface:
  assumes LIVE: "unit_live U s" and OUT: "outsider U s intruder"
      and ROOM: "amount \<le> sx_balance s account - sx_frozen s account" and POSITIVE: "0 < amount"
  shows "let opened = s\<lparr>sx_members := (sx_members s)
                           (Perm_Partial_Freezer := insert intruder (sx_members s Perm_Partial_Freezer))\<rparr>
         in unit_live U opened \<and>
            (\<exists>ad' s'. unit_step U (Unit_Suite intruder (Suite_Freeze account amount)) (ad, opened) =
                        Some (ad', s') \<and> sx_frozen s' \<noteq> sx_frozen opened) \<and>
            \<not> adapter_call (Unit_Suite intruder (Suite_Freeze account amount))"
proof -
  let ?opened = "s\<lparr>sx_members := (sx_members s)
                     (Perm_Partial_Freezer := insert intruder (sx_members s Perm_Partial_Freezer))\<rparr>"
  let ?after = "?opened\<lparr>sx_frozen := (sx_frozen ?opened)(account := sx_frozen ?opened account + amount)\<rparr>"
  have L: "unit_live U ?opened" using LIVE by (simp add: live_conditions_do_not_read_the_permissions)
  have O: "outsider U ?opened intruder" using OUT by (simp add: outsider_def unit_contract_def)
  have W: "trex_freeze_partial intruder account amount ?opened = Some ?after"
    using ROOM by (simp add: U6_freeze_partial)
  have STEP: "unit_step U (Unit_Suite intruder (Suite_Freeze account amount)) (ad, ?opened) =
              Some (ad, ?after)"
    using O W by (simp add: unit_step_def suite_step_def)
  have DIFF: "sx_frozen ?after \<noteq> sx_frozen ?opened"
  proof
    assume "sx_frozen ?after = sx_frozen ?opened"
    then have "sx_frozen ?after account = sx_frozen ?opened account" by simp
    then show False using POSITIVE by simp
  qed
  show ?thesis using L STEP DIFF by (simp add: Let_def adapter_call_def)
qed

section \<open>Row 9: the registry's judgment and the holder assumptions of the kernel\<close>

text \<open>Under the reading "the same holder is the same registry identity", the answers of an
  adapter's IDENTITY binding meet both assumptions of the kernel model.\<close>

theorem adapter_identity_judgment_sound:
  "identity_holder_judgment_sound (trex_identity_of s) (adapter_answers U env ad s)"
  unfolding identity_holder_judgment_sound_def
  by (auto simp: adapter_answer_applicable holder_judgment_operation_def)

theorem adapter_identity_judgment_keeps_retired:
  "identity_holder_judgment_keeps_retired (trex_identity_of s) (trex_verified s)
     (adapter_answers U env ad s) retired"
  unfolding identity_holder_judgment_keeps_retired_def
proof (intro allI impI)
  fix consultation :: trust_consultation
  assume A: "consultation_kind consultation = TRUST_IDENTITY \<and>
             holder_judgment_operation (consultation_operation consultation) \<and>
             consultation_subject consultation = retired \<and>
             trex_identity_of s (consultation_destination consultation) =
               trex_identity_of s retired \<and>
             trex_verified s (consultation_destination consultation)"
  have NZ: "trex_identity_of s (consultation_destination consultation) \<noteq> 0"
    using A U8_verified_wallet_has_an_identity by blast
  show "consultation_applicable (adapter_answers U env ad s) consultation"
    using A NZ by (auto simp: adapter_answer_applicable holder_judgment_operation_def)
qed

text \<open>The reading is stable over time in a sealed unit: a wallet that resolves to an identity
  keeps resolving to it, also after its registration was revoked.  This uses the stored
  binding never changing (U8) and the factory binding no wallet (U15).\<close>

theorem sealed_registry_attribution_is_stable:
  assumes SEALED: "unit_sealed U (ad, s)"
      and STEP: "unit_step U call (ad, s) = Some (ad', s')"
      and KNOWN: "trex_identity_of s wallet \<noteq> 0"
  shows "trex_identity_of s' wallet = trex_identity_of s wallet"
proof -
  note S = sealed_step_suite[OF SEALED STEP]
  have BEFORE: "sx_factory_identity s = (\<lambda>_. 0)" "sx_factory_revoked s = (\<lambda>_. False)"
    using SEALED by (simp_all add: unit_sealed_def suite_sealed_def)
  have AFTER: "sx_factory_identity s' = (\<lambda>_. 0)" "sx_factory_revoked s' = (\<lambda>_. False)"
    using S by (simp_all add: suite_sealed_def)
  have STORED: "sx_stored_identity s wallet \<noteq> 0"
    using KNOWN U15_storage_only_resolution(1)[OF BEFORE] by simp
  have "sx_stored_identity s' wallet = sx_stored_identity s wallet" using S STORED by blast
  then show ?thesis
    using U15_storage_only_resolution(1)[OF BEFORE] U15_storage_only_resolution(1)[OF AFTER] by simp
qed

text \<open>What the judgments of the individual operations establish.\<close>

lemma adapter_forward_custody_identity_update:
  assumes OK: "adapter_forward U env sender time command witness (ad, s) = Some (ad', s')"
  shows "ad_custody_identity ad' =
           (if forward_action command = Legal_Seize
            then (ad_custody_identity ad)
                   (forward_case command := trex_identity_of s (forward_subject command))
            else ad_custody_identity ad)"
proof -
  let ?movement = "forward_movement command"
  obtain s1 ad1 where MOVE:
      "(if forward_moves (forward_action command) then adapter_move U env ?movement 0 ad s
        else Some (s, ad)) = Some (s1, ad1)"
    and SETTLE: "adapter_settle (unit_adapter U)
        (forward_success_state (unit_view ad s) command witness) (forward_touched command)
        (ad1\<lparr>ad_custody_identity :=
           (if forward_action command = Legal_Seize
            then (ad_custody_identity ad1)
                   (forward_case command := trex_identity_of s (forward_subject command))
            else ad_custody_identity ad1)\<rparr>) s1 = Some (ad', s')"
    using OK by (auto simp: adapter_forward_def Let_def split: if_splits option.splits)
  have IDENTITY: "ad_custody_identity ad1 = ad_custody_identity ad"
  proof (cases "forward_moves (forward_action command)")
    case True
    have MOVED: "adapter_move U env ?movement 0 ad s = Some (s1, ad1)"
      using True MOVE by simp
    have FORCED: "move_kind ?movement = Move_Forced" by (simp add: forward_movement_def)
    show ?thesis using adapter_forced_move(1)[OF MOVED FORCED] by simp
  next
    case False
    then show ?thesis using MOVE by simp
  qed
  show ?thesis using adapter_settle_facts(3)[OF SETTLE] IDENTITY
    by (cases "forward_action command = Legal_Seize") simp_all
qed

lemma adapter_forward_keeps_recorded_custody_identity:
  assumes OK: "adapter_forward U env sender time command witness (ad, s) = Some (ad', s')"
      and KNOWN: "case_phase (case_records (ad_kernel ad) case_id) \<noteq> Case_None"
  shows "ad_custody_identity ad' case_id = ad_custody_identity ad case_id"
proof -
  have SHAPE: "forward_shape_wf (unit_view ad s) command"
    using adapter_forward_refines_kernel(1)[OF OK] by (simp add: forward_admitted_def)
  have DIFFERENT: "forward_case command \<noteq> case_id"
    if SEIZE: "forward_action command = Legal_Seize"
  proof
    assume SAME: "forward_case command = case_id"
    have "open_case (unit_view ad s) (forward_case command) \<or>
          terminal_case (unit_view ad s) (forward_case command)"
      using KNOWN SAME
      by (cases "case_phase (case_records (ad_kernel ad) case_id)")
         (simp_all add: open_case_def terminal_case_def unit_view_fields)
    then show False
      using SHAPE second_seize_in_open_case_is_rejected[OF SEIZE] terminal_case_rejects_action
      by blast
  qed
  show ?thesis
    using adapter_forward_custody_identity_update[OF OK] DIFFERENT
    by (cases "forward_action command = Legal_Seize") simp_all
qed

lemma forward_keeps_case_opened_once:
  assumes "case_phase (case_records st case_id) \<noteq> Case_None"
  shows "case_phase (case_records (forward_success_state st command witness) case_id) \<noteq> Case_None"
  using assms
  by (cases "forward_action command")
     (simp_all add: forward_success_state_def base_forward_success_def opened_overlay_def
         opened_custody_def disposed_case_def Let_def)

lemma reversal_keeps_case_opened_once:
  assumes "case_phase (case_records st case_id) \<noteq> Case_None"
  shows "case_phase (case_records (reversal_success_state st command witness) case_id) \<noteq> Case_None"
  using assms
  by (cases "reversal_kind command")
     (auto simp: reversal_success_state_def reopened_or_closed_def closed_case_def Let_def
       split: option.splits)

lemma projected_case_stays_known:
  assumes "kernel_projection endpoint st st'"
      and "case_phase (case_records st case_id) \<noteq> Case_None"
  shows "case_phase (case_records st' case_id) \<noteq> Case_None"
  using assms
  by (auto simp: kernel_projection_def forward_keeps_case_opened_once
      reversal_keeps_case_opened_once holding_never_touches_cases ordinary_transfer_state_def
      unit_rebound_kernel_def bind_with_judgment_def rotate_authority_def rotate_issuer_authority_def
      issue_effect_def)

theorem unit_step_preserves_recorded_custody_identity:
  assumes GUARDED: "unit_guarded U (ad, s)"
      and KNOWN: "case_phase (case_records (ad_kernel ad) case_id) \<noteq> Case_None"
      and STEP: "unit_step U call (ad, s) = Some (ad', s')"
  shows "ad_custody_identity ad' case_id = ad_custody_identity ad case_id"
    and "case_phase (case_records (ad_kernel ad') case_id) \<noteq> Case_None"
proof -
  have "case_phase (case_records (unit_view ad s) case_id) \<noteq> Case_None"
    using KNOWN by (simp add: unit_view_fields)
  then have "case_phase (case_records (unit_view ad' s') case_id) \<noteq> Case_None"
    by (rule projected_case_stays_known[OF unit_step_projects_to_the_kernel(1)[OF GUARDED STEP]])
  then show "case_phase (case_records (ad_kernel ad') case_id) \<noteq> Case_None"
    by (simp add: unit_view_fields)
  have RULE: "unit_rule_module U \<in> sx_modules s"
    and TRACKER: "unit_tracker_module U \<in> sx_modules s"
    and BOUNDARY: "ad_recorded ad = None"
    and CONFINED: "custody_confined (unit_adapter U) (ad_kernel ad)"
    using GUARDED by (simp_all add: unit_guarded_def)
  note REFUSED = unrecorded_privileged_calls_fail[OF TRACKER BOUNDARY]
  show "ad_custody_identity ad' case_id = ad_custody_identity ad case_id"
  proof (cases call)
    case (Unit_Forward env sender time command witness)
    have OK: "adapter_forward U env sender time command witness (ad, s) = Some (ad', s')"
      using STEP Unit_Forward by (simp add: unit_step_def)
    show ?thesis by (rule adapter_forward_keeps_recorded_custody_identity[OF OK KNOWN])
  next
    case (Unit_Reversal env sender time command witness)
    have OK: "adapter_reversal U env sender time command witness (ad, s) = Some (ad', s')"
      using STEP Unit_Reversal by (simp add: unit_step_def)
    show ?thesis using adapter_reversal_refines_kernel(6)[OF OK CONFINED] by simp
  next
    case (Unit_Holding env sender time command witness)
    have OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
      using STEP Unit_Holding by (simp add: unit_step_def)
    show ?thesis using adapter_supply_refines_kernel(6)[OF OK] by simp
  next
    case (Unit_Resync account)
    have OK: "adapter_resync U account (ad, s) = Some (ad', s')"
      using STEP Unit_Resync by (simp add: unit_step_def)
    show ?thesis using adapter_resync_effect(4)[OF OK] by simp
  next
    case (Unit_Gate caller gate)
    have OK: "unit_gate U caller gate (ad, s) = Some (ad', s')"
      using STEP Unit_Gate by (simp add: unit_step_def)
    show ?thesis using gate_step_effect[OF OK] by simp
  next
    case (Unit_Direct caller direct)
    then show ?thesis using STEP
      by (cases direct) (auto simp: unit_step_def unit_direct_def split: if_splits)
  next
    case (Unit_Transfer env src dst amount)
    have OK: "trex_transfer (unit_hooks U env) src dst amount s ad = Some (s', ad')"
      using STEP Unit_Transfer by (auto simp: unit_step_def)
    show ?thesis using ordinary_transfer_through_the_rule_module(4)[OF RULE OK] by simp
  next
    case (Unit_Mint env caller dst amount)
    then show ?thesis using STEP REFUSED(1) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Burn env caller src amount)
    then show ?thesis using STEP REFUSED(2) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Forced env caller src dst amount)
    then show ?thesis using STEP REFUSED(3) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Recovery env caller lost new holder)
    then show ?thesis using STEP REFUSED(4) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Delegate env caller holder amount)
    then show ?thesis using STEP REFUSED(6) by (simp add: unit_step_def split: if_splits)
  next
    case (Unit_Settle env dst amount)
    then show ?thesis using STEP REFUSED(5) by (simp add: unit_step_def)
  next
    case (Unit_Suite caller suite)
    then show ?thesis using STEP by (auto simp: unit_step_def split: if_splits)
  qed
qed

theorem sealed_execution_keeps_recorded_custody_identity:
  assumes SEALED: "unit_sealed U start"
      and KNOWN: "case_phase (case_records (ad_kernel (fst start)) case_id) \<noteq> Case_None"
      and EXECUTION: "unit_atomic_steps U calls start = Some final"
  shows "ad_custody_identity (fst final) case_id = ad_custody_identity (fst start) case_id \<and>
         case_phase (case_records (ad_kernel (fst final)) case_id) \<noteq> Case_None"
  using SEALED KNOWN EXECUTION
proof (induction calls arbitrary: start)
  case Nil
  then show ?case by simp
next
  case (Cons call rest)
  obtain middle where FIRST: "unit_step U call start = Some middle"
     and REST: "unit_atomic_steps U rest middle = Some final"
    using Cons.prems(3) by (auto split: option.splits)
  obtain ad s where START: "start = (ad, s)" by (cases start) simp
  obtain ad' s' where MIDDLE: "middle = (ad', s')" by (cases middle) simp
  have SEALED0: "unit_sealed U (ad, s)" using Cons.prems(1) unfolding START .
  have KNOWN0: "case_phase (case_records (ad_kernel ad) case_id) \<noteq> Case_None"
    using Cons.prems(2) by (simp add: START)
  note STEP = FIRST[unfolded START MIDDLE]
  note FRAME = unit_step_preserves_recorded_custody_identity
    [OF sealed_unit_is_guarded[OF SEALED0] KNOWN0 STEP]
  have SEALED1: "unit_sealed U middle"
    using sealed_permissions_fixed(1)[OF SEALED0 STEP] unfolding MIDDLE .
  have KNOWN1: "case_phase (case_records (ad_kernel (fst middle)) case_id) \<noteq> Case_None"
    using FRAME(2) by (simp add: MIDDLE)
  show ?case using Cons.IH[OF SEALED1 KNOWN1 REST] FRAME(1) by (simp add: START MIDDLE)
qed

theorem seize_records_a_nonzero_identity:
  assumes OK: "adapter_forward U env sender time command witness (ad, s) = Some (ad', s')"
      and KIND: "forward_action command = Legal_Seize"
  shows "ad_custody_identity ad' (forward_case command) = trex_identity_of s (forward_subject command)"
    and "trex_identity_of s (forward_subject command) \<noteq> 0"
    and "trex_verified s (unit_adapter U)"
proof -
  have J: "adapter_forward_judgment U ad s command"
    using OK by (auto simp: adapter_forward_def Let_def split: if_splits)
  show "trex_identity_of s (forward_subject command) \<noteq> 0" and "trex_verified s (unit_adapter U)"
    using J KIND by (simp_all add: adapter_forward_judgment_def)
  show "ad_custody_identity ad' (forward_case command) = trex_identity_of s (forward_subject command)"
    using adapter_forward_custody_identity_update[OF OK] KIND by simp
qed

theorem release_to_another_account_needs_the_recorded_identity:
  assumes OK: "adapter_reversal U env sender time command witness (ad, s) = Some (ad', s')"
      and KIND: "reversal_kind command = TRUST_RELEASE"
      and ORIG: "reversal_original (ad_kernel ad) command = Some original"
      and OTHER: "reversal_destination command \<noteq> 0"
  shows "trex_identity_of s (reversal_destination command) =
           ad_custody_identity ad (abstract_case original)"
    and "trex_verified s (reversal_destination command)"
proof -
  have J: "adapter_reversal_judgment U ad s command"
    using OK by (auto simp: adapter_reversal_def Let_def split: if_splits)
  obtain custody where CUST: "custody_records (ad_kernel ad) (abstract_case original) = Some custody"
    and V: "trex_verified s (release_effective_destination command custody)"
    and I: "trex_identity_of s (reversal_destination command) =
            ad_custody_identity ad (abstract_case original)"
    using J KIND ORIG OTHER
    by (auto simp: adapter_reversal_judgment_def split: option.splits)
  show "trex_identity_of s (reversal_destination command) =
           ad_custody_identity ad (abstract_case original)" by (rule I)
  show "trex_verified s (reversal_destination command)"
    using V OTHER by (simp add: release_effective_destination_def)
qed

text \<open>An accepted RELEASE may follow any successful history, including wallet replacement.
  The history keeps the identity captured at the initial seizure for the case of the RELEASE.\<close>

theorem accepted_release_uses_original_seizure_identity:
  assumes SEALED: "unit_sealed U (ad0, s0)"
      and SEIZE: "adapter_forward U seize_env seize_sender seize_time seizure seize_witness (ad0, s0) =
                  Some (ad1, s1)"
      and SEIZE_KIND: "forward_action seizure = Legal_Seize"
      and HISTORY: "unit_atomic_steps U calls (ad1, s1) = Some (ad, s)"
      and RELEASE: "adapter_reversal U release_env release_sender release_time release release_witness
                    (ad, s) = Some (ad', s')"
      and RELEASE_KIND: "reversal_kind release = TRUST_RELEASE"
      and ORIGINAL: "reversal_original (ad_kernel ad) release = Some original"
      and CASE: "abstract_case original = forward_case seizure"
      and DESTINATION: "reversal_destination release \<noteq> 0"
  shows "trex_identity_of s (reversal_destination release) = trex_identity_of s0 (forward_subject seizure)"
    and "trex_verified s (reversal_destination release)"
proof -
  have STEP: "unit_step U (Unit_Forward seize_env seize_sender seize_time seizure seize_witness)
                 (ad0, s0) = Some (ad1, s1)"
    using SEIZE by (simp add: unit_step_def)
  have SEALED1: "unit_sealed U (ad1, s1)" by (rule sealed_permissions_fixed(1)[OF SEALED STEP])
  have OPENED:
    "case_phase (case_records (forward_success_state (unit_view ad0 s0) seizure seize_witness)
                   (forward_case seizure)) = Case_Open"
    using SEIZE_KIND
    by (simp add: forward_success_state_def base_forward_success_def opened_custody_def Let_def)
  have "case_phase (case_records (ad_kernel ad1) (forward_case seizure)) = Case_Open"
    using OPENED adapter_forward_refines_kernel(2)[OF SEIZE] by (metis unit_view_fields(7))
  then have KNOWN:
      "case_phase (case_records (ad_kernel (fst (ad1, s1))) (forward_case seizure)) \<noteq> Case_None"
    by simp
  have STORED: "ad_custody_identity ad (forward_case seizure) = ad_custody_identity ad1 (forward_case seizure)"
    using sealed_execution_keeps_recorded_custody_identity[OF SEALED1 KNOWN HISTORY] by simp
  note INITIAL = seize_records_a_nonzero_identity(1)[OF SEIZE SEIZE_KIND]
  note JUDGMENT = release_to_another_account_needs_the_recorded_identity
    [OF RELEASE RELEASE_KIND ORIGINAL DESTINATION]
  show "trex_identity_of s (reversal_destination release) = trex_identity_of s0 (forward_subject seizure)"
    using JUDGMENT(1) CASE STORED INITIAL by simp
  show "trex_verified s (reversal_destination release)" by (rule JUDGMENT(2))
qed

theorem rekey_needs_two_wallets_of_one_registered_identity:
  assumes OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
      and KIND: "holding_operation command = TRUST_REKEY"
  shows "trex_identity_of s (holding_account command) \<noteq> 0"
    and "trex_identity_of s (holding_counterparty command) = trex_identity_of s (holding_account command)"
    and "trex_verified s (holding_counterparty command)"
proof -
  note R = adapter_supply_refines_kernel[OF OK]
  note J = adapter_rekey_judgment[OF R(1) KIND]
  show "trex_identity_of s (holding_account command) \<noteq> 0" by (rule J(2))
  show "trex_identity_of s (holding_counterparty command) = trex_identity_of s (holding_account command)"
    by (rule J(3))
  show "trex_verified s (holding_counterparty command)" by (rule J(1))
qed

text \<open>Row 11: a RECOVER whose destination resolves to the identity of the source on the
  direct path, or to the recorded identity on the custody path, is not applied.\<close>

theorem recover_same_identity_not_admitted:
  assumes KIND: "forward_action command = Legal_Recover"
      and SAME: "trex_identity_of s (forward_destination command) =
                 (if open_case (ad_kernel ad) (forward_case command)
                  then ad_custody_identity ad (forward_case command)
                  else trex_identity_of s (forward_source command))"
  shows "adapter_forward U env sender time command witness (ad, s) = None"
  using assms by (simp add: adapter_forward_def adapter_forward_judgment_def Let_def)

theorem seize_of_an_unregistered_wallet_not_admitted:
  assumes "forward_action command = Legal_Seize"
      and "trex_identity_of s (forward_subject command) = 0"
  shows "adapter_forward U env sender time command witness (ad, s) = None"
  using assms by (simp add: adapter_forward_def adapter_forward_judgment_def Let_def)

section \<open>Row 13: the pause\<close>

theorem pause_stops_forced_movements_and_rekey:
  assumes "sx_paused s"
  shows "forward_moves (forward_action command) \<Longrightarrow>
           adapter_forward U env sender time command witness (ad, s) = None"
    and "reversal_kind reversal = TRUST_RELEASE \<Longrightarrow>
           adapter_reversal U env sender time reversal reversal_witness (ad, s) = None"
    and "holding_operation holding = TRUST_REKEY \<Longrightarrow>
           adapter_supply U env sender time holding holding_witness (ad, s) = None"
  using assms
  by (simp_all add: adapter_forward_def adapter_reversal_def adapter_supply_def Let_def)

section \<open>Row 8: ownership and the mirror bound along unit steps\<close>

definition mirror_upper_bound :: "adapter_state \<Rightarrow> trex_suite \<Rightarrow> bool" where
  "mirror_upper_bound ad s \<longleftrightarrow>
     (\<forall>wallet. ad_applied ad wallet \<le>
        min (frozen_targets (ad_kernel ad) wallet) (sx_balance s wallet))"

lemma adapter_write_preserves_wallet_mirror:
  assumes BOUND: "ad_applied ad wallet \<le>
                    min (frozen_targets (ad_kernel ad) wallet) (sx_balance s wallet)"
      and TOUCHED: "wallet \<in> set touched \<Longrightarrow>
           sx_frozen s' wallet = min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet) \<and>
           adapter_owned ad' s' wallet"
      and OTHER: "wallet \<notin> set touched \<Longrightarrow>
           sx_balance s' wallet = sx_balance s wallet \<and>
           sx_frozen s' wallet = sx_frozen s wallet \<and>
           sx_address_frozen s' wallet = sx_address_frozen s wallet \<and>
           ad_applied ad' wallet = ad_applied ad wallet \<and>
           frozen_targets (ad_kernel ad') wallet = frozen_targets (ad_kernel ad) wallet \<and>
           restriction_flags (ad_kernel ad') wallet = restriction_flags (ad_kernel ad) wallet"
  shows "ad_applied ad' wallet \<le>
           min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet) \<and>
         (adapter_owned ad s wallet \<longrightarrow> adapter_owned ad' s' wallet)"
  using BOUND TOUCHED OTHER
  by (cases "wallet \<in> set touched") (auto simp: adapter_owned_def)

lemma ordinary_transfer_preserves_wallet_mirror:
  assumes RULE: "unit_rule_module U \<in> sx_modules s"
      and OK: "trex_transfer (unit_hooks U env) src dst amount s ad = Some (s', ad')"
      and OLD: "ad_applied ad wallet \<le>
                 min (frozen_targets (ad_kernel ad) wallet) (sx_balance s wallet)"
  shows "ad_applied ad' wallet \<le>
           min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet) \<and>
         (adapter_owned ad s wallet \<longrightarrow> adapter_owned ad' s' wallet)"
proof -
  note T = ordinary_transfer_through_the_rule_module[OF RULE OK]
  have FLOOR: "ad_applied ad wallet \<le> frozen_targets (ad_kernel ad) wallet"
    and ROOM: "ad_applied ad wallet \<le> sx_balance s wallet"
    using OLD by simp_all
  have "ad_applied ad wallet \<le> sx_balance s' wallet"
  proof (cases "amount = 0")
    case True
    then show ?thesis using T(5) ROOM by (simp add: zero_transfer_changes_no_balance)
  next
    case False
    then have POS: "0 < amount" by simp
    have CAP: "amount \<le> sx_balance s src - custody_backing (ad_kernel ad) src -
                              frozen_targets (ad_kernel ad) src"
      using T(2)[OF POS] by (simp add: ordinary_transfer_allowed_def
          ordinary_available_is_the_ordinary_capacity unit_view_fields)
    have SAFE: "frozen_targets (ad_kernel ad) src \<le> sx_balance s src - amount"
      using CAP POS by presburger
    have AMOUNT: "amount \<le> sx_balance s src"
      using T(2)[OF POS] by (simp add: ordinary_transfer_allowed_def unit_view_fields)
    show ?thesis
      using T(5) FLOOR ROOM SAFE AMOUNT
      by (cases "src = dst"; cases "wallet = src"; cases "wallet = dst")
         (auto simp: move_balance_def)
  qed
  then show ?thesis using FLOOR T(4,5) by (simp add: adapter_owned_def)
qed

theorem unit_step_preserves_mirror_bound:
  assumes GUARDED: "unit_guarded U (ad, s)"
      and BOUND: "mirror_upper_bound ad s"
      and STEP: "unit_step U call (ad, s) = Some (ad', s')"
  shows "mirror_upper_bound ad' s'"
    and "unit_sealed U (ad, s) \<Longrightarrow>
         (\<forall>wallet. adapter_owned ad s wallet) \<Longrightarrow>
         \<forall>wallet. adapter_owned ad' s' wallet"
proof -
  have RULE: "unit_rule_module U \<in> sx_modules s"
    and TRACKER: "unit_tracker_module U \<in> sx_modules s"
    and BOUNDARY: "ad_recorded ad = None"
    and CONF: "custody_confined (unit_adapter U) (ad_kernel ad)"
    using GUARDED by (simp_all add: unit_guarded_def)
  note REFUSED = unrecorded_privileged_calls_fail[OF TRACKER BOUNDARY]
  have WALLET: "ad_applied ad' wallet \<le>
                  min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet) \<and>
                (unit_sealed U (ad, s) \<longrightarrow>
                   adapter_owned ad s wallet \<longrightarrow> adapter_owned ad' s' wallet)"
    for wallet
  proof -
    have OLD: "ad_applied ad wallet \<le>
                min (frozen_targets (ad_kernel ad) wallet) (sx_balance s wallet)"
      using BOUND by (simp add: mirror_upper_bound_def)
    show ?thesis
    proof (cases call)
      case (Unit_Forward env sender time command witness)
      have OK: "adapter_forward U env sender time command witness (ad, s) = Some (ad', s')"
        using STEP Unit_Forward by (simp add: unit_step_def)
      note R = adapter_forward_refines_kernel[OF OK]
      let ?touch = "forward_touched command"
      have "ad_applied ad' wallet \<le>
              min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet) \<and>
            (adapter_owned ad s wallet \<longrightarrow> adapter_owned ad' s' wallet)"
      proof (rule adapter_write_preserves_wallet_mirror[OF OLD, where touched="?touch"])
        assume "wallet \<in> set ?touch"
        then show "sx_frozen s' wallet = min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet)
                     \<and> adapter_owned ad' s' wallet"
          using R(4) by blast
      next
        assume OUT: "wallet \<notin> set ?touch"
        have "frozen_targets (ad_kernel ad') wallet = frozen_targets (ad_kernel ad) wallet \<and>
              restriction_flags (ad_kernel ad') wallet = restriction_flags (ad_kernel ad) wallet"
          using forward_keeps_regulation_outside_touched[OF OUT,
              where st="unit_view ad s" and witness=witness]
          by (simp only: unit_view_fields(3,4)[of ad' s', unfolded R(2)] unit_view_fields(3,4))
        then show "sx_balance s' wallet = sx_balance s wallet \<and>
           sx_frozen s' wallet = sx_frozen s wallet \<and>
           sx_address_frozen s' wallet = sx_address_frozen s wallet \<and>
           ad_applied ad' wallet = ad_applied ad wallet \<and>
           frozen_targets (ad_kernel ad') wallet = frozen_targets (ad_kernel ad) wallet \<and>
           restriction_flags (ad_kernel ad') wallet = restriction_flags (ad_kernel ad) wallet"
          using R(6) OUT by blast
      qed
      then show ?thesis by blast
    next
      case (Unit_Reversal env sender time command witness)
      have OK: "adapter_reversal U env sender time command witness (ad, s) = Some (ad', s')"
        using STEP Unit_Reversal by (simp add: unit_step_def)
      note R = adapter_reversal_refines_kernel[OF OK CONF]
      let ?touch = "reversal_touched (unit_adapter U) (unit_view ad s) command"
      have "ad_applied ad' wallet \<le>
              min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet) \<and>
            (adapter_owned ad s wallet \<longrightarrow> adapter_owned ad' s' wallet)"
      proof (rule adapter_write_preserves_wallet_mirror[OF OLD, where touched="?touch"])
        assume "wallet \<in> set ?touch"
        then show "sx_frozen s' wallet = min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet)
                     \<and> adapter_owned ad' s' wallet"
          using R(4) by blast
      next
        assume OUT: "wallet \<notin> set ?touch"
        have "frozen_targets (ad_kernel ad') wallet = frozen_targets (ad_kernel ad) wallet \<and>
              restriction_flags (ad_kernel ad') wallet = restriction_flags (ad_kernel ad) wallet"
          using reversal_keeps_regulation_outside_touched[OF OUT, where witness=witness]
          by (simp only: unit_view_fields(3,4)[of ad' s', unfolded R(2)] unit_view_fields(3,4))
        then show "sx_balance s' wallet = sx_balance s wallet \<and>
           sx_frozen s' wallet = sx_frozen s wallet \<and>
           sx_address_frozen s' wallet = sx_address_frozen s wallet \<and>
           ad_applied ad' wallet = ad_applied ad wallet \<and>
           frozen_targets (ad_kernel ad') wallet = frozen_targets (ad_kernel ad) wallet \<and>
           restriction_flags (ad_kernel ad') wallet = restriction_flags (ad_kernel ad) wallet"
          using R(7) OUT by blast
      qed
      then show ?thesis by blast
    next
      case (Unit_Holding env sender time command witness)
      have OK: "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
        using STEP Unit_Holding by (simp add: unit_step_def)
      note R = adapter_supply_refines_kernel[OF OK]
      let ?touch = "supply_touched command"
      have "ad_applied ad' wallet \<le>
              min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet) \<and>
            (adapter_owned ad s wallet \<longrightarrow> adapter_owned ad' s' wallet)"
      proof (rule adapter_write_preserves_wallet_mirror[OF OLD, where touched="?touch"])
        assume "wallet \<in> set ?touch"
        then show "sx_frozen s' wallet = min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet)
                     \<and> adapter_owned ad' s' wallet"
          using R(4) by blast
      next
        assume OUT: "wallet \<notin> set ?touch"
        have "frozen_targets (ad_kernel ad') wallet = frozen_targets (ad_kernel ad) wallet \<and>
              restriction_flags (ad_kernel ad') wallet = restriction_flags (ad_kernel ad) wallet"
          using holding_success_regulatory_frame[of "unit_view ad s" command witness]
          by (simp only: unit_view_fields(3,4)[of ad' s', unfolded R(2)] unit_view_fields(3,4); blast)
        then show "sx_balance s' wallet = sx_balance s wallet \<and>
           sx_frozen s' wallet = sx_frozen s wallet \<and>
           sx_address_frozen s' wallet = sx_address_frozen s wallet \<and>
           ad_applied ad' wallet = ad_applied ad wallet \<and>
           frozen_targets (ad_kernel ad') wallet = frozen_targets (ad_kernel ad) wallet \<and>
           restriction_flags (ad_kernel ad') wallet = restriction_flags (ad_kernel ad) wallet"
          using R(8) OUT by blast
      qed
      then show ?thesis by blast
    next
      case (Unit_Resync account)
      have OK: "adapter_resync U account (ad, s) = Some (ad', s')"
        using STEP Unit_Resync by (simp add: unit_step_def)
      note R = adapter_resync_effect[OF OK]
      show ?thesis
      proof (cases "account = wallet")
        case True
        then show ?thesis using R(2,5,6,7,9) by (simp add: frozen_mirrored_def)
      next
        case False
        have "wallet \<noteq> account" using False by simp
        note OUT = adapter_resync_frame_outside_account[OF OK this]
        show ?thesis using OUT R(2) OLD by (simp add: adapter_owned_def)
      qed
    next
      case (Unit_Gate caller gate)
      have OK: "unit_gate U caller gate (ad, s) = Some (ad', s')"
        using STEP Unit_Gate by (simp add: unit_step_def)
      note R = gate_step_effect[OF OK]
      have K: "frozen_targets (ad_kernel ad') = frozen_targets (ad_kernel ad) \<and>
               restriction_flags (ad_kernel ad') = restriction_flags (ad_kernel ad)"
        using R by (auto simp: unit_rebound_kernel_def bind_with_judgment_def)
      then show ?thesis using R OLD by (simp add: adapter_owned_def)
    next
      case (Unit_Direct caller direct)
      then show ?thesis using STEP OLD
        by (cases direct) (auto simp: unit_step_def unit_direct_def adapter_owned_def
            rotate_authority_def rotate_issuer_authority_def split: if_splits)
    next
      case (Unit_Transfer env src dst amount)
      have OK: "trex_transfer (unit_hooks U env) src dst amount s ad = Some (s', ad')"
        using STEP Unit_Transfer by (auto simp: unit_step_def)
      show ?thesis using ordinary_transfer_preserves_wallet_mirror[OF RULE OK OLD] by blast
    next
      case (Unit_Mint env caller dst amount)
      then show ?thesis using STEP REFUSED(1) by (simp add: unit_step_def split: if_splits)
    next
      case (Unit_Burn env caller src amount)
      then show ?thesis using STEP REFUSED(2) by (simp add: unit_step_def split: if_splits)
    next
      case (Unit_Forced env caller src dst amount)
      then show ?thesis using STEP REFUSED(3) by (simp add: unit_step_def split: if_splits)
    next
      case (Unit_Recovery env caller lost new holder)
      then show ?thesis using STEP REFUSED(4) by (simp add: unit_step_def split: if_splits)
    next
      case (Unit_Delegate env caller holder amount)
      then show ?thesis using STEP REFUSED(6) by (simp add: unit_step_def split: if_splits)
    next
      case (Unit_Settle env dst amount)
      then show ?thesis using STEP REFUSED(5) by (simp add: unit_step_def)
    next
      case (Unit_Suite caller suite)
      have OK: "suite_step caller suite s = Some s'" and SAME: "ad' = ad"
        and OUT: "outsider U s caller"
        using STEP Unit_Suite by (auto simp: unit_step_def split: if_splits)
      show ?thesis
      proof (intro conjI impI)
        have "sx_balance s wallet \<le> sx_balance s' wallet"
          using suite_step_balances[OF OK] by (auto split: if_splits)
        then show "ad_applied ad' wallet \<le>
                      min (frozen_targets (ad_kernel ad') wallet) (sx_balance s' wallet)"
          using SAME OLD by auto
      next
        assume SEALED: "unit_sealed U (ad, s)" and OWNED: "adapter_owned ad s wallet"
        have SUITE: "suite_sealed U s" using SEALED by (simp add: unit_sealed_def)
        show "adapter_owned ad' s' wallet"
          using sealed_suite_step[OF SUITE OUT OK] OWNED SAME by (simp add: adapter_owned_def)
      qed
    qed
  qed
  show "mirror_upper_bound ad' s'" using WALLET by (simp add: mirror_upper_bound_def)
  show "\<forall>wallet. adapter_owned ad' s' wallet"
    if "unit_sealed U (ad, s)" and "\<forall>wallet. adapter_owned ad s wallet"
    using WALLET that by blast
qed

end
