(*
  Typed controls of the ERC-3643 profile model.

  One sealed unit with concrete addresses.  Account 1 holds two tokens and is
  the regulatory authority of the kernel control state; account 9 is the
  issuer authority; account 2 is the adapter; accounts 1 and 3 are wallets of
  one registered identity, account 4 is a wallet of another, account 5 is an
  account outside the unit that the registry does not know.

  Applied controls reach their states from the sealed start by steps of the
  unit.  Every refused control stands next to an applied one that differs
  from it in one respect.  The controls are model statements: they decode no
  deployed contract.
*)

theory TRUST_ERC3643_Controls
  imports TRUST_ERC3643_Unit_Run
begin

section \<open>The control unit\<close>

definition control_unit :: erc3643_unit where
  "control_unit =
     \<lparr>unit_adapter = 2, unit_rule_module = 21, unit_tracker_module = 22, unit_governor = 23,
      unit_issuer = 24, unit_director = 25, unit_compliance = 26, unit_registry = 27,
      unit_beacons = {..<5}, unit_pinned_code = (\<lambda>_. 77),
      unit_pinned_proxy_code = (\<lambda>_. 88), unit_sealed_suite = True\<rparr>"

text \<open>The profile's holding requests are completed for its own adapter address.
  The example derivation uses chain identifier 1.\<close>

definition profile_holding_request ::
  "nat \<Rightarrow> trust_holding_kind \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command"
where
  "profile_holding_request n kind account amount =
     complete_holding_request (unit_adapter control_unit) 1 (holding_request_body n kind account amount)"

definition profile_rekey_request ::
  "nat \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command"
where
  "profile_rekey_request n account counterparty amount =
     complete_holding_request (unit_adapter control_unit) 1
       ((holding_request_body n TRUST_REKEY account amount)\<lparr>holding_counterparty := counterparty\<rparr>)"

definition profile_rekey_done :: trust_compositional_state where
  "profile_rekey_done =
     holding_success_state rekey_seized (profile_rekey_request 31 1 3 1) (holding_receipt_witness 31)"

definition profile_rekey_released :: trust_compositional_state where
  "profile_rekey_released =
     reversal_success_state profile_rekey_done (v3_release 3)
       (sc_reversal_witness profile_rekey_done (v3_release 3))"

lemmas profile_request_compute = profile_holding_request_def holding_request_body_def
  completed_holding_request_is_identified completed_holding_request_fields
  holding_operation_id_derivation_eq_iff holding_request_words_def

lemmas profile_rekey_compute = profile_rekey_done_def profile_rekey_released_def
  profile_rekey_request_def profile_request_compute rekey_compute

definition control_members :: "trex_permission \<Rightarrow> trust_address set" where
  "control_members permission =
     (if locked_permission permission then pinned_holders control_unit 20 permission else {24})"

definition control_suite :: trex_suite where
  "control_suite =
     \<lparr>sx_token = 20, sx_balance = (\<lambda>a. if a = 1 then 2 else 0), sx_native_supply = 2,
      sx_bridged = 0, sx_frozen = (\<lambda>_. 0), sx_address_frozen = (\<lambda>_. False), sx_paused = False,
      sx_compliance = 26, sx_registry = 27, sx_route_open = False,
      sx_stored_identity =
        (\<lambda>a. if a = 1 \<or> a = 3 then 101 else if a = 2 then 102 else if a = 4 then 104 else 0),
      sx_revoked = (\<lambda>_. False), sx_factory_links = False, sx_factory_identity = (\<lambda>_. 0),
      sx_factory_revoked = (\<lambda>_. False), sx_claims_ok = (\<lambda>_. True), sx_checks_disabled = False,
      sx_modules = {21, 22}, sx_members = control_members,
      sx_role_admin =
        (\<lambda>permission. if permission = Perm_Token_Manager \<or> permission = Perm_Pauser \<or>
                           permission = Perm_Issuer_Admin
                      then Perm_Issuer_Admin else Perm_Locked),
      sx_beacon_owner = (\<lambda>_. 0), sx_beacon_code = (\<lambda>_. 77),
      sx_proxy_code = (\<lambda>_. 88)\<rparr>"

definition control_adapter :: adapter_state where
  "control_adapter =
     \<lparr>ad_kernel = rekey_initial, ad_recorded = None, ad_applied = (\<lambda>_. 0),
      ad_custody_identity = (\<lambda>_. 0)\<rparr>"

definition control_env :: issuer_modules where
  "control_env = \<lparr>im_rule_bound = False, im_rule_limit = None, im_upstream_movement_ok = True,
                  im_trackers_accept = True\<rparr>"

lemmas control_defs = control_unit_def control_members_def control_suite_def control_adapter_def
  control_env_def locked_permission_def pinned_holders_def

lemma control_upstream_movement_ok: "im_upstream_movement_ok control_env"
  by (simp add: control_env_def)

text \<open>With a factory that binds no wallet the registry reads are reads of the storage.\<close>

lemma storage_reads:
  assumes "sx_factory_identity s = (\<lambda>_. 0)" and "sx_factory_revoked s = (\<lambda>_. False)"
  shows "trex_identity_of s wallet = sx_stored_identity s wallet"
    and "trex_verified s wallet \<longleftrightarrow>
           sx_stored_identity s wallet \<noteq> 0 \<and> \<not> sx_revoked s wallet \<and>
           (sx_checks_disabled s \<or> sx_claims_ok s (sx_stored_identity s wallet))"
    and "trex_contains s wallet \<longleftrightarrow> sx_stored_identity s wallet \<noteq> 0"
  using U15_storage_only_resolution[OF assms] by (simp_all add: U8_contains_is_attribution)

lemma not_some_is_none:
  assumes "\<And>result. call \<noteq> Some result"
  shows "call = None"
  using assms by (cases call) auto

theorem control_unit_is_sealed:
  "unit_sealed control_unit (control_adapter, control_suite)"
proof -
  have PERM: "permissions_sealed control_unit control_suite"
    by (simp add: permissions_sealed_def control_defs)
  have CONF: "custody_confined 2 rekey_initial"
    by (simp add: custody_confined_def profile_rekey_compute)
  show ?thesis
    using PERM CONF
    by (simp add: unit_sealed_def suite_sealed_def control_unit_def control_suite_def
        control_adapter_def)
qed

lemma control_view: "unit_view control_adapter control_suite = rekey_initial"
  by (simp add: unit_view_def control_adapter_def control_suite_def profile_rekey_compute fun_eq_iff)

theorem control_start_state_wf:
  "state_wf {1} {} (unit_view control_adapter control_suite)"
  unfolding control_view by (rule rekey_initial_state_wf)

text \<open>What the kernel control states carry for the accounts the controls touch.\<close>

lemma initial_kernel_fields:
  "restriction_flags rekey_initial = (\<lambda>_. False)" "frozen_targets rekey_initial = (\<lambda>_. 0)"
  "custody_backing rekey_initial = (\<lambda>_. 0)"
  by (simp_all add: profile_rekey_compute)

lemma seized_kernel_fields:
  "restriction_flags rekey_seized = (\<lambda>_. False)" "frozen_targets rekey_seized = (\<lambda>_. 0)"
  "custody_backing rekey_seized = (\<lambda>a. if a = 2 then 1 else 0)"
  by (simp_all add: profile_rekey_compute fun_eq_iff)

lemma done_kernel_fields:
  "restriction_flags profile_rekey_done = (\<lambda>_. False)" "frozen_targets profile_rekey_done = (\<lambda>_. 0)"
  by (simp_all add: profile_rekey_compute)

lemma released_kernel_fields:
  "restriction_flags profile_rekey_released = (\<lambda>_. False)" "frozen_targets profile_rekey_released = (\<lambda>_. 0)"
  by (simp_all add: profile_rekey_compute record_at_def)

section \<open>Applied controls on the custody path: SEIZE, REKEY, RELEASE to another account\<close>

definition seized_suite :: trex_suite where
  "seized_suite = control_suite\<lparr>sx_balance := (\<lambda>a. if a = 1 \<or> a = 2 then 1 else 0)\<rparr>"

definition seized_adapter :: adapter_state where
  "seized_adapter =
     control_adapter\<lparr>ad_kernel := rekey_seized,
                     ad_custody_identity := (\<lambda>c. if c = 1 then 101 else 0)\<rparr>"

theorem seize_control_applies:
  "adapter_forward control_unit control_env 1 1 obstruction_seize
     (obstruction_witness obstruction_seize) (control_adapter, control_suite) =
   Some (seized_adapter, seized_suite)"
proof -
  let ?w = "obstruction_witness obstruction_seize"
  have CMD: "forward_action obstruction_seize = Legal_Seize" "forward_custodian obstruction_seize = 2"
      "forward_source obstruction_seize = 1" "forward_subject obstruction_seize = 1"
      "forward_destination obstruction_seize = 2" "forward_amount obstruction_seize = 1"
      "forward_case obstruction_seize = 1"
    by (simp_all add: obstruction_seize_def)
  have SHAPE: "forward_moves (forward_action obstruction_seize)" "forward_target obstruction_seize = 2"
      "forward_touched obstruction_seize = [1, 2]"
    by (simp_all add: forward_moves_def forward_target_def forward_touched_def CMD)
  have LIVE: "unit_live control_unit control_suite" by (simp add: unit_live_def control_defs)
  have AD: "forward_admitted (unit_view control_adapter control_suite) 1 1 obstruction_seize ?w"
    unfolding control_view by (rule rekey_seize_admitted)
  have N: "forward_action obstruction_seize = Legal_Seize \<longrightarrow>
           forward_custodian obstruction_seize = unit_adapter control_unit"
    by (simp add: CMD control_unit_def)
  have J: "adapter_forward_judgment control_unit control_adapter control_suite obstruction_seize"
    by (simp add: adapter_forward_judgment_def CMD storage_reads control_defs)
  have O: "list_all (adapter_owned control_adapter control_suite) (forward_touched obstruction_seize)"
    by (simp add: SHAPE adapter_owned_def control_adapter_def control_suite_def initial_kernel_fields)
  have B: "ad_recorded control_adapter = None" by (simp add: control_adapter_def)
  have F: "unit_adapter control_unit \<in> sx_members control_suite Perm_Partial_Freezer"
      "unit_adapter control_unit \<in> sx_members control_suite Perm_Address_Freezer"
    by (simp_all add: control_defs)
  have M: "forward_moves (forward_action obstruction_seize) \<longrightarrow>
             \<not> sx_paused control_suite \<and>
             unit_adapter control_unit \<in> sx_members control_suite Perm_Forced_Transfer \<and>
             forward_source obstruction_seize \<noteq> 0 \<and> forward_target obstruction_seize \<noteq> 0 \<and>
             trex_verified control_suite (forward_target obstruction_seize) \<and>
             forward_amount obstruction_seize \<le> sx_balance control_suite (forward_source obstruction_seize) \<and>
             unit_tracker_module control_unit \<in> sx_modules control_suite \<and>
             im_trackers_accept control_env \<and> im_upstream_movement_ok control_env"
    by (simp add: CMD SHAPE storage_reads control_defs)
  note R = adapter_forward_applies[OF LIVE AD N J O B F M]
  have K: "forward_success_state (unit_view control_adapter control_suite) obstruction_seize ?w =
           rekey_seized"
    by (simp add: control_view rekey_seized_def)
  have S: "mirrored_all rekey_seized (forward_touched obstruction_seize)
             (forward_upstream obstruction_seize control_suite) = seized_suite"
    by (auto simp: SHAPE CMD mirrored_def forward_upstream_def forward_moves_def seized_suite_def
        control_suite_def seized_kernel_fields move_balance_def fun_eq_iff)
  have A: "settled_adapter rekey_seized (forward_touched obstruction_seize)
             (control_adapter\<lparr>ad_custody_identity :=
                forward_custody_identity control_adapter control_suite obstruction_seize\<rparr>)
             (forward_upstream obstruction_seize control_suite) = seized_adapter"
    unfolding settled_adapter_def S
    by (auto simp: SHAPE CMD forward_custody_identity_def seized_adapter_def seized_suite_def
        control_adapter_def control_suite_def storage_reads fun_eq_iff)
  show ?thesis by (rule R[unfolded K S A])
qed

lemma seized_view: "unit_view seized_adapter seized_suite = rekey_seized"
  using adapter_forward_refines_kernel(2)[OF seize_control_applies]
  by (simp add: control_view rekey_seized_def)

definition rekeyed_suite :: trex_suite where
  "rekeyed_suite =
     control_suite\<lparr>sx_balance := (\<lambda>a. if a = 2 \<or> a = 3 then 1 else 0),
                   sx_revoked := (\<lambda>a. a = 1)\<rparr>"

definition rekeyed_adapter :: adapter_state where
  "rekeyed_adapter = seized_adapter\<lparr>ad_kernel := profile_rekey_done\<rparr>"

lemmas profile_supply_admission = holding_admitted_def holding_field_rules_def holding_state_rules_def
  holding_fresh_def
  holding_nonce_key_def holding_authorized_def issuer_authority_admits_def
  holding_current_dependency_def holding_in_window_def within_window_def holding_consultations_def
  holding_consultation_def rekey_consultation_def holding_operation_code_def uint256_limit_def
  ordinary_available_def required_floor_def own_frozen_floor_def own_physical_def
  adapter_answer_applicable profile_request_compute

lemma unadmitted_control_holding_is_refused:
  assumes "\<not> holding_admitted (unit_adapter U) (adapter_answers U env ad s)
             (unit_view ad s) sender time command"
  shows "adapter_supply U env sender time command witness (ad, s) = None"
  using assms by (simp add: adapter_supply_def Let_def)

theorem rekey_with_a_forbidden_wallet_role_is_refused:
  assumes KIND: "holding_operation command = TRUST_REKEY"
      and BAD: "holding_account command = unit_adapter U \<or>
                holding_counterparty command = unit_adapter U \<or>
                active_custodian (unit_view ad s) (holding_account command) \<or>
                active_custodian (unit_view ad s) (holding_counterparty command)"
  shows "adapter_supply U env sender time command witness (ad, s) = None"
proof (rule unadmitted_control_holding_is_refused)
  show "\<not> holding_admitted (unit_adapter U) (adapter_answers U env ad s)
            (unit_view ad s) sender time command"
  proof
    assume "holding_admitted (unit_adapter U) (adapter_answers U env ad s)
              (unit_view ad s) sender time command"
    from rekey_requires_the_role_rules[OF this KIND] BAD show False by blast
  qed
qed

theorem rekey_with_an_encumbered_wallet_is_refused:
  assumes KIND: "holding_operation command = TRUST_REKEY"
      and WALLET: "wallet \<in> {holding_account command, holding_counterparty command}"
      and ENCUMBERED: "restriction_flags (unit_view ad s) wallet \<or>
                        head_action (freeze_heads (unit_view ad s) wallet) \<noteq> None \<or>
                        head_action (restriction_heads (unit_view ad s) wallet) \<noteq> None \<or>
                        frozen_targets (unit_view ad s) wallet \<noteq> 0"
  shows "adapter_supply U env sender time command witness (ad, s) = None"
proof (rule unadmitted_control_holding_is_refused)
  show "\<not> holding_admitted (unit_adapter U) (adapter_answers U env ad s)
            (unit_view ad s) sender time command"
  proof
    assume "holding_admitted (unit_adapter U) (adapter_answers U env ad s)
              (unit_view ad s) sender time command"
    from rekey_requires_a_clear_account[OF this KIND] WALLET ENCUMBERED show False by auto
  qed
qed

definition rekey_control_request :: trust_holding_command where
  "rekey_control_request = profile_rekey_request 31 1 3 1"

theorem rekey_control_applies:
  "adapter_supply control_unit control_env 9 1 rekey_control_request (holding_receipt_witness 31)
     (seized_adapter, seized_suite) = Some (rekeyed_adapter, rekeyed_suite)"
proof -
  let ?c = "rekey_control_request"
  have CMD: "holding_operation ?c = TRUST_REKEY" "holding_account ?c = 1" "holding_counterparty ?c = 3"
      "holding_amount ?c = 1" "supply_touched ?c = [1, 3]"
    by (simp_all add: rekey_control_request_def profile_rekey_request_def profile_request_compute supply_touched_def)
  have LIVE: "unit_live control_unit seized_suite"
    by (simp add: unit_live_def seized_suite_def control_defs)
  have AD: "holding_admitted (unit_adapter control_unit) (adapter_answers control_unit control_env seized_adapter seized_suite)
              (unit_view seized_adapter seized_suite) 9 1 ?c"
    unfolding seized_view
    using rekey_seized_custodian_roles
    by (simp add: profile_supply_admission storage_reads seized_suite_def control_suite_def
        control_unit_def rekey_control_request_def profile_rekey_compute)
  have REKEY: "holding_operation ?c = TRUST_REKEY \<longrightarrow>
                 holding_account ?c \<noteq> unit_adapter control_unit \<and> \<not> sx_paused seized_suite \<and>
                 (trex_locally_active seized_suite (holding_account ?c) \<longrightarrow> sx_token seized_suite \<in> sx_members seized_suite Perm_Registry_Agent)"
    by (simp add: CMD seized_suite_def control_defs)
  have O: "list_all (adapter_owned seized_adapter seized_suite) (supply_touched ?c)"
    by (simp add: CMD adapter_owned_def seized_adapter_def seized_suite_def control_adapter_def
        control_suite_def seized_kernel_fields)
  have B: "ad_recorded seized_adapter = None" by (simp add: seized_adapter_def control_adapter_def)
  have F: "unit_adapter control_unit \<in> sx_members seized_suite Perm_Partial_Freezer"
      "unit_adapter control_unit \<in> sx_members seized_suite Perm_Address_Freezer"
    by (simp_all add: seized_suite_def control_defs)
  have P: "unit_adapter control_unit \<in> sx_members seized_suite
             (case holding_operation ?c of
                TRUST_ISSUE \<Rightarrow> Perm_Minter | TRUST_REDEEM \<Rightarrow> Perm_Burner
              | TRUST_REKEY \<Rightarrow> Perm_Recovery)"
    by (simp add: CMD seized_suite_def control_defs)
  have T: "unit_tracker_module control_unit \<in> sx_modules seized_suite" "im_trackers_accept control_env"
    by (simp_all add: seized_suite_def control_defs)
  have LIMIT: "holding_operation ?c = TRUST_ISSUE \<Longrightarrow>
                 trex_total_supply seized_suite + holding_amount ?c \<le> uint256_limit"
    by (simp add: CMD)
  note R = adapter_supply_applies[OF LIVE AD REKEY O B F P T LIMIT control_upstream_movement_ok, of "holding_receipt_witness 31"]
  have K: "holding_success_state (unit_view seized_adapter seized_suite) ?c (holding_receipt_witness 31) =
           profile_rekey_done"
    by (simp add: seized_view profile_rekey_done_def rekey_control_request_def)
  have S: "mirrored_all profile_rekey_done (supply_touched ?c) (supply_upstream ?c seized_suite) = rekeyed_suite"
    by (auto simp: CMD mirrored_def supply_upstream_def Let_def U8_locally_active rekeyed_suite_def
        seized_suite_def control_suite_def done_kernel_fields move_balance_def fun_eq_iff)
  have A: "settled_adapter profile_rekey_done (supply_touched ?c) seized_adapter (supply_upstream ?c seized_suite) =
           rekeyed_adapter"
    unfolding settled_adapter_def S
    by (auto simp: CMD rekeyed_adapter_def rekeyed_suite_def seized_adapter_def control_adapter_def
        control_suite_def fun_eq_iff)
  show ?thesis by (rule R[unfolded K S A])
qed

lemma rekeyed_view: "unit_view rekeyed_adapter rekeyed_suite = profile_rekey_done"
  using adapter_supply_refines_kernel(2)[OF rekey_control_applies]
  by (simp add: seized_view profile_rekey_done_def rekey_control_request_def)

definition released_suite :: trex_suite where
  "released_suite =
     control_suite\<lparr>sx_balance := (\<lambda>a. if a = 3 then 2 else 0), sx_revoked := (\<lambda>a. a = 1)\<rparr>"

definition released_adapter :: adapter_state where
  "released_adapter = rekeyed_adapter\<lparr>ad_kernel := profile_rekey_released\<rparr>"

theorem release_control_applies:
  "adapter_reversal control_unit control_env 1 1 (v3_release 3)
     (sc_reversal_witness profile_rekey_done (v3_release 3)) (rekeyed_adapter, rekeyed_suite) =
   Some (released_adapter, released_suite)"
proof -
  let ?c = "v3_release 3"
  let ?w = "sc_reversal_witness profile_rekey_done (v3_release 3)"
  have KERNEL: "ad_kernel rekeyed_adapter = profile_rekey_done" by (simp add: rekeyed_adapter_def)
  have KIND: "reversal_kind ?c = TRUST_RELEASE" "reversal_destination ?c = 3"
    by (simp_all add: v3_release_def sc_reverse_def)
  have ORIGINAL: "reversal_original profile_rekey_done ?c \<noteq> None"
      "abstract_case (the (reversal_original profile_rekey_done ?c)) = 1"
    by (simp_all add: profile_rekey_compute record_at_def)
  have CUSTODY: "custody_records profile_rekey_done 1 \<noteq> None"
      "custody_amount (the (custody_records profile_rekey_done 1)) = 1"
      "custody_prior_holder (the (custody_records profile_rekey_done 1)) = 1"
    by (simp_all add: profile_rekey_compute)
  have MOVEMENT: "reversal_movement 2 profile_rekey_done ?c =
                  Some \<lparr>move_source = 2, move_destination = 3, move_amount = 1,
                        move_kind = Move_Forced\<rparr>"
    using ORIGINAL CUSTODY KIND
    by (auto simp: reversal_movement_def release_effective_destination_def)
  have TOUCHED: "reversal_touched 2 profile_rekey_done ?c = [2, 3]"
    using ORIGINAL CUSTODY KIND
    by (auto simp: reversal_touched_def release_effective_destination_def)
  have LIVE: "unit_live control_unit rekeyed_suite"
    by (simp add: unit_live_def rekeyed_suite_def control_defs)
  have AD: "reversal_admitted (unit_view rekeyed_adapter rekeyed_suite) 1 1 ?c ?w"
    unfolding rekeyed_view
    by (simp add: reversal_control_admission profile_rekey_compute record_at_def)
  have J: "adapter_reversal_judgment control_unit rekeyed_adapter rekeyed_suite ?c"
    using ORIGINAL CUSTODY KIND
    by (auto simp: adapter_reversal_judgment_def KERNEL release_effective_destination_def
        storage_reads rekeyed_adapter_def seized_adapter_def rekeyed_suite_def control_suite_def)
  have O: "list_all (adapter_owned rekeyed_adapter rekeyed_suite)
             (reversal_touched (unit_adapter control_unit) (unit_view rekeyed_adapter rekeyed_suite) ?c)"
    unfolding rekeyed_view
    by (simp add: control_unit_def TOUCHED adapter_owned_def rekeyed_adapter_def seized_adapter_def
        control_adapter_def rekeyed_suite_def control_suite_def done_kernel_fields)
  have B: "ad_recorded rekeyed_adapter = None"
    by (simp add: rekeyed_adapter_def seized_adapter_def control_adapter_def)
  have F: "unit_adapter control_unit \<in> sx_members rekeyed_suite Perm_Partial_Freezer"
      "unit_adapter control_unit \<in> sx_members rekeyed_suite Perm_Address_Freezer"
    by (simp_all add: rekeyed_suite_def control_defs)
  have REL: "reversal_kind ?c = TRUST_RELEASE \<longrightarrow>
               \<not> sx_paused rekeyed_suite \<and>
               unit_adapter control_unit \<in> sx_members rekeyed_suite Perm_Forced_Transfer \<and>
               unit_adapter control_unit \<noteq> 0 \<and>
               unit_tracker_module control_unit \<in> sx_modules rekeyed_suite \<and>
               im_trackers_accept control_env \<and> im_upstream_movement_ok control_env \<and>
               (\<exists>m. reversal_movement (unit_adapter control_unit)
                      (unit_view rekeyed_adapter rekeyed_suite) ?c = Some m \<and>
                    move_destination m \<noteq> 0 \<and> trex_verified rekeyed_suite (move_destination m) \<and>
                    move_amount m \<le> sx_balance rekeyed_suite (unit_adapter control_unit))"
    unfolding rekeyed_view
    by (simp add: control_unit_def MOVEMENT storage_reads rekeyed_suite_def control_members_def
        control_suite_def control_env_def locked_permission_def pinned_holders_def)
  note R = adapter_reversal_applies[OF LIVE AD J O B F REL]
  have K: "reversal_success_state (unit_view rekeyed_adapter rekeyed_suite) ?c ?w = profile_rekey_released"
    by (simp add: rekeyed_view profile_rekey_released_def)
  have S: "mirrored_all profile_rekey_released
             (reversal_touched (unit_adapter control_unit) (unit_view rekeyed_adapter rekeyed_suite) ?c)
             (reversal_upstream (unit_adapter control_unit) (unit_view rekeyed_adapter rekeyed_suite)
                ?c rekeyed_suite) = released_suite"
    unfolding rekeyed_view
    by (auto simp: control_unit_def TOUCHED MOVEMENT KIND mirrored_def reversal_upstream_def
        released_suite_def rekeyed_suite_def control_suite_def released_kernel_fields move_balance_def
        fun_eq_iff)
  have A: "settled_adapter profile_rekey_released
             (reversal_touched (unit_adapter control_unit) (unit_view rekeyed_adapter rekeyed_suite) ?c)
             rekeyed_adapter
             (reversal_upstream (unit_adapter control_unit) (unit_view rekeyed_adapter rekeyed_suite)
                ?c rekeyed_suite) = released_adapter"
    unfolding settled_adapter_def S
    unfolding rekeyed_view
    by (auto simp: control_unit_def TOUCHED released_adapter_def released_suite_def rekeyed_adapter_def
        seized_adapter_def control_adapter_def control_suite_def fun_eq_iff)
  show ?thesis by (rule R[unfolded K S A])
qed

text \<open>A retired wallet keeps its attribution. The destination of a release must be verified,
  and an explicit destination must match the identity recorded at seizure.\<close>

theorem retired_holder_release_controls:
  "trex_identity_of rekeyed_suite 1 = ad_custody_identity rekeyed_adapter 1"
  "\<not> trex_verified rekeyed_suite 1"
  "trex_verified rekeyed_suite 3 \<and> trex_verified rekeyed_suite 4"
  "adapter_reversal control_unit control_env 1 1 (v3_release 3)
     (sc_reversal_witness profile_rekey_done (v3_release 3)) (rekeyed_adapter, rekeyed_suite) =
     Some (released_adapter, released_suite)"
  "adapter_reversal control_unit control_env 1 1 (v3_release 4)
     (sc_reversal_witness profile_rekey_done (v3_release 4)) (rekeyed_adapter, rekeyed_suite) = None"
  "adapter_reversal control_unit control_env 1 1 (v3_release 0)
     (sc_reversal_witness profile_rekey_done (v3_release 0)) (rekeyed_adapter, rekeyed_suite) = None"
proof -
  show "trex_identity_of rekeyed_suite 1 = ad_custody_identity rekeyed_adapter 1"
    by (simp add: storage_reads rekeyed_suite_def control_suite_def rekeyed_adapter_def seized_adapter_def)
  show "\<not> trex_verified rekeyed_suite 1"
    by (simp add: storage_reads rekeyed_suite_def control_suite_def)
  show "trex_verified rekeyed_suite 3 \<and> trex_verified rekeyed_suite 4"
    by (simp add: storage_reads rekeyed_suite_def control_suite_def)
  show "adapter_reversal control_unit control_env 1 1 (v3_release 3)
     (sc_reversal_witness profile_rekey_done (v3_release 3)) (rekeyed_adapter, rekeyed_suite) =
     Some (released_adapter, released_suite)"
    by (rule release_control_applies)
  have WRONG: "\<not> adapter_reversal_judgment control_unit rekeyed_adapter rekeyed_suite (v3_release 4)"
    by (simp add: adapter_reversal_judgment_def rekeyed_adapter_def seized_adapter_def
        release_effective_destination_def profile_rekey_compute record_at_def
        storage_reads rekeyed_suite_def control_suite_def)
  then show "adapter_reversal control_unit control_env 1 1 (v3_release 4)
     (sc_reversal_witness profile_rekey_done (v3_release 4)) (rekeyed_adapter, rekeyed_suite) = None"
    by (simp add: adapter_reversal_def Let_def)
  have RETIRED: "\<not> adapter_reversal_judgment control_unit rekeyed_adapter rekeyed_suite (v3_release 0)"
    by (simp add: adapter_reversal_judgment_def rekeyed_adapter_def
        release_effective_destination_def profile_rekey_compute record_at_def
        storage_reads rekeyed_suite_def control_suite_def)
  then show "adapter_reversal control_unit control_env 1 1 (v3_release 0)
     (sc_reversal_witness profile_rekey_done (v3_release 0)) (rekeyed_adapter, rekeyed_suite) = None"
    by (simp add: adapter_reversal_def Let_def)
qed

theorem retired_holder_release_consultation_passes:
  "consultation_applicable (adapter_answers control_unit control_env rekeyed_adapter rekeyed_suite)
     (release_consultation TRUST_IDENTITY (v3_release 3) (record_at profile_rekey_done 1)
       (the (custody_records profile_rekey_done 1)))"
proof -
  let ?query = "release_consultation TRUST_IDENTITY (v3_release 3) (record_at profile_rekey_done 1)
                 (the (custody_records profile_rekey_done 1))"
  have PAIR: "consultation_kind ?query = TRUST_IDENTITY \<and>
              holder_judgment_operation (consultation_operation ?query) \<and>
              consultation_subject ?query = 1 \<and>
              trex_identity_of rekeyed_suite (consultation_destination ?query) =
                 trex_identity_of rekeyed_suite 1 \<and>
              trex_verified rekeyed_suite (consultation_destination ?query)"
    by (simp add: release_consultation_def release_effective_destination_def reversal_operation_code_def
        holder_judgment_operation_def profile_rekey_compute record_at_def
        storage_reads rekeyed_suite_def control_suite_def)
  have COMPLETE: "identity_holder_judgment_keeps_retired (trex_identity_of rekeyed_suite)
                    (trex_verified rekeyed_suite)
                    (adapter_answers control_unit control_env rekeyed_adapter rekeyed_suite) 1"
    by (rule adapter_identity_judgment_keeps_retired)
  show ?thesis using COMPLETE PAIR
    unfolding identity_holder_judgment_keeps_retired_def by blast
qed

text \<open>The three steps as a run of the unit, and what the general theorems say of it.\<close>

definition custody_path_calls :: "unit_call list" where
  "custody_path_calls =
     [Unit_Forward control_env 1 1 obstruction_seize (obstruction_witness obstruction_seize),
      Unit_Holding control_env 9 1 rekey_control_request (holding_receipt_witness 31),
      Unit_Reversal control_env 1 1 (v3_release 3) (sc_reversal_witness profile_rekey_done (v3_release 3))]"

lemma custody_path_steps:
  "unit_step control_unit
     (Unit_Forward control_env 1 1 obstruction_seize (obstruction_witness obstruction_seize))
     (control_adapter, control_suite) = Some (seized_adapter, seized_suite)"
  "unit_step control_unit
     (Unit_Holding control_env 9 1 rekey_control_request (holding_receipt_witness 31))
     (seized_adapter, seized_suite) = Some (rekeyed_adapter, rekeyed_suite)"
  "unit_step control_unit
     (Unit_Reversal control_env 1 1 (v3_release 3) (sc_reversal_witness profile_rekey_done (v3_release 3)))
     (rekeyed_adapter, rekeyed_suite) = Some (released_adapter, released_suite)"
  unfolding unit_step_def
  by (simp_all only: prod.case unit_call.case seize_control_applies rekey_control_applies
      release_control_applies)

theorem custody_path_control_run:
  "unit_run control_unit (control_adapter, control_suite) custody_path_calls
     (released_adapter, released_suite)"
  unfolding custody_path_calls_def
  by (simp only: unit_run.simps custody_path_steps option.case)

theorem custody_path_control_values:
  "sx_balance released_suite 3 = 2 \<and> sx_balance released_suite 1 = 0 \<and>
   sx_balance released_suite 2 = 0 \<and> sx_native_supply released_suite = 2 \<and>
   sx_revoked released_suite 1 \<and> \<not> sx_revoked released_suite 3 \<and>
   ad_custody_identity seized_adapter 1 = 101 \<and> ad_custody_identity released_adapter 1 = 101 \<and>
   ad_recorded released_adapter = None \<and> ad_kernel released_adapter = profile_rekey_released \<and>
   sx_balance seized_suite 2 = 1 \<and> sx_balance rekeyed_suite 3 = 1"
  by (simp add: released_suite_def rekeyed_suite_def seized_suite_def control_suite_def
      released_adapter_def rekeyed_adapter_def seized_adapter_def control_adapter_def)

theorem custody_path_recorded_holder_is_stable:
  "ad_custody_identity released_adapter 1 = trex_identity_of released_suite 1 \<and>
   trex_identity_of released_suite 1 = trex_identity_of control_suite 1"
proof -
  have ATTRIBUTION: "trex_identity_of control_suite 1 = 101"
    by (simp add: storage_reads control_suite_def)
  have START: "trex_identity_of (snd (control_adapter, control_suite)) 1 \<noteq> 0"
    using ATTRIBUTION by simp
  have SAME: "trex_identity_of released_suite 1 = trex_identity_of control_suite 1"
    using sealed_run_keeps_registry_attribution[OF custody_path_control_run control_unit_is_sealed START]
    by simp
  show ?thesis using SAME ATTRIBUTION custody_path_control_values by simp
qed

theorem custody_path_control_keeps_seal_and_state_wf:
  "unit_sealed control_unit (released_adapter, released_suite) \<and>
   (\<exists>B D. {1} \<subseteq> B \<and> state_wf B D (unit_view released_adapter released_suite))"
proof -
  have W: "state_wf {1} {} (unit_view (fst (control_adapter, control_suite))
                                     (snd (control_adapter, control_suite)))"
    using control_start_state_wf by simp
  note R = sealed_run_preserves_state_wf[OF custody_path_control_run control_unit_is_sealed W]
  obtain B D where "{1} \<subseteq> B" "state_wf B D (unit_view released_adapter released_suite)"
    using R by auto
  then show ?thesis using R by blast
qed

lemma not_some_pair_is_none:
  assumes "\<And>first second. call \<noteq> Some (first, second)"
  shows "call = None"
  using assms by (cases call) auto

lemma control_live: "unit_live control_unit control_suite"
  by (simp add: unit_live_def control_defs)

theorem control_reports_full: "unit_reports_full control_unit control_suite"
  using control_live by (simp add: unit_reports_full_def control_unit_def)

theorem live_full_checks_every_proxy_and_beacon:
  assumes INDEX: "index < 5"
  shows "\<not> unit_reports_full control_unit
           (control_suite\<lparr>sx_proxy_code := (\<lambda>_. 88)(index := 89)\<rparr>)"
    and "\<not> unit_reports_full control_unit
           (control_suite\<lparr>sx_beacon_code := (\<lambda>_. 77)(index := 78)\<rparr>)"
    and "\<not> unit_reports_full control_unit
           (control_suite\<lparr>sx_beacon_owner := (\<lambda>_. 0)(index := 24)\<rparr>)"
proof -
  show "\<not> unit_reports_full control_unit
           (control_suite\<lparr>sx_proxy_code := (\<lambda>_. 88)(index := 89)\<rparr>)"
    by (rule full_refuses_each_changed_proxy_code[OF INDEX]) (simp add: control_unit_def)
  show "\<not> unit_reports_full control_unit
           (control_suite\<lparr>sx_beacon_code := (\<lambda>_. 77)(index := 78)\<rparr>)"
    by (rule full_refuses_each_changed_beacon[OF INDEX]) (simp add: control_unit_def)
  show "\<not> unit_reports_full control_unit
           (control_suite\<lparr>sx_beacon_owner := (\<lambda>_. 0)(index := 24)\<rparr>)"
    by (rule full_refuses_each_changed_beacon[OF INDEX]) simp
qed

theorem live_full_checks_both_links_and_modules:
  "\<not> unit_reports_full control_unit (control_suite\<lparr>sx_compliance := 28\<rparr>)"
  "\<not> unit_reports_full control_unit (control_suite\<lparr>sx_registry := 28\<rparr>)"
  "\<not> unit_reports_full control_unit (control_suite\<lparr>sx_modules := {21}\<rparr>)"
  "\<not> unit_reports_full control_unit (control_suite\<lparr>sx_modules := {22}\<rparr>)"
  by (simp_all add: unit_reports_full_def unit_live_def control_defs)

lemma control_boundary: "ad_recorded control_adapter = None"
  by (simp add: control_adapter_def)

lemma control_freezer:
  "unit_adapter control_unit \<in> sx_members control_suite Perm_Partial_Freezer"
  "unit_adapter control_unit \<in> sx_members control_suite Perm_Address_Freezer"
  by (simp_all add: control_defs)

section \<open>Applied controls: FREEZE above the balance, ISSUE, an ordinary transfer, resynchronisation, REDEEM\<close>

definition freeze_control_command :: trust_forward_command where
  "freeze_control_command = sc_freeze 42 3"

definition frozen_kernel :: trust_compositional_state where
  "frozen_kernel =
     forward_success_state rekey_initial freeze_control_command
       (obstruction_witness freeze_control_command)"

definition frozen_suite :: trex_suite where
  "frozen_suite = control_suite\<lparr>sx_frozen := (\<lambda>a. if a = 1 then 2 else 0)\<rparr>"

definition frozen_adapter :: adapter_state where
  "frozen_adapter =
     control_adapter\<lparr>ad_kernel := frozen_kernel, ad_applied := (\<lambda>a. if a = 1 then 2 else 0)\<rparr>"

theorem freeze_control_admitted:
  "forward_admitted rekey_initial 1 1 freeze_control_command
     (obstruction_witness freeze_control_command)"
  by (simp add: forward_overlay_admission freeze_control_command_def profile_rekey_compute)

lemma frozen_kernel_fields:
  "restriction_flags frozen_kernel = (\<lambda>_. False)"
  "frozen_targets frozen_kernel = (\<lambda>a. if a = 1 then 3 else 0)"
  "custody_backing frozen_kernel = (\<lambda>_. 0)"
  by (simp_all add: frozen_kernel_def freeze_control_command_def profile_rekey_compute fun_eq_iff)

theorem freeze_control_applies:
  "adapter_forward control_unit control_env 1 1 freeze_control_command
     (obstruction_witness freeze_control_command) (control_adapter, control_suite) =
   Some (frozen_adapter, frozen_suite)"
proof -
  let ?c = freeze_control_command
  let ?w = "obstruction_witness freeze_control_command"
  have CMD: "forward_action ?c = Legal_Freeze" "forward_subject ?c = 1"
    by (simp_all add: freeze_control_command_def sc_freeze_def obstruction_freeze_def
        obstruction_seize_def)
  have SHAPE: "\<not> forward_moves (forward_action ?c)" "forward_touched ?c = [1]"
    by (simp_all add: forward_moves_def forward_touched_def CMD)
  have AD: "forward_admitted (unit_view control_adapter control_suite) 1 1 ?c ?w"
    unfolding control_view by (rule freeze_control_admitted)
  have N: "forward_action ?c = Legal_Seize \<longrightarrow> forward_custodian ?c = unit_adapter control_unit"
    by (simp add: CMD)
  have J: "adapter_forward_judgment control_unit control_adapter control_suite ?c"
    by (simp add: adapter_forward_judgment_def CMD)
  have O: "list_all (adapter_owned control_adapter control_suite) (forward_touched ?c)"
    by (simp add: SHAPE adapter_owned_def control_adapter_def control_suite_def initial_kernel_fields)
  have M: "forward_moves (forward_action ?c) \<longrightarrow>
             \<not> sx_paused control_suite \<and>
             unit_adapter control_unit \<in> sx_members control_suite Perm_Forced_Transfer \<and>
             forward_source ?c \<noteq> 0 \<and> forward_target ?c \<noteq> 0 \<and>
             trex_verified control_suite (forward_target ?c) \<and>
             forward_amount ?c \<le> sx_balance control_suite (forward_source ?c) \<and>
             unit_tracker_module control_unit \<in> sx_modules control_suite \<and>
             im_trackers_accept control_env \<and> im_upstream_movement_ok control_env"
    using SHAPE by simp
  note R = adapter_forward_applies[OF control_live AD N J O control_boundary control_freezer M]
  have K: "forward_success_state (unit_view control_adapter control_suite) ?c ?w = frozen_kernel"
    by (simp add: control_view frozen_kernel_def)
  have UP: "forward_upstream ?c control_suite = control_suite"
    using SHAPE by (simp add: forward_upstream_def)
  have S: "mirrored_all frozen_kernel (forward_touched ?c) (forward_upstream ?c control_suite) =
           frozen_suite"
    unfolding UP
    by (auto simp: SHAPE mirrored_def frozen_suite_def control_suite_def frozen_kernel_fields
        fun_eq_iff)
  have A: "settled_adapter frozen_kernel (forward_touched ?c)
             (control_adapter\<lparr>ad_custody_identity :=
                forward_custody_identity control_adapter control_suite ?c\<rparr>)
             (forward_upstream ?c control_suite) = frozen_adapter"
    unfolding settled_adapter_def S
    by (auto simp: SHAPE CMD forward_custody_identity_def frozen_adapter_def frozen_suite_def
        control_adapter_def control_suite_def fun_eq_iff)
  show ?thesis by (rule R[unfolded K S A])
qed

lemma frozen_view: "unit_view frozen_adapter frozen_suite = frozen_kernel"
  using adapter_forward_refines_kernel(2)[OF freeze_control_applies]
  by (simp add: control_view frozen_kernel_def)

definition issue_control_request :: trust_holding_command where
  "issue_control_request = profile_holding_request 43 TRUST_ISSUE 4 3"

definition issued_kernel :: trust_compositional_state where
  "issued_kernel =
     holding_success_state frozen_kernel issue_control_request (holding_receipt_witness 43)"

definition issued_suite :: trex_suite where
  "issued_suite =
     frozen_suite\<lparr>sx_balance := (\<lambda>a. if a = 1 then 2 else if a = 4 then 3 else 0),
                  sx_native_supply := 5\<rparr>"

definition issued_adapter :: adapter_state where
  "issued_adapter = frozen_adapter\<lparr>ad_kernel := issued_kernel\<rparr>"

lemma issued_kernel_fields:
  "restriction_flags issued_kernel = (\<lambda>_. False)"
  "frozen_targets issued_kernel = (\<lambda>a. if a = 1 then 3 else 0)"
  "custody_backing issued_kernel = (\<lambda>_. 0)"
  using holding_success_regulatory_frame[of frozen_kernel issue_control_request
      "holding_receipt_witness 43"]
  by (simp_all add: issued_kernel_def frozen_kernel_fields)

lemmas profile_rule_evaluation = U7_can_transfer U7_amount_within U7_limit_min unit_hooks_def
  trust_rule_limit_def trust_tracker_def unit_view_fields

theorem issue_control_applies:
  "adapter_supply control_unit control_env 9 1 issue_control_request (holding_receipt_witness 43)
     (frozen_adapter, frozen_suite) = Some (issued_adapter, issued_suite)"
proof -
  let ?c = issue_control_request
  have CMD: "holding_operation ?c = TRUST_ISSUE" "holding_account ?c = 4" "holding_amount ?c = 3"
      "supply_touched ?c = [4]"
    by (simp_all add: issue_control_request_def profile_request_compute supply_touched_def)
  have LIVE: "unit_live control_unit frozen_suite"
    by (simp add: unit_live_def frozen_suite_def control_defs)
  have AD: "holding_admitted (unit_adapter control_unit) (adapter_answers control_unit control_env frozen_adapter frozen_suite)
              (unit_view frozen_adapter frozen_suite) 9 1 ?c"
    unfolding frozen_view
    by (simp add: profile_supply_admission profile_rule_evaluation storage_reads frozen_suite_def
        frozen_adapter_def control_defs issue_control_request_def frozen_kernel_def
        freeze_control_command_def profile_rekey_compute)
  have REKEY: "holding_operation ?c = TRUST_REKEY \<longrightarrow>
                 holding_account ?c \<noteq> unit_adapter control_unit \<and> \<not> sx_paused frozen_suite \<and>
                 (trex_locally_active frozen_suite (holding_account ?c) \<longrightarrow> sx_token frozen_suite \<in> sx_members frozen_suite Perm_Registry_Agent)"
    by (simp add: CMD)
  have O: "list_all (adapter_owned frozen_adapter frozen_suite) (supply_touched ?c)"
    by (simp add: CMD adapter_owned_def frozen_adapter_def frozen_suite_def control_adapter_def
        control_suite_def frozen_kernel_fields)
  have B: "ad_recorded frozen_adapter = None" by (simp add: frozen_adapter_def control_adapter_def)
  have F: "unit_adapter control_unit \<in> sx_members frozen_suite Perm_Partial_Freezer"
      "unit_adapter control_unit \<in> sx_members frozen_suite Perm_Address_Freezer"
    by (simp_all add: frozen_suite_def control_defs)
  have P: "unit_adapter control_unit \<in> sx_members frozen_suite
             (case holding_operation ?c of
                TRUST_ISSUE \<Rightarrow> Perm_Minter | TRUST_REDEEM \<Rightarrow> Perm_Burner
              | TRUST_REKEY \<Rightarrow> Perm_Recovery)"
    by (simp add: CMD frozen_suite_def control_defs)
  have T: "unit_tracker_module control_unit \<in> sx_modules frozen_suite" "im_trackers_accept control_env"
    by (simp_all add: frozen_suite_def control_defs)
  have LIMIT: "holding_operation ?c = TRUST_ISSUE \<Longrightarrow>
                 trex_total_supply frozen_suite + holding_amount ?c \<le> uint256_limit"
    by (simp add: CMD U12_reported_total_supply frozen_suite_def control_defs uint256_limit_def)
  note R = adapter_supply_applies[OF LIVE AD REKEY O B F P T LIMIT control_upstream_movement_ok, of "holding_receipt_witness 43"]
  have K: "holding_success_state (unit_view frozen_adapter frozen_suite) ?c (holding_receipt_witness 43) =
           issued_kernel"
    by (simp add: frozen_view issued_kernel_def)
  have S: "mirrored_all issued_kernel (supply_touched ?c) (supply_upstream ?c frozen_suite) =
           issued_suite"
    by (auto simp: CMD mirrored_def supply_upstream_def Let_def issued_suite_def frozen_suite_def
        control_suite_def issued_kernel_fields fun_eq_iff)
  have A: "settled_adapter issued_kernel (supply_touched ?c) frozen_adapter
             (supply_upstream ?c frozen_suite) = issued_adapter"
    unfolding settled_adapter_def S
    by (auto simp: CMD issued_adapter_def issued_suite_def frozen_adapter_def frozen_suite_def
        control_adapter_def control_suite_def fun_eq_iff)
  show ?thesis by (rule R[unfolded K S A])
qed

text \<open>A small admitted ISSUE keeps the same request, witness and start state across an
  upstream refusal and a retry. The rule and tracker answers stay available throughout.\<close>

theorem upstream_issue_refusal_rolls_back_then_retries:
  "let failed_env = control_env\<lparr>im_upstream_movement_ok := False\<rparr>;
       failed = Unit_Holding failed_env 9 1 issue_control_request (holding_receipt_witness 43);
       retry = Unit_Holding control_env 9 1 issue_control_request (holding_receipt_witness 43);
       start = (frozen_adapter, frozen_suite);
       after_failure = unit_transaction_state control_unit [failed] start
   in im_trackers_accept failed_env \<and>
      holding_admitted (unit_adapter control_unit)
        (adapter_answers control_unit failed_env frozen_adapter frozen_suite)
        (unit_view frozen_adapter frozen_suite) 9 1 issue_control_request \<and>
      unit_atomic_steps control_unit [failed] start = None \<and>
      after_failure = start \<and>
      unit_atomic_steps control_unit [retry] after_failure = Some (issued_adapter, issued_suite)"
proof -
  let ?failed_env = "control_env\<lparr>im_upstream_movement_ok := False\<rparr>"
  let ?witness = "holding_receipt_witness 43"
  let ?failed = "Unit_Holding ?failed_env 9 1 issue_control_request ?witness"
  let ?retry = "Unit_Holding control_env 9 1 issue_control_request ?witness"
  let ?start = "(frozen_adapter, frozen_suite)"
  have TRACKER: "im_trackers_accept ?failed_env" by (simp add: control_env_def)
  have ANSWERS: "adapter_answers control_unit ?failed_env frozen_adapter frozen_suite =
                 adapter_answers control_unit control_env frozen_adapter frozen_suite"
    by (rule ext)
       (simp add: adapter_answers_def Let_def U7_can_transfer unit_hooks_def
          split: trust_binding_kind.splits)
  have ADMITTED: "holding_admitted (unit_adapter control_unit)
                     (adapter_answers control_unit ?failed_env frozen_adapter frozen_suite)
                     (unit_view frozen_adapter frozen_suite) 9 1 issue_control_request"
    using adapter_supply_refines_kernel(1)[OF issue_control_applies] by (simp only: ANSWERS)
  have REFUSED: "adapter_supply control_unit ?failed_env 9 1 issue_control_request ?witness ?start = None"
    by (rule adapter_supply_refuses_upstream_movement_failure) simp
  have FAILED_STEP: "unit_step control_unit ?failed ?start = None"
    unfolding unit_step_def by (simp only: prod.case unit_call.case REFUSED)
  have REJECTED: "unit_atomic_steps control_unit [?failed] ?start = None"
    by (simp only: unit_atomic_steps.simps FAILED_STEP option.case)
  have ROLLED_BACK: "unit_transaction_state control_unit [?failed] ?start = ?start"
    by (rule rejected_unit_transaction_is_full_state_stutter[OF REJECTED])
  have RETRY_STEP: "unit_step control_unit ?retry ?start = Some (issued_adapter, issued_suite)"
    unfolding unit_step_def by (simp only: prod.case unit_call.case issue_control_applies)
  have RETRIED: "unit_atomic_steps control_unit [?retry]
                   (unit_transaction_state control_unit [?failed] ?start) = Some (issued_adapter, issued_suite)"
    by (simp only: ROLLED_BACK unit_atomic_steps.simps RETRY_STEP option.case)
  show ?thesis unfolding Let_def using TRACKER ADMITTED REJECTED ROLLED_BACK RETRIED by blast
qed

text \<open>Use the same ISSUE body for the admitted request and the three domain and identifier
  controls. The first alternative completes a request in another domain, the second clears
  the identifier, and the third completes the request for another endpoint.\<close>

theorem holding_domain_and_identifier_controls:
  "adapter_supply control_unit control_env 9 1
     (complete_holding_request (unit_adapter control_unit) 1
       ((holding_request_body 43 TRUST_ISSUE 4 3)\<lparr>holding_domain := 0\<rparr>))
     (holding_receipt_witness 43) (frozen_adapter, frozen_suite) = None"
  "adapter_supply control_unit control_env 9 1
     (issue_control_request\<lparr>holding_operation_id := 0\<rparr>)
     (holding_receipt_witness 43) (frozen_adapter, frozen_suite) = None"
  "adapter_supply control_unit control_env 9 1
     (complete_holding_request control_endpoint 1 (holding_request_body 43 TRUST_ISSUE 4 3))
     (holding_receipt_witness 43) (frozen_adapter, frozen_suite) = None"
proof -
  show "adapter_supply control_unit control_env 9 1
     (complete_holding_request (unit_adapter control_unit) 1
       ((holding_request_body 43 TRUST_ISSUE 4 3)\<lparr>holding_domain := 0\<rparr>))
     (holding_receipt_witness 43) (frozen_adapter, frozen_suite) = None"
    by (rule unadmitted_control_holding_is_refused,
        rule holding_with_another_domain_is_not_admitted)
       (simp add: complete_holding_request_def holding_request_body_def trust_domain_v3_def)
  show "adapter_supply control_unit control_env 9 1
     (issue_control_request\<lparr>holding_operation_id := 0\<rparr>)
     (holding_receipt_witness 43) (frozen_adapter, frozen_suite) = None"
    by (rule unadmitted_control_holding_is_refused,
        rule holding_with_an_identifier_not_derived_is_not_admitted)
       (simp add: derived_identifier_is_not_zero)
  show "adapter_supply control_unit control_env 9 1
     (complete_holding_request control_endpoint 1 (holding_request_body 43 TRUST_ISSUE 4 3))
     (holding_receipt_witness 43) (frozen_adapter, frozen_suite) = None"
    by (rule unadmitted_control_holding_is_refused,
        rule request_completed_for_another_endpoint_is_not_admitted)
       (simp add: control_endpoint_def control_unit_def)
qed

lemma issued_view: "unit_view issued_adapter issued_suite = issued_kernel"
  using adapter_supply_refines_kernel(2)[OF issue_control_applies]
  by (simp add: frozen_view issued_kernel_def)

text \<open>Account 4 sends two tokens to account 1, whose frozen target of 3 is above the 2 it
  held when the FREEZE was applied.  The transfer needs no command.\<close>

definition funded_suite :: trex_suite where
  "funded_suite =
     issued_suite\<lparr>sx_balance := (\<lambda>a. if a = 1 then 4 else if a = 4 then 1 else 0)\<rparr>"

lemmas chain_suites = funded_suite_def issued_suite_def frozen_suite_def control_suite_def
lemmas chain_adapters = issued_adapter_def frozen_adapter_def control_adapter_def

theorem transfer_control_applies:
  "trex_transfer (unit_hooks control_unit control_env) 4 1 2 issued_suite issued_adapter =
   Some (funded_suite, issued_adapter)"
  by (auto simp: U5_ordinary_transfer profile_rule_evaluation Let_def storage_reads chain_suites
      chain_adapters control_unit_def control_env_def issued_kernel_fields move_balance_def
      fun_eq_iff)

text \<open>After the deposit the token still carries the frozen amount of 2 that the adapter wrote
  at the FREEZE, so the token alone would let account 1 send 2.  The rule module answers with
  the ordinary capacity 1.  The same call passes with an amount of 1, and passes with an
  amount of 2 on a token whose compliance contract does not bind the rule module.\<close>

theorem rule_module_refusal_controls:
  "sx_balance funded_suite 1 - sx_frozen funded_suite 1 = 2"
  "trust_rule_limit (unit_view issued_adapter funded_suite)
     \<lparr>move_source = 1, move_destination = 4, move_amount = 2, move_kind = Move_Transfer\<rparr> = Some 1"
  "trex_transfer (unit_hooks control_unit control_env) 1 4 2 funded_suite issued_adapter = None"
  "\<exists>s'. trex_transfer (unit_hooks control_unit control_env) 1 4 1 funded_suite issued_adapter =
          Some (s', issued_adapter)"
  "\<exists>s'. trex_transfer (unit_hooks control_unit control_env) 1 4 2
          (funded_suite\<lparr>sx_modules := {22}\<rparr>) issued_adapter = Some (s', issued_adapter)"
proof -
  show "sx_balance funded_suite 1 - sx_frozen funded_suite 1 = 2" by (simp add: chain_suites)
  show "trust_rule_limit (unit_view issued_adapter funded_suite)
     \<lparr>move_source = 1, move_destination = 4, move_amount = 2, move_kind = Move_Transfer\<rparr> = Some 1"
    by (simp add: trust_rule_limit_def unit_view_fields Let_def chain_suites chain_adapters
        issued_kernel_fields ordinary_available_def required_floor_def own_frozen_floor_def
        own_physical_def)
  show "trex_transfer (unit_hooks control_unit control_env) 1 4 2 funded_suite issued_adapter = None"
    by (rule not_some_pair_is_none)
       (simp add: U5_ordinary_transfer profile_rule_evaluation Let_def storage_reads chain_suites
          chain_adapters control_unit_def control_env_def issued_kernel_fields ordinary_available_def
          required_floor_def own_frozen_floor_def own_physical_def)
  show "\<exists>s'. trex_transfer (unit_hooks control_unit control_env) 1 4 1 funded_suite issued_adapter =
          Some (s', issued_adapter)"
    by (simp add: U5_ordinary_transfer profile_rule_evaluation Let_def storage_reads chain_suites
        chain_adapters control_unit_def control_env_def issued_kernel_fields ordinary_available_def
        required_floor_def own_frozen_floor_def own_physical_def)
  show "\<exists>s'. trex_transfer (unit_hooks control_unit control_env) 1 4 2
          (funded_suite\<lparr>sx_modules := {22}\<rparr>) issued_adapter = Some (s', issued_adapter)"
    by (simp add: U5_ordinary_transfer profile_rule_evaluation Let_def storage_reads chain_suites
        chain_adapters control_unit_def control_env_def issued_kernel_fields)
qed

text \<open>Any account resynchronises account 1: the upstream frozen amount becomes the frozen
  target 3, and the token itself then leaves a free balance of 1.\<close>

definition resynced_suite :: trex_suite where
  "resynced_suite = funded_suite\<lparr>sx_frozen := (\<lambda>a. if a = 1 then 3 else 0)\<rparr>"

definition resynced_adapter :: adapter_state where
  "resynced_adapter = issued_adapter\<lparr>ad_applied := (\<lambda>a. if a = 1 then 3 else 0)\<rparr>"

theorem resync_control_applies:
  "adapter_resync control_unit 1 (issued_adapter, funded_suite) =
   Some (resynced_adapter, resynced_suite)"
proof -
  have PERM: "unit_adapter control_unit \<in> sx_members funded_suite Perm_Partial_Freezer"
    by (simp add: chain_suites control_defs)
  have S: "frozen_mirrored (ad_kernel issued_adapter) 1 funded_suite = resynced_suite"
    by (auto simp: frozen_mirrored_def resynced_suite_def chain_suites chain_adapters
        issued_kernel_fields fun_eq_iff)
  have W: "adapter_frozen_write (unit_adapter control_unit) (ad_kernel issued_adapter) 1 funded_suite =
           Some resynced_suite"
    using adapter_frozen_write_succeeds[OF PERM, of "ad_kernel issued_adapter" 1] unfolding S .
  have LIVE: "unit_live control_unit funded_suite"
    by (simp add: unit_live_def chain_suites control_defs)
  have OWN: "adapter_owned issued_adapter funded_suite 1"
    by (simp add: adapter_owned_def chain_suites chain_adapters issued_kernel_fields)
  have B: "ad_recorded issued_adapter = None"
    by (simp add: chain_adapters)
  have GUARD: "(\<not> unit_live control_unit funded_suite \<or>
                \<not> adapter_owned issued_adapter funded_suite 1 \<or>
                ad_recorded issued_adapter \<noteq> None) = False"
    using LIVE OWN B by simp
  have A: "issued_adapter\<lparr>ad_applied := (ad_applied issued_adapter)(1 := sx_frozen resynced_suite 1)\<rparr> =
           resynced_adapter"
    by (auto simp: resynced_adapter_def resynced_suite_def chain_suites chain_adapters fun_eq_iff)
  show ?thesis
    unfolding adapter_resync_def prod.case
    by (simp only: GUARD if_False W option.case A)
qed

theorem resync_control_values:
  "sx_frozen funded_suite 1 = 2 \<and> sx_frozen resynced_suite 1 = 3 \<and>
   frozen_targets (ad_kernel resynced_adapter) 1 = 3 \<and> sx_balance resynced_suite 1 = 4 \<and>
   sx_balance resynced_suite 1 - sx_frozen resynced_suite 1 = 1 \<and>
   ad_applied resynced_adapter 1 = 3 \<and> ad_kernel resynced_adapter = ad_kernel issued_adapter"
  by (simp add: resynced_suite_def resynced_adapter_def chain_suites chain_adapters
      issued_kernel_fields)

text \<open>The same call on a state in which another party changed the upstream frozen amount of
  the account reverts.  No such party exists in a sealed unit.\<close>

theorem resync_of_an_unowned_account_control_refused:
  "adapter_resync control_unit 1
     (issued_adapter, funded_suite\<lparr>sx_frozen := (\<lambda>a. if a = 1 then 1 else 0)\<rparr>) = None"
  "adapter_resync control_unit 1
     (issued_adapter, funded_suite\<lparr>sx_address_frozen := (\<lambda>a. a = 1)\<rparr>) = None"
  by (simp_all add: adapter_resync_def adapter_owned_def chain_suites chain_adapters issued_kernel_fields)

definition deposit_path_calls :: "unit_call list" where
  "deposit_path_calls =
     [Unit_Forward control_env 1 1 freeze_control_command
        (obstruction_witness freeze_control_command),
      Unit_Holding control_env 9 1 issue_control_request (holding_receipt_witness 43),
      Unit_Transfer control_env 4 1 2,
      Unit_Resync 1]"

lemma deposit_path_steps:
  "unit_step control_unit
     (Unit_Forward control_env 1 1 freeze_control_command
        (obstruction_witness freeze_control_command))
     (control_adapter, control_suite) = Some (frozen_adapter, frozen_suite)"
  "unit_step control_unit
     (Unit_Holding control_env 9 1 issue_control_request (holding_receipt_witness 43))
     (frozen_adapter, frozen_suite) = Some (issued_adapter, issued_suite)"
  "unit_step control_unit (Unit_Transfer control_env 4 1 2) (issued_adapter, issued_suite) =
     Some (issued_adapter, funded_suite)"
  "unit_step control_unit (Unit_Resync 1) (issued_adapter, funded_suite) =
     Some (resynced_adapter, resynced_suite)"
  unfolding unit_step_def
  by (simp_all only: prod.case unit_call.case freeze_control_applies issue_control_applies
      transfer_control_applies resync_control_applies option.map swap_simp)

theorem deposit_path_control_run:
  "unit_run control_unit (control_adapter, control_suite) deposit_path_calls
     (resynced_adapter, resynced_suite)"
  unfolding deposit_path_calls_def
  by (simp only: unit_run.simps deposit_path_steps option.case)

theorem deposit_path_control_keeps_seal_and_state_wf:
  "unit_sealed control_unit (resynced_adapter, resynced_suite) \<and>
   (\<exists>B D. {1} \<subseteq> B \<and> state_wf B D (unit_view resynced_adapter resynced_suite))"
proof -
  have W: "state_wf {1} {} (unit_view (fst (control_adapter, control_suite))
                                     (snd (control_adapter, control_suite)))"
    using control_start_state_wf by simp
  note R = sealed_run_preserves_state_wf[OF deposit_path_control_run control_unit_is_sealed W]
  obtain B D where "{1} \<subseteq> B" "state_wf B D (unit_view resynced_adapter resynced_suite)"
    using R by auto
  then show ?thesis using R by blast
qed

theorem deposit_path_control_keeps_mirror_ownership:
  "mirror_upper_bound resynced_adapter resynced_suite \<and>
   (\<forall>wallet. adapter_owned resynced_adapter resynced_suite wallet)"
proof -
  have UPPER: "mirror_upper_bound (fst (control_adapter, control_suite)) (snd (control_adapter, control_suite))"
    by (simp add: mirror_upper_bound_def control_adapter_def)
  have OWNED: "\<forall>wallet. adapter_owned (fst (control_adapter, control_suite)) (snd (control_adapter, control_suite)) wallet"
    by (simp add: adapter_owned_def control_adapter_def control_suite_def initial_kernel_fields)
  show ?thesis
    using sealed_run_preserves_mirror[OF deposit_path_control_run control_unit_is_sealed UPPER OWNED]
    by simp
qed

text \<open>REDEEM of one token of account 4, from the state after the ISSUE.\<close>

definition redeem_control_request :: trust_holding_command where
  "redeem_control_request = profile_holding_request 44 TRUST_REDEEM 4 1"

theorem redeem_control_applies:
  "\<exists>ad' s'. adapter_supply control_unit control_env 9 1 redeem_control_request
               (holding_receipt_witness 44) (issued_adapter, issued_suite) = Some (ad', s') \<and>
             sx_balance s' 4 = 2 \<and> sx_native_supply s' = 4 \<and> sx_balance s' 1 = 2 \<and>
             sx_frozen s' 1 = 2 \<and> ad_recorded ad' = None"
proof -
  let ?c = redeem_control_request
  have CMD: "holding_operation ?c = TRUST_REDEEM" "holding_account ?c = 4" "holding_amount ?c = 1"
      "supply_touched ?c = [4]"
    by (simp_all add: redeem_control_request_def profile_request_compute supply_touched_def)
  have LIVE: "unit_live control_unit issued_suite"
    by (simp add: unit_live_def chain_suites control_defs)
  have AD: "holding_admitted (unit_adapter control_unit) (adapter_answers control_unit control_env issued_adapter issued_suite)
              (unit_view issued_adapter issued_suite) 9 1 ?c"
    unfolding issued_view
    by (simp add: profile_supply_admission redeem_control_request_def issued_kernel_def
        issue_control_request_def frozen_kernel_def freeze_control_command_def profile_rekey_compute)
  have REKEY: "holding_operation ?c = TRUST_REKEY \<longrightarrow>
                 holding_account ?c \<noteq> unit_adapter control_unit \<and> \<not> sx_paused issued_suite \<and>
                 (trex_locally_active issued_suite (holding_account ?c) \<longrightarrow> sx_token issued_suite \<in> sx_members issued_suite Perm_Registry_Agent)"
    by (simp add: CMD)
  have O: "list_all (adapter_owned issued_adapter issued_suite) (supply_touched ?c)"
    by (simp add: CMD adapter_owned_def chain_suites chain_adapters issued_kernel_fields)
  have B: "ad_recorded issued_adapter = None" by (simp add: chain_adapters)
  have F: "unit_adapter control_unit \<in> sx_members issued_suite Perm_Partial_Freezer"
      "unit_adapter control_unit \<in> sx_members issued_suite Perm_Address_Freezer"
    by (simp_all add: chain_suites control_defs)
  have P: "unit_adapter control_unit \<in> sx_members issued_suite
             (case holding_operation ?c of
                TRUST_ISSUE \<Rightarrow> Perm_Minter | TRUST_REDEEM \<Rightarrow> Perm_Burner
              | TRUST_REKEY \<Rightarrow> Perm_Recovery)"
    by (simp add: CMD chain_suites control_defs)
  have T: "unit_tracker_module control_unit \<in> sx_modules issued_suite" "im_trackers_accept control_env"
    by (simp_all add: chain_suites control_defs)
  have LIMIT: "holding_operation ?c = TRUST_ISSUE \<Longrightarrow>
                 trex_total_supply issued_suite + holding_amount ?c \<le> uint256_limit"
    by (simp add: CMD)
  note R = adapter_supply_applies[OF LIVE AD REKEY O B F P T LIMIT control_upstream_movement_ok, of "holding_receipt_witness 44"]
  let ?k = "holding_success_state (unit_view issued_adapter issued_suite) ?c (holding_receipt_witness 44)"
  let ?s' = "mirrored_all ?k (supply_touched ?c) (supply_upstream ?c issued_suite)"
  have FRAME: "frozen_targets ?k = frozen_targets issued_kernel"
      "restriction_flags ?k = restriction_flags issued_kernel"
    using holding_success_regulatory_frame[of issued_kernel ?c "holding_receipt_witness 44"]
    by (simp_all add: issued_view)
  have VALUES: "sx_balance ?s' 4 = 2 \<and> sx_native_supply ?s' = 4 \<and> sx_balance ?s' 1 = 2 \<and>
                sx_frozen ?s' 1 = 2"
    by (simp add: CMD mirrored_def supply_upstream_def Let_def FRAME issued_kernel_fields chain_suites)
  have REC: "ad_recorded (settled_adapter ?k (supply_touched ?c) issued_adapter
                            (supply_upstream ?c issued_suite)) = None"
    by (simp add: settled_adapter_def chain_adapters)
  show ?thesis using R VALUES REC by blast
qed

section \<open>Custody stays in custody\<close>

text \<open>After the SEIZE the adapter's whole balance is custody backing.  An ordinary transfer
  from the adapter's address, which the identity contract registered for the adapter could
  start through the token's identity transfer, is refused by the rule module, whose answer
  is zero; on a token whose compliance contract does not bind the rule module the same
  transfer takes the seized token out of custody.\<close>

theorem custody_stays_in_custody_control:
  "custody_backing (unit_view seized_adapter seized_suite) 2 = 1 \<and> sx_balance seized_suite 2 = 1"
  "trust_rule_limit (unit_view seized_adapter seized_suite)
     \<lparr>move_source = 2, move_destination = 4, move_amount = 1, move_kind = Move_Transfer\<rparr> = Some 0"
  "trex_transfer (unit_hooks control_unit control_env) 2 4 1 seized_suite seized_adapter = None"
  "\<exists>s'. trex_transfer (unit_hooks control_unit control_env) 2 4 1
          (seized_suite\<lparr>sx_modules := {22}\<rparr>) seized_adapter = Some (s', seized_adapter)"
proof -
  show "custody_backing (unit_view seized_adapter seized_suite) 2 = 1 \<and>
        sx_balance seized_suite 2 = 1"
    by (simp add: unit_view_fields seized_adapter_def control_adapter_def seized_suite_def
        control_suite_def seized_kernel_fields)
  show "trust_rule_limit (unit_view seized_adapter seized_suite)
     \<lparr>move_source = 2, move_destination = 4, move_amount = 1, move_kind = Move_Transfer\<rparr> = Some 0"
    by (simp add: trust_rule_limit_def unit_view_fields Let_def seized_adapter_def
        control_adapter_def seized_suite_def control_suite_def seized_kernel_fields
        ordinary_available_def required_floor_def own_frozen_floor_def own_physical_def)
  show "trex_transfer (unit_hooks control_unit control_env) 2 4 1 seized_suite seized_adapter = None"
    by (rule not_some_pair_is_none)
       (simp add: U5_ordinary_transfer profile_rule_evaluation Let_def storage_reads
          seized_adapter_def control_adapter_def seized_suite_def control_suite_def
          control_unit_def control_env_def seized_kernel_fields ordinary_available_def
          required_floor_def own_frozen_floor_def own_physical_def)
  show "\<exists>s'. trex_transfer (unit_hooks control_unit control_env) 2 4 1
          (seized_suite\<lparr>sx_modules := {22}\<rparr>) seized_adapter = Some (s', seized_adapter)"
    by (simp add: U5_ordinary_transfer profile_rule_evaluation Let_def storage_reads
        seized_adapter_def control_adapter_def seized_suite_def control_suite_def control_unit_def
        control_env_def seized_kernel_fields)
qed

section \<open>The pause\<close>

definition paused_suite :: trex_suite where
  "paused_suite = control_suite\<lparr>sx_paused := True\<rparr>"

text \<open>The issuer pauses the token with its own permission.  While the token is paused the
  SEIZE that the unpaused control applies is not applied; the FREEZE and an ISSUE are.\<close>

theorem issuer_pause_control_applies:
  "unit_step control_unit (Unit_Suite 24 (Suite_Pause True)) (control_adapter, control_suite) =
   Some (control_adapter, paused_suite)"
  by (simp add: unit_step_def suite_step_def outsider_def unit_contract_def U16_pause
      paused_suite_def control_defs)

lemma paused_view: "unit_view control_adapter paused_suite = rekey_initial"
  using control_view by (simp add: unit_view_def paused_suite_def)

theorem pause_controls:
  "adapter_forward control_unit control_env 1 1 obstruction_seize
     (obstruction_witness obstruction_seize) (control_adapter, paused_suite) = None"
  "adapter_forward control_unit control_env 1 1 freeze_control_command
     (obstruction_witness freeze_control_command) (control_adapter, paused_suite) \<noteq> None"
  "adapter_supply control_unit control_env 9 1 issue_control_request (holding_receipt_witness 43)
     (control_adapter, paused_suite) \<noteq> None"
proof -
  have PAUSED: "sx_paused paused_suite" by (simp add: paused_suite_def)
  have LIVE: "unit_live control_unit paused_suite"
    by (simp add: unit_live_def paused_suite_def control_defs)
  have F: "unit_adapter control_unit \<in> sx_members paused_suite Perm_Partial_Freezer"
      "unit_adapter control_unit \<in> sx_members paused_suite Perm_Address_Freezer"
    by (simp_all add: paused_suite_def control_defs)
  show "adapter_forward control_unit control_env 1 1 obstruction_seize
     (obstruction_witness obstruction_seize) (control_adapter, paused_suite) = None"
    by (rule pause_stops_forced_movements_and_rekey(1)[OF PAUSED])
       (simp add: forward_moves_def obstruction_seize_def)
  have MOVES: "\<not> forward_moves (forward_action freeze_control_command)"
      and SUBJECT: "forward_subject freeze_control_command = 1"
    by (simp_all add: forward_moves_def freeze_control_command_def sc_freeze_def
        obstruction_freeze_def obstruction_seize_def)
  have AD: "forward_admitted (unit_view control_adapter paused_suite) 1 1 freeze_control_command
              (obstruction_witness freeze_control_command)"
    unfolding paused_view by (rule freeze_control_admitted)
  have OWNED: "adapter_owned control_adapter paused_suite (forward_subject freeze_control_command)"
    by (simp add: SUBJECT adapter_owned_def control_adapter_def paused_suite_def control_suite_def
        initial_kernel_fields)
  show "adapter_forward control_unit control_env 1 1 freeze_control_command
     (obstruction_witness freeze_control_command) (control_adapter, paused_suite) \<noteq> None"
    by (rule freeze_and_restrict_are_applied_while_paused[OF LIVE AD MOVES OWNED control_boundary F])
  let ?c = issue_control_request
  have CMD: "holding_operation ?c = TRUST_ISSUE" "holding_account ?c = 4" "supply_touched ?c = [4]"
    by (simp_all add: issue_control_request_def profile_request_compute supply_touched_def)
  have ADI: "holding_admitted (unit_adapter control_unit) (adapter_answers control_unit control_env control_adapter paused_suite)
               (unit_view control_adapter paused_suite) 9 1 ?c"
    unfolding paused_view
    by (simp add: profile_supply_admission profile_rule_evaluation storage_reads paused_suite_def
        control_defs issue_control_request_def profile_rekey_compute)
  have REKEY: "holding_operation ?c = TRUST_REKEY \<longrightarrow>
                 holding_account ?c \<noteq> unit_adapter control_unit \<and> \<not> sx_paused paused_suite \<and>
                 (trex_locally_active paused_suite (holding_account ?c) \<longrightarrow> sx_token paused_suite \<in> sx_members paused_suite Perm_Registry_Agent)"
    by (simp add: CMD)
  have O: "list_all (adapter_owned control_adapter paused_suite) (supply_touched ?c)"
    by (simp add: CMD adapter_owned_def control_adapter_def paused_suite_def control_suite_def
        initial_kernel_fields)
  have P: "unit_adapter control_unit \<in> sx_members paused_suite
             (case holding_operation ?c of
                TRUST_ISSUE \<Rightarrow> Perm_Minter | TRUST_REDEEM \<Rightarrow> Perm_Burner
              | TRUST_REKEY \<Rightarrow> Perm_Recovery)"
    by (simp add: CMD paused_suite_def control_defs)
  have T: "unit_tracker_module control_unit \<in> sx_modules paused_suite" "im_trackers_accept control_env"
    by (simp_all add: paused_suite_def control_defs)
  have LIMIT: "holding_operation ?c = TRUST_ISSUE \<Longrightarrow>
                 trex_total_supply paused_suite + holding_amount ?c \<le> uint256_limit"
    by (simp add: CMD issue_control_request_def profile_request_compute U12_reported_total_supply
        paused_suite_def control_defs uint256_limit_def)
  show "adapter_supply control_unit control_env 9 1 issue_control_request (holding_receipt_witness 43)
     (control_adapter, paused_suite) \<noteq> None"
    using adapter_supply_applies[OF LIVE ADI REKEY O control_boundary F P T LIMIT control_upstream_movement_ok,
        of "holding_receipt_witness 43"]
    by simp
qed

theorem paused_release_control_refused:
  "adapter_reversal control_unit control_env 1 1 (v3_release 3)
     (sc_reversal_witness profile_rekey_done (v3_release 3))
     (rekeyed_adapter, rekeyed_suite\<lparr>sx_paused := True\<rparr>) = None"
  by (rule pause_stops_forced_movements_and_rekey(2))
     (simp_all add: v3_release_def sc_reverse_def)

theorem paused_rekey_resumes_with_the_same_request:
  "unit_atomic_steps control_unit
     [Unit_Holding control_env 9 1 rekey_control_request (holding_receipt_witness 31)]
     (seized_adapter, seized_suite\<lparr>sx_paused := True\<rparr>) = None"
  "unit_atomic_steps control_unit
     [Unit_Suite 24 (Suite_Pause False),
      Unit_Holding control_env 9 1 rekey_control_request (holding_receipt_witness 31)]
     (seized_adapter, seized_suite\<lparr>sx_paused := True\<rparr>) = Some (rekeyed_adapter, rekeyed_suite)"
proof -
  let ?holding = "Unit_Holding control_env 9 1 rekey_control_request (holding_receipt_witness 31)"
  let ?start = "(seized_adapter, seized_suite\<lparr>sx_paused := True\<rparr>)"
  have REFUSED: "adapter_supply control_unit control_env 9 1 rekey_control_request
                    (holding_receipt_witness 31) ?start = None"
    by (rule pause_stops_forced_movements_and_rekey(3))
       (simp_all add: rekey_control_request_def profile_rekey_request_def profile_request_compute)
  have NO_STEP: "unit_step control_unit ?holding ?start = None"
    unfolding unit_step_def by (simp only: prod.case unit_call.case REFUSED)
  show "unit_atomic_steps control_unit [?holding] ?start = None"
    by (simp only: unit_atomic_steps.simps NO_STEP option.case)
  have UNPAUSE: "unit_step control_unit (Unit_Suite 24 (Suite_Pause False)) ?start =
                 Some (seized_adapter, seized_suite)"
    by (simp add: unit_step_def suite_step_def outsider_def unit_contract_def U16_pause
        seized_suite_def control_defs)
  show "unit_atomic_steps control_unit [Unit_Suite 24 (Suite_Pause False), ?holding] ?start =
          Some (rekeyed_adapter, rekeyed_suite)"
    by (simp only: unit_atomic_steps.simps UNPAUSE custody_path_steps(2) option.case)
qed

section \<open>Calls of an account outside the unit\<close>

text \<open>A compliance contract that binds no module, and a twin of the control token in which
  account 5 holds every permission.  The twin is not sealed.\<close>

definition bare_hooks :: "adapter_state trex_hooks" where
  "bare_hooks =
     \<lparr>hook_rule_bound = (\<lambda>_. False), hook_rule_limit = (\<lambda>_ _ _. None),
      hook_tracker = (\<lambda>_ _ x. Some x)\<rparr>"

definition opened_suite :: trex_suite where
  "opened_suite =
     control_suite\<lparr>sx_members := (\<lambda>permission. insert 5 (control_members permission))\<rparr>"

theorem opened_suite_is_live_and_not_sealed:
  "unit_live control_unit opened_suite \<and> \<not> unit_sealed control_unit (control_adapter, opened_suite)"
proof -
  have LIVE: "unit_live control_unit opened_suite"
    by (simp add: unit_live_def opened_suite_def control_defs)
  have "\<not> permissions_sealed control_unit opened_suite"
  proof
    assume "permissions_sealed control_unit opened_suite"
    then have "sx_members opened_suite Perm_Forced_Transfer =
               pinned_holders control_unit (sx_token opened_suite) Perm_Forced_Transfer"
      by (simp add: permissions_sealed_def locked_permission_def)
    then show False by (simp add: opened_suite_def control_defs)
  qed
  then show ?thesis using LIVE by (simp add: unit_sealed_def suite_sealed_def)
qed

theorem opened_suite_reports_full_without_the_seal:
  "unit_reports_full control_unit opened_suite \<and>
   \<not> unit_sealed control_unit (control_adapter, opened_suite)"
  using opened_suite_is_live_and_not_sealed
  by (simp add: unit_reports_full_def control_unit_def)

text \<open>For each privileged movement: in the control token the call of account 5 fails at the
  permission, also when no module is bound; in the twin, where account 5 holds the
  permission, the tracker module refuses the movement no command recorded; and in the twin
  without the TRUST modules the same call moves the tokens.\<close>

theorem foreign_forced_transfer_controls:
  "trex_forced_transfer bare_hooks 5 1 4 1 control_suite control_adapter = None"
  "trex_forced_transfer (unit_hooks control_unit control_env) 5 1 4 1 opened_suite control_adapter = None"
  "\<exists>s'. trex_forced_transfer bare_hooks 5 1 4 1 opened_suite control_adapter =
          Some (s', control_adapter)"
proof -
  show "trex_forced_transfer bare_hooks 5 1 4 1 control_suite control_adapter = None"
    by (rule not_some_pair_is_none) (simp add: U1_forced_transfer control_defs)
  show "trex_forced_transfer (unit_hooks control_unit control_env) 5 1 4 1 opened_suite
          control_adapter = None"
    by (rule unrecorded_privileged_calls_fail(3)) (simp_all add: opened_suite_def control_defs)
  show "\<exists>s'. trex_forced_transfer bare_hooks 5 1 4 1 opened_suite control_adapter =
          Some (s', control_adapter)"
    by (simp add: U1_forced_transfer bare_hooks_def storage_reads opened_suite_def control_defs)
qed

theorem foreign_issuance_controls:
  "trex_mint bare_hooks 5 4 1 control_suite control_adapter = None"
  "trex_mint (unit_hooks control_unit control_env) 5 4 1 opened_suite control_adapter = None"
  "\<exists>s'. trex_mint bare_hooks 5 4 1 opened_suite control_adapter = Some (s', control_adapter)"
proof -
  show "trex_mint bare_hooks 5 4 1 control_suite control_adapter = None"
    by (rule not_some_pair_is_none) (simp add: U3_issuance control_defs)
  show "trex_mint (unit_hooks control_unit control_env) 5 4 1 opened_suite control_adapter = None"
    by (rule unrecorded_privileged_calls_fail(1)) (simp_all add: opened_suite_def control_defs)
  show "\<exists>s'. trex_mint bare_hooks 5 4 1 opened_suite control_adapter = Some (s', control_adapter)"
    by (simp add: U3_issuance U7_can_transfer bare_hooks_def storage_reads opened_suite_def
        control_defs)
qed

theorem foreign_burn_controls:
  "trex_burn bare_hooks 5 1 1 control_suite control_adapter = None"
  "trex_burn (unit_hooks control_unit control_env) 5 1 1 opened_suite control_adapter = None"
  "\<exists>s'. trex_burn bare_hooks 5 1 1 opened_suite control_adapter = Some (s', control_adapter)"
proof -
  show "trex_burn bare_hooks 5 1 1 control_suite control_adapter = None"
    by (rule not_some_pair_is_none) (simp add: U4_burn control_defs)
  show "trex_burn (unit_hooks control_unit control_env) 5 1 1 opened_suite control_adapter = None"
    by (rule unrecorded_privileged_calls_fail(2)) (simp_all add: opened_suite_def control_defs)
  show "\<exists>s'. trex_burn bare_hooks 5 1 1 opened_suite control_adapter = Some (s', control_adapter)"
    by (simp add: U4_burn bare_hooks_def opened_suite_def control_defs)
qed

theorem foreign_recovery_controls:
  "trex_recovery bare_hooks 5 1 3 101 control_suite control_adapter = None"
  "trex_recovery (unit_hooks control_unit control_env) 5 1 3 101 opened_suite control_adapter = None"
  "\<exists>s'. trex_recovery bare_hooks 5 1 3 101 opened_suite control_adapter =
          Some (s', control_adapter)"
proof -
  show "trex_recovery bare_hooks 5 1 3 101 control_suite control_adapter = None"
    by (rule not_some_pair_is_none)
       (simp add: U2_recovery_to_a_known_wallet storage_reads control_defs)
  show "trex_recovery (unit_hooks control_unit control_env) 5 1 3 101 opened_suite control_adapter =
          None"
    by (rule unrecorded_privileged_calls_fail(4)) (simp_all add: opened_suite_def control_defs)
  show "\<exists>s'. trex_recovery bare_hooks 5 1 3 101 opened_suite control_adapter =
          Some (s', control_adapter)"
    by (simp add: U2_recovery_to_a_known_wallet U8_locally_active bare_hooks_def
        storage_reads opened_suite_def control_defs)
qed

text \<open>The freeze functions tell no module.  In the control token the call of account 5
  fails at the permission; in the twin it succeeds, and nothing but the seal stands in its
  way.\<close>

theorem foreign_freeze_write_controls:
  "trex_freeze_partial 5 1 1 control_suite = None"
  "\<exists>s'. trex_freeze_partial 5 1 1 opened_suite = Some s'"
  "trex_set_address_frozen 5 1 True control_suite = None"
  "\<exists>s'. trex_set_address_frozen 5 1 True opened_suite = Some s'"
proof -
  show "trex_freeze_partial 5 1 1 control_suite = None"
    by (rule not_some_is_none) (simp add: U6_freeze_partial control_defs)
  show "\<exists>s'. trex_freeze_partial 5 1 1 opened_suite = Some s'"
    by (simp add: U6_freeze_partial opened_suite_def control_defs)
  show "trex_set_address_frozen 5 1 True control_suite = None"
    by (rule not_some_is_none) (simp add: U6_set_address_frozen control_defs)
  show "\<exists>s'. trex_set_address_frozen 5 1 True opened_suite = Some s'"
    by (simp add: U6_set_address_frozen opened_suite_def control_defs)
qed

theorem sealed_control_unit_refuses_foreign_privileged_calls:
  "unit_step control_unit (Unit_Forced control_env 5 1 4 1) (control_adapter, control_suite) = None"
  "unit_step control_unit (Unit_Mint control_env 5 4 1) (control_adapter, control_suite) = None"
  "unit_step control_unit (Unit_Burn control_env 5 1 1) (control_adapter, control_suite) = None"
  "unit_step control_unit (Unit_Recovery control_env 5 1 3 101) (control_adapter, control_suite) = None"
  "unit_step control_unit (Unit_Suite 5 (Suite_Freeze 1 1)) (control_adapter, control_suite) = None"
  "unit_step control_unit (Unit_Suite 5 (Suite_Address_Freeze 1 True))
     (control_adapter, control_suite) = None"
proof -
  have T: "unit_tracker_module control_unit \<in> sx_modules control_suite"
    by (simp add: control_defs)
  note FAILS = unrecorded_privileged_calls_fail[OF T control_boundary]
  show "unit_step control_unit (Unit_Forced control_env 5 1 4 1) (control_adapter, control_suite) =
          None"
    unfolding unit_step_def prod.case unit_call.case
    by (simp only: FAILS option.map if_cancel)
  show "unit_step control_unit (Unit_Mint control_env 5 4 1) (control_adapter, control_suite) = None"
    unfolding unit_step_def prod.case unit_call.case
    by (simp only: FAILS option.map if_cancel)
  show "unit_step control_unit (Unit_Burn control_env 5 1 1) (control_adapter, control_suite) = None"
    unfolding unit_step_def prod.case unit_call.case
    by (simp only: FAILS option.map if_cancel)
  show "unit_step control_unit (Unit_Recovery control_env 5 1 3 101)
          (control_adapter, control_suite) = None"
    unfolding unit_step_def prod.case unit_call.case
    by (simp only: FAILS option.map if_cancel)
  show "unit_step control_unit (Unit_Suite 5 (Suite_Freeze 1 1)) (control_adapter, control_suite) =
          None"
    unfolding unit_step_def prod.case unit_call.case suite_step_def suite_call.case
    by (simp only: foreign_freeze_write_controls(1) option.map if_cancel)
  show "unit_step control_unit (Unit_Suite 5 (Suite_Address_Freeze 1 True))
          (control_adapter, control_suite) = None"
    unfolding unit_step_def prod.case unit_call.case suite_step_def suite_call.case
    by (simp only: foreign_freeze_write_controls(3) option.map if_cancel)
qed

text \<open>A delegation to another chain needs an open route, which a sealed unit does not have.
  On a twin with an open route the tracker module refuses it; without the TRUST modules it
  leaves this chain.\<close>

definition route_suite :: trex_suite where
  "route_suite = control_suite\<lparr>sx_route_open := True\<rparr>"

theorem delegation_controls:
  "trex_delegate_out (unit_hooks control_unit control_env) 1 1 1 route_suite control_adapter = None"
  "\<exists>s'. trex_delegate_out bare_hooks 1 1 1 route_suite control_adapter = Some (s', control_adapter)"
proof -
  show "trex_delegate_out (unit_hooks control_unit control_env) 1 1 1 route_suite control_adapter =
          None"
    by (rule unrecorded_privileged_calls_fail(6)) (simp_all add: route_suite_def control_defs)
  show "\<exists>s'. trex_delegate_out bare_hooks 1 1 1 route_suite control_adapter =
          Some (s', control_adapter)"
    by (simp add: U12_delegation bare_hooks_def route_suite_def control_defs)
qed

section \<open>The administration of the seal\<close>

text \<open>The issuer, account 24, administers its own permissions and no other.  No account
  administers a permission of the unit, changes the administrator of a role, or replaces
  the code behind a beacon; each refusal stands next to the twin in which the one missing
  power exists.\<close>

theorem seal_administration_controls:
  "trex_grant 24 Perm_Forced_Transfer 5 control_suite = None"
  "\<exists>s'. trex_grant 24 Perm_Token_Manager 5 control_suite = Some s'"
  "trex_set_role_admin 24 Perm_Forced_Transfer Perm_Issuer_Admin control_suite = None"
  "\<exists>s'. trex_set_role_admin 24 Perm_Forced_Transfer Perm_Issuer_Admin
          (control_suite\<lparr>sx_members := (sx_members control_suite)(Perm_Manager_Admin := {24})\<rparr>) =
          Some s'"
  "trex_upgrade_beacon 24 0 99 control_suite = None"
  "\<exists>s'. trex_upgrade_beacon 24 0 99 (control_suite\<lparr>sx_beacon_owner := (\<lambda>_. 24)\<rparr>) = Some s'"
proof -
  show "trex_grant 24 Perm_Forced_Transfer 5 control_suite = None"
    by (rule not_some_is_none) (simp add: U9_grant control_defs)
  show "\<exists>s'. trex_grant 24 Perm_Token_Manager 5 control_suite = Some s'"
    by (simp add: U9_grant control_defs)
  show "trex_set_role_admin 24 Perm_Forced_Transfer Perm_Issuer_Admin control_suite = None"
    by (rule not_some_is_none) (simp add: U9_set_role_admin control_defs)
  show "\<exists>s'. trex_set_role_admin 24 Perm_Forced_Transfer Perm_Issuer_Admin
          (control_suite\<lparr>sx_members := (sx_members control_suite)(Perm_Manager_Admin := {24})\<rparr>) =
          Some s'"
    by (simp add: U9_set_role_admin control_defs)
  show "trex_upgrade_beacon 24 0 99 control_suite = None"
    by (rule not_some_is_none) (simp add: U10_upgrade_beacon control_defs)
  show "\<exists>s'. trex_upgrade_beacon 24 0 99 (control_suite\<lparr>sx_beacon_owner := (\<lambda>_. 24)\<rparr>) = Some s'"
    by (simp add: U10_upgrade_beacon control_defs)
qed

text \<open>The issuer gate: the registration of the adapter cannot be deleted, that of another
  wallet can, and only the issuer passes the gate.\<close>

theorem issuer_gate_controls:
  "unit_gate control_unit 24 (Gate_Delete 2) (control_adapter, control_suite) = None"
  "\<exists>result. unit_gate control_unit 24 (Gate_Delete 4) (control_adapter, control_suite) = Some result"
  "unit_gate control_unit 5 (Gate_Delete 4) (control_adapter, control_suite) = None"
  by (simp_all add: unit_gate_def U8_delete_registration U8_locally_active control_defs)

theorem rule_values_rebind_controls:
  "unit_gate control_unit 24 (Gate_Rule_Values (\<lambda>id. id \<noteq> 102) False (v3_binding TRUST_IDENTITY))
     (control_adapter, control_suite) = None"
  "\<exists>ad' s'. unit_gate control_unit 24
       (Gate_Rule_Values (\<lambda>id. id \<noteq> 101) False (v3_binding TRUST_IDENTITY))
       (control_adapter, control_suite) = Some (ad', s') \<and>
     trex_verified s' (unit_adapter control_unit) \<and> trex_verified s' 4 \<and>
     dependency_epoch (ad_kernel ad') = Suc (dependency_epoch (ad_kernel control_adapter)) \<and>
     adapter_supply control_unit control_env 9 1 issue_control_request
       (holding_receipt_witness 43) (ad', s') = None"
proof -
  let ?candidate = "v3_binding TRUST_IDENTITY"
  let ?reject = "\<lambda>id. id \<noteq> (102::trex_identity)"
  let ?accept = "\<lambda>id. id \<noteq> (101::trex_identity)"
  let ?bad = "control_suite\<lparr>sx_claims_ok := ?reject, sx_checks_disabled := False\<rparr>"
  let ?good = "control_suite\<lparr>sx_claims_ok := ?accept, sx_checks_disabled := False\<rparr>"
  let ?bound = "control_adapter\<lparr>ad_kernel :=
                  unit_rebound_kernel (ad_kernel control_adapter) TRUST_IDENTITY ?candidate\<rparr>"
  have ACCESS: "(\<not> unit_sealed_suite control_unit \<or> (24::trust_address) \<noteq> unit_issuer control_unit) = False"
    by (simp add: control_unit_def)
  have BAD_WRITE: "trex_set_rule_values (unit_governor control_unit) ?reject False control_suite = Some ?bad"
    by (simp add: U8_rule_values control_defs)
  have BAD_VERIFY: "\<not> trex_verified ?bad (unit_adapter control_unit)"
    by (simp add: storage_reads control_defs)
  show "unit_gate control_unit 24 (Gate_Rule_Values ?reject False ?candidate)
          (control_adapter, control_suite) = None"
    by (simp add: unit_gate_def ACCESS BAD_WRITE BAD_VERIFY)
  have GOOD_WRITE: "trex_set_rule_values (unit_governor control_unit) ?accept False control_suite = Some ?good"
    by (simp add: U8_rule_values control_defs)
  have GOOD_VERIFY: "trex_verified ?good (unit_adapter control_unit)"
    by (simp add: storage_reads control_defs)
  have RECEIVER: "trex_verified ?good 4"
    by (simp add: storage_reads control_defs)
  have GATE_CALLER: "unit_sealed_suite control_unit" "unit_issuer control_unit = 24"
    by (simp_all add: control_unit_def)
  have APPLIED: "unit_gate control_unit 24 (Gate_Rule_Values ?accept False ?candidate)
                  (control_adapter, control_suite) = Some (?bound, ?good)"
    by (simp add: unit_gate_def ACCESS GATE_CALLER GOOD_WRITE GOOD_VERIFY)
  have NEXT: "dependency_epoch (ad_kernel ?bound) = Suc (dependency_epoch (ad_kernel control_adapter))"
    by (rule issuer_gate_rule_values_rebind_once(3)[OF APPLIED])
  have PREPARED: "holding_dependency_epoch issue_control_request = dependency_epoch (ad_kernel control_adapter)"
    by (simp add: issue_control_request_def profile_request_compute control_adapter_def profile_rekey_compute)
  have STALE: "\<not> holding_current_dependency (unit_view ?bound ?good) issue_control_request"
    using NEXT PREPARED by (simp add: holding_current_dependency_def unit_view_def)
  have REFUSED: "adapter_supply control_unit control_env 9 1 issue_control_request
                   (holding_receipt_witness 43) (?bound, ?good) = None"
    by (rule unadmitted_control_holding_is_refused) (simp add: holding_admitted_def STALE)
  show "\<exists>ad' s'. unit_gate control_unit 24 (Gate_Rule_Values ?accept False ?candidate)
          (control_adapter, control_suite) = Some (ad', s') \<and>
        trex_verified s' (unit_adapter control_unit) \<and> trex_verified s' 4 \<and>
        dependency_epoch (ad_kernel ad') = Suc (dependency_epoch (ad_kernel control_adapter)) \<and>
        adapter_supply control_unit control_env 9 1 issue_control_request
          (holding_receipt_witness 43) (ad', s') = None"
    using APPLIED GOOD_VERIFY RECEIVER NEXT REFUSED by blast
qed

section \<open>The registry's judgment\<close>

definition recover_control_command :: "trust_address \<Rightarrow> trust_forward_command" where
  "recover_control_command destination =
     (disposition_control_command Legal_Recover False)\<lparr>forward_destination := destination\<rparr>"

lemmas recover_admission = forward_admitted_def forward_shape_wf_def forward_fresh_def
  forward_nonce_key_def forward_authorized_def authority_admits_def forward_current_dependency_def
  forward_in_window_def within_window_def receipt_matches_forward_def transfer_shape_def
  no_disposition_commitments_def disposition_wf_def terminal_case_def open_case_def
  unbacked_available_def forward_external_commitment_def recover_control_command_def
  disposition_control_command_def

text \<open>The kernel admits a RECOVER of one token of account 1 to account 3 and to account 4.
  Accounts 1 and 3 resolve to one identity, so the adapter does not apply the first; account
  4 resolves to another identity and the second is applied.\<close>

theorem recover_identity_controls:
  "forward_admitted rekey_initial 1 1 (recover_control_command 3)
     (obstruction_witness (recover_control_command 3))"
  "forward_admitted rekey_initial 1 1 (recover_control_command 4)
     (obstruction_witness (recover_control_command 4))"
  "adapter_forward control_unit control_env 1 1 (recover_control_command 3)
     (obstruction_witness (recover_control_command 3)) (control_adapter, control_suite) = None"
  "adapter_forward control_unit control_env 1 1 (recover_control_command 4)
     (obstruction_witness (recover_control_command 4)) (control_adapter, control_suite) \<noteq> None"
proof -
  show AD3: "forward_admitted rekey_initial 1 1 (recover_control_command 3)
     (obstruction_witness (recover_control_command 3))"
    by (simp add: recover_admission profile_rekey_compute)
  show AD4: "forward_admitted rekey_initial 1 1 (recover_control_command 4)
     (obstruction_witness (recover_control_command 4))"
    by (simp add: recover_admission profile_rekey_compute)
  have CMD: "forward_action (recover_control_command n) = Legal_Recover"
      "forward_source (recover_control_command n) = 1"
      "forward_subject (recover_control_command n) = 1"
      "forward_destination (recover_control_command n) = n"
      "forward_amount (recover_control_command n) = 1"
      "forward_case (recover_control_command n) = 3" for n
    by (simp_all add: recover_control_command_def disposition_control_command_def
        obstruction_seize_def)
  have CLOSED: "\<not> open_case (ad_kernel control_adapter) 3"
    by (simp add: open_case_def control_adapter_def profile_rekey_compute)
  show "adapter_forward control_unit control_env 1 1 (recover_control_command 3)
     (obstruction_witness (recover_control_command 3)) (control_adapter, control_suite) = None"
    by (rule recover_same_identity_not_admitted)
       (simp_all add: CMD CLOSED storage_reads control_suite_def)
  let ?c = "recover_control_command 4"
  have SHAPE: "forward_moves (forward_action ?c)" "forward_target ?c = 4"
      "forward_touched ?c = [1, 4]"
    by (simp_all add: forward_moves_def forward_target_def forward_touched_def CMD)
  have AD: "forward_admitted (unit_view control_adapter control_suite) 1 1 ?c
              (obstruction_witness ?c)"
    unfolding control_view by (rule AD4)
  have N: "forward_action ?c = Legal_Seize \<longrightarrow> forward_custodian ?c = unit_adapter control_unit"
    by (simp add: CMD)
  have J: "adapter_forward_judgment control_unit control_adapter control_suite ?c"
    using CLOSED by (simp add: adapter_forward_judgment_def CMD storage_reads control_suite_def)
  have O: "list_all (adapter_owned control_adapter control_suite) (forward_touched ?c)"
    by (simp add: SHAPE adapter_owned_def control_adapter_def control_suite_def initial_kernel_fields)
  have M: "forward_moves (forward_action ?c) \<longrightarrow>
             \<not> sx_paused control_suite \<and>
             unit_adapter control_unit \<in> sx_members control_suite Perm_Forced_Transfer \<and>
             forward_source ?c \<noteq> 0 \<and> forward_target ?c \<noteq> 0 \<and>
             trex_verified control_suite (forward_target ?c) \<and>
             forward_amount ?c \<le> sx_balance control_suite (forward_source ?c) \<and>
             unit_tracker_module control_unit \<in> sx_modules control_suite \<and>
             im_trackers_accept control_env \<and> im_upstream_movement_ok control_env"
    by (simp add: CMD SHAPE storage_reads control_defs)
  show "adapter_forward control_unit control_env 1 1 (recover_control_command 4)
     (obstruction_witness (recover_control_command 4)) (control_adapter, control_suite) \<noteq> None"
    using adapter_forward_applies[OF control_live AD N J O control_boundary control_freezer M]
    by simp
qed

text \<open>The SEIZE the control applies is not applied on the twin whose registry does not know
  the subject: there is no identity to record.\<close>

definition unregistered_suite :: trex_suite where
  "unregistered_suite =
     control_suite\<lparr>sx_stored_identity := (\<lambda>a. if a = 3 then 101 else if a = 2 then 102
                                                else if a = 4 then 104 else 0)\<rparr>"

theorem seize_of_an_unregistered_subject_control_refused:
  "unit_view control_adapter unregistered_suite = unit_view control_adapter control_suite"
  "adapter_forward control_unit control_env 1 1 obstruction_seize
     (obstruction_witness obstruction_seize) (control_adapter, unregistered_suite) = None"
proof -
  show "unit_view control_adapter unregistered_suite = unit_view control_adapter control_suite"
    by (simp add: unit_view_def unregistered_suite_def)
  show "adapter_forward control_unit control_env 1 1 obstruction_seize
     (obstruction_witness obstruction_seize) (control_adapter, unregistered_suite) = None"
    by (rule seize_of_an_unregistered_wallet_not_admitted)
       (simp_all add: obstruction_seize_def storage_reads unregistered_suite_def control_suite_def)
qed

text \<open>The REKEY the control applies moves the balance of account 1 to account 3.  The kernel
  admits the same request towards account 4 under answers that approve everything; the
  adapter does not apply it, because account 4 resolves to another identity, nor towards
  account 5, which the registry does not know.  An ISSUE to account 5 is not applied.\<close>

theorem rekey_and_issue_judgment_controls_refused:
  "adapter_supply control_unit control_env 9 1 (profile_rekey_request 31 1 4 1) (holding_receipt_witness 31)
     (seized_adapter, seized_suite) = None"
  "adapter_supply control_unit control_env 9 1 (profile_rekey_request 31 1 5 1) (holding_receipt_witness 31)
     (seized_adapter, seized_suite) = None"
  "adapter_supply control_unit control_env 9 1 (profile_holding_request 43 TRUST_ISSUE 5 3)
     (holding_receipt_witness 43) (frozen_adapter, frozen_suite) = None"
proof -
  have KIND: "holding_operation (profile_rekey_request 31 1 n 1) = TRUST_REKEY"
      "holding_account (profile_rekey_request 31 1 n 1) = 1"
      "holding_counterparty (profile_rekey_request 31 1 n 1) = n" for n
    by (simp_all add: profile_rekey_request_def profile_request_compute)
  show "adapter_supply control_unit control_env 9 1 (profile_rekey_request 31 1 4 1)
          (holding_receipt_witness 31) (seized_adapter, seized_suite) = None"
  proof (rule not_some_pair_is_none)
    fix ad' s'
    show "adapter_supply control_unit control_env 9 1 (profile_rekey_request 31 1 4 1)
            (holding_receipt_witness 31) (seized_adapter, seized_suite) \<noteq> Some (ad', s')"
    proof
      assume OK: "adapter_supply control_unit control_env 9 1 (profile_rekey_request 31 1 4 1)
                    (holding_receipt_witness 31) (seized_adapter, seized_suite) = Some (ad', s')"
      note J = rekey_needs_two_wallets_of_one_registered_identity[OF OK KIND(1)]
      from J(2) show False
        by (simp add: profile_rekey_request_def profile_request_compute storage_reads seized_suite_def
            control_suite_def)
    qed
  qed
  show "adapter_supply control_unit control_env 9 1 (profile_rekey_request 31 1 5 1)
          (holding_receipt_witness 31) (seized_adapter, seized_suite) = None"
  proof (rule not_some_pair_is_none)
    fix ad' s'
    show "adapter_supply control_unit control_env 9 1 (profile_rekey_request 31 1 5 1)
            (holding_receipt_witness 31) (seized_adapter, seized_suite) \<noteq> Some (ad', s')"
    proof
      assume OK: "adapter_supply control_unit control_env 9 1 (profile_rekey_request 31 1 5 1)
                    (holding_receipt_witness 31) (seized_adapter, seized_suite) = Some (ad', s')"
      note J = rekey_needs_two_wallets_of_one_registered_identity[OF OK KIND(1)]
      from J(3) show False
        by (simp add: profile_rekey_request_def profile_request_compute storage_reads seized_suite_def
            control_suite_def)
    qed
  qed
  let ?c = "profile_holding_request 43 TRUST_ISSUE 5 3"
  have ISSUE: "holding_operation ?c = TRUST_ISSUE" by (simp add: profile_request_compute)
  show "adapter_supply control_unit control_env 9 1 ?c (holding_receipt_witness 43)
          (frozen_adapter, frozen_suite) = None"
  proof (rule not_some_pair_is_none)
    fix ad' s'
    show "adapter_supply control_unit control_env 9 1 ?c (holding_receipt_witness 43)
            (frozen_adapter, frozen_suite) \<noteq> Some (ad', s')"
    proof
      assume OK: "adapter_supply control_unit control_env 9 1 ?c (holding_receipt_witness 43)
                    (frozen_adapter, frozen_suite) = Some (ad', s')"
      note R = adapter_supply_refines_kernel(1)[OF OK]
      note C = issue_consults_policy_then_identity[OF R ISSUE]
      then have "trex_verified frozen_suite 5"
        by (simp add: adapter_answer_applicable holding_consultation_def holding_operation_code_def
            profile_request_compute)
      then show False by (simp add: storage_reads frozen_suite_def control_suite_def)
    qed
  qed
qed

section \<open>The state the sealing transaction leaves\<close>

text \<open>The seal leaves the token without supply, paused, with no frozen amount, address
  freeze, case or record.  That state meets the seal and the kernel invariant; the issuer
  lifts the pause and the first ISSUE is applied, and the unit stays sealed.\<close>

definition sealing_kernel :: trust_compositional_state where
  "sealing_kernel = rotate_issuer_authority (native_initial_state 1 0 1 1 v3_binding 0) 7 9 True"

definition sealing_suite :: trex_suite where
  "sealing_suite =
     control_suite\<lparr>sx_balance := (\<lambda>_. 0), sx_native_supply := 0, sx_paused := True\<rparr>"

definition sealing_adapter :: adapter_state where
  "sealing_adapter = control_adapter\<lparr>ad_kernel := sealing_kernel\<rparr>"

definition opened_for_business_suite :: trex_suite where
  "opened_for_business_suite = sealing_suite\<lparr>sx_paused := False\<rparr>"

lemma sealing_view: "unit_view sealing_adapter sealing_suite = sealing_kernel"
  by (simp add: unit_view_def sealing_adapter_def sealing_suite_def sealing_kernel_def
      control_adapter_def control_suite_def rotate_issuer_authority_def native_initial_state_def
      fun_eq_iff)

theorem sealing_state_is_sealed_and_well_formed:
  "unit_sealed control_unit (sealing_adapter, sealing_suite)"
  "state_wf {1} {} (unit_view sealing_adapter sealing_suite)"
  "sx_native_supply sealing_suite = 0 \<and> sx_paused sealing_suite \<and>
   sx_frozen sealing_suite = (\<lambda>_. 0) \<and> sx_address_frozen sealing_suite = (\<lambda>_. False) \<and>
   custody_records sealing_kernel = (\<lambda>_. None) \<and> action_records sealing_kernel = (\<lambda>_. None)"
proof -
  have PERM: "permissions_sealed control_unit sealing_suite"
    by (simp add: permissions_sealed_def sealing_suite_def control_defs)
  have CONF: "custody_confined 2 sealing_kernel"
    by (simp add: custody_confined_def sealing_kernel_def rotate_issuer_authority_def
        native_initial_state_def)
  show "unit_sealed control_unit (sealing_adapter, sealing_suite)"
    using PERM CONF
    by (simp add: unit_sealed_def suite_sealed_def control_unit_def sealing_suite_def
        control_suite_def sealing_adapter_def control_adapter_def)
  show "state_wf {1} {} (unit_view sealing_adapter sealing_suite)"
    unfolding sealing_view sealing_kernel_def
    using native_initial_state_wf[of 1 0 1 1 v3_binding 0]
    by (simp add: issuer_authority_rotation_preserves_state_wf)
  show "sx_native_supply sealing_suite = 0 \<and> sx_paused sealing_suite \<and>
   sx_frozen sealing_suite = (\<lambda>_. 0) \<and> sx_address_frozen sealing_suite = (\<lambda>_. False) \<and>
   custody_records sealing_kernel = (\<lambda>_. None) \<and> action_records sealing_kernel = (\<lambda>_. None)"
    by (simp add: sealing_suite_def control_suite_def sealing_kernel_def rotate_issuer_authority_def
        native_initial_state_def)
qed

theorem sealing_state_first_steps:
  "\<exists>ad' s'. unit_run control_unit (sealing_adapter, sealing_suite)
               [Unit_Suite 24 (Suite_Pause False),
                Unit_Holding control_env 9 1 issue_control_request (holding_receipt_witness 43)]
               (ad', s') \<and>
             unit_sealed control_unit (ad', s') \<and> sx_balance s' 4 = 3 \<and>
             sx_native_supply s' = 3 \<and> \<not> sx_paused s'"
proof -
  let ?c = issue_control_request
  let ?s = opened_for_business_suite
  have UNPAUSE: "unit_step control_unit (Unit_Suite 24 (Suite_Pause False))
                   (sealing_adapter, sealing_suite) = Some (sealing_adapter, ?s)"
    by (simp add: unit_step_def suite_step_def outsider_def unit_contract_def U16_pause
        opened_for_business_suite_def sealing_suite_def control_defs)
  have VIEW: "unit_view sealing_adapter ?s = sealing_kernel"
    using sealing_view by (simp add: unit_view_def opened_for_business_suite_def)
  have CMD: "holding_operation ?c = TRUST_ISSUE" "holding_account ?c = 4" "holding_amount ?c = 3"
      "supply_touched ?c = [4]"
    by (simp_all add: issue_control_request_def profile_request_compute supply_touched_def)
  have LIVE: "unit_live control_unit ?s"
    by (simp add: unit_live_def opened_for_business_suite_def sealing_suite_def control_defs)
  have AD: "holding_admitted (unit_adapter control_unit) (adapter_answers control_unit control_env sealing_adapter ?s)
              (unit_view sealing_adapter ?s) 9 1 ?c"
    unfolding VIEW
    by (simp add: profile_supply_admission profile_rule_evaluation storage_reads
        opened_for_business_suite_def sealing_suite_def sealing_adapter_def sealing_kernel_def
        control_defs issue_control_request_def profile_rekey_compute)
  have REKEY: "holding_operation ?c = TRUST_REKEY \<longrightarrow>
                 holding_account ?c \<noteq> unit_adapter control_unit \<and> \<not> sx_paused ?s \<and>
                 (trex_locally_active ?s (holding_account ?c) \<longrightarrow> sx_token ?s \<in> sx_members ?s Perm_Registry_Agent)"
    by (simp add: CMD)
  have FIELDS: "restriction_flags sealing_kernel = (\<lambda>_. False)"
      "frozen_targets sealing_kernel = (\<lambda>_. 0)"
    by (simp_all add: sealing_kernel_def rotate_issuer_authority_def native_initial_state_def)
  have O: "list_all (adapter_owned sealing_adapter ?s) (supply_touched ?c)"
    by (simp add: CMD adapter_owned_def sealing_adapter_def control_adapter_def
        opened_for_business_suite_def sealing_suite_def control_suite_def FIELDS)
  have B: "ad_recorded sealing_adapter = None"
    by (simp add: sealing_adapter_def control_adapter_def)
  have F: "unit_adapter control_unit \<in> sx_members ?s Perm_Partial_Freezer"
      "unit_adapter control_unit \<in> sx_members ?s Perm_Address_Freezer"
    by (simp_all add: opened_for_business_suite_def sealing_suite_def control_defs)
  have P: "unit_adapter control_unit \<in> sx_members ?s
             (case holding_operation ?c of
                TRUST_ISSUE \<Rightarrow> Perm_Minter | TRUST_REDEEM \<Rightarrow> Perm_Burner
              | TRUST_REKEY \<Rightarrow> Perm_Recovery)"
    by (simp add: CMD opened_for_business_suite_def sealing_suite_def control_defs)
  have T: "unit_tracker_module control_unit \<in> sx_modules ?s" "im_trackers_accept control_env"
    by (simp_all add: opened_for_business_suite_def sealing_suite_def control_defs)
  have LIMIT: "holding_operation ?c = TRUST_ISSUE \<Longrightarrow>
                 trex_total_supply ?s + holding_amount ?c \<le> uint256_limit"
    by (simp add: CMD U12_reported_total_supply opened_for_business_suite_def sealing_suite_def
        control_defs uint256_limit_def)
  note R = adapter_supply_applies[OF LIVE AD REKEY O B F P T LIMIT control_upstream_movement_ok, of "holding_receipt_witness 43"]
  let ?k = "holding_success_state (unit_view sealing_adapter ?s) ?c (holding_receipt_witness 43)"
  let ?ad' = "settled_adapter ?k (supply_touched ?c) sealing_adapter (supply_upstream ?c ?s)"
  let ?s' = "mirrored_all ?k (supply_touched ?c) (supply_upstream ?c ?s)"
  have ISSUE: "unit_step control_unit
                 (Unit_Holding control_env 9 1 issue_control_request (holding_receipt_witness 43))
                 (sealing_adapter, ?s) = Some (?ad', ?s')"
    unfolding unit_step_def by (simp only: prod.case unit_call.case R)
  have RUN: "unit_run control_unit (sealing_adapter, sealing_suite)
               [Unit_Suite 24 (Suite_Pause False),
                Unit_Holding control_env 9 1 issue_control_request (holding_receipt_witness 43)]
               (?ad', ?s')"
    by (simp only: unit_run.simps UNPAUSE ISSUE option.case)
  have W: "state_wf {1} {} (unit_view (fst (sealing_adapter, sealing_suite))
                                     (snd (sealing_adapter, sealing_suite)))"
    using sealing_state_is_sealed_and_well_formed(2) by simp
  note KEPT = sealed_run_preserves_state_wf[OF RUN sealing_state_is_sealed_and_well_formed(1) W]
  have VALUES: "sx_balance ?s' 4 = 3 \<and> sx_native_supply ?s' = 3 \<and> \<not> sx_paused ?s'"
    using mirrored_all_frame[of ?k "supply_touched ?c" "supply_upstream ?c ?s"]
    by (simp add: CMD supply_upstream_def Let_def opened_for_business_suite_def sealing_suite_def
        control_suite_def)
  show ?thesis using RUN KEPT VALUES by blast
qed

end
