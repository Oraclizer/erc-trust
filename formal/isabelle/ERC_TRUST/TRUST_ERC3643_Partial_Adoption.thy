theory TRUST_ERC3643_Partial_Adoption
  imports TRUST_ERC3643_Operations
begin

section \<open>The declared legacy state\<close>

record partial_import_entry =
  partial_import_account :: trust_address
  partial_import_frozen :: nat
  partial_import_restricted :: bool

definition partial_manifest_canonical :: "partial_import_entry list \<Rightarrow> bool" where
  "partial_manifest_canonical entries \<longleftrightarrow>
     sorted_wrt (<) (map partial_import_account entries) \<and>
     (\<forall>entry\<in>set entries. partial_import_account entry \<noteq> 0 \<and>
        (partial_import_frozen entry \<noteq> 0 \<or> partial_import_restricted entry))"

definition partial_manifest_matches :: "trex_suite \<Rightarrow> partial_import_entry list \<Rightarrow> bool" where
  "partial_manifest_matches s entries \<longleftrightarrow>
     (\<forall>entry\<in>set entries.
        sx_frozen s (partial_import_account entry) = partial_import_frozen entry \<and>
        sx_address_frozen s (partial_import_account entry) = partial_import_restricted entry)"

definition partial_import_entry_at ::
  "partial_import_entry list \<Rightarrow> trust_address \<Rightarrow> partial_import_entry option"
where
  "partial_import_entry_at entries =
     map_of (map (\<lambda>entry. (partial_import_account entry, entry)) entries)"

type_synonym partial_import_effect = "partial_import_entry \<times> bool"

text \<open>A true effect selects FREEZE and a false effect selects RESTRICT.
  Their identifiers use the structure of the preimages in
  \<open>TrexV5Sealing.sol\<close> 177 to 230. The model uses the kernel's injective
  word encoding for the manifest, case and action; the product hashes the
  ABI encodings and emits the event for each effect.\<close>

definition partial_import_effects :: "partial_import_entry list \<Rightarrow> partial_import_effect list" where
  "partial_import_effects entries =
     map (\<lambda>entry. (entry, True)) (filter (\<lambda>entry. partial_import_frozen entry \<noteq> 0) entries) @
     map (\<lambda>entry. (entry, False)) (filter partial_import_restricted entries)"

definition partial_import_manifest_id :: "partial_import_entry list \<Rightarrow> trust_hash" where
  "partial_import_manifest_id entries =
     list_encode (map (\<lambda>entry. list_encode
        [partial_import_account entry, partial_import_frozen entry,
         if partial_import_restricted entry then 1 else 0]) entries)"

definition partial_import_tag :: nat where
  "partial_import_tag =
     85512397014239191140997973130616601401780240317999447286426182783000586072057"

definition partial_import_case_id :: "trust_hash \<Rightarrow> partial_import_effect \<Rightarrow> trust_case_id" where
  "partial_import_case_id manifest effect =
     list_encode [trust_domain_v3, partial_import_tag, manifest,
        partial_import_account (fst effect), if snd effect then 1 else 2]"

definition partial_import_action_id :: "trust_hash \<Rightarrow> partial_import_effect \<Rightarrow> trust_action_id" where
  "partial_import_action_id manifest effect =
     list_encode [trust_domain_v3, partial_import_tag, partial_import_case_id manifest effect]"

definition partial_import_effect_at ::
  "(partial_import_effect \<Rightarrow> nat) \<Rightarrow> partial_import_entry list \<Rightarrow> nat \<Rightarrow> partial_import_effect option"
where
  "partial_import_effect_at key entries =
     map_of (map (\<lambda>effect. (key effect, effect)) (partial_import_effects entries))"

section \<open>The synthetic record and the live head\<close>

definition partial_imported_head :: "trust_hash \<Rightarrow> partial_import_effect \<Rightarrow> compositional_effect_head" where
  "partial_imported_head manifest effect =
     \<lparr>head_action = Some (partial_import_action_id manifest effect), head_generation = 1\<rparr>"

definition partial_imported_case :: "trust_hash \<Rightarrow> partial_import_effect \<Rightarrow> compositional_case" where
  "partial_imported_case manifest effect =
     \<lparr>case_phase = Case_Open,
      case_family = (if snd effect then Family_Freeze else Family_Restrict),
      case_head = Some (partial_import_action_id manifest effect), case_generation = 1\<rparr>"

definition partial_imported_action :: "trust_hash \<Rightarrow> partial_import_effect \<Rightarrow> compositional_action_record" where
  "partial_imported_action manifest effect =
     \<lparr>abstract_action = (if snd effect then Legal_Freeze else Legal_Restrict),
      abstract_lifecycle = Record_Applied,
      abstract_subject = partial_import_account (fst effect),
      abstract_source = partial_import_account (fst effect),
      abstract_destination = 0,
      abstract_custodian = 0,
      abstract_amount = (if snd effect then partial_import_frozen (fst effect) else 0),
      abstract_prior_amount = 0,
      abstract_prior_flag = False,
      abstract_case = partial_import_case_id manifest effect,
      abstract_authority_ref = 0,
      abstract_authority_epoch = 0,
      abstract_dependency_epoch = 1,
      abstract_command_hash = 0,
      abstract_evidence_hash = 0,
      abstract_receipt_hash = 0\<rparr>"

definition partial_imported_kernel ::
  "partial_import_entry list \<Rightarrow> trust_compositional_state \<Rightarrow> trust_compositional_state"
where
  "partial_imported_kernel entries st =
     (let manifest = partial_import_manifest_id entries;
          entry_at = partial_import_entry_at entries;
          action_at = partial_import_effect_at (partial_import_action_id manifest) entries;
          case_at = partial_import_effect_at (partial_import_case_id manifest) entries
      in st\<lparr>
       frozen_targets := (\<lambda>account. case entry_at account of
           None \<Rightarrow> frozen_targets st account
         | Some entry \<Rightarrow> partial_import_frozen entry),
       restriction_flags := (\<lambda>account. case entry_at account of
           None \<Rightarrow> restriction_flags st account
         | Some entry \<Rightarrow> partial_import_restricted entry),
       freeze_heads := (\<lambda>account. case entry_at account of
           None \<Rightarrow> freeze_heads st account
         | Some entry \<Rightarrow> if partial_import_frozen entry \<noteq> 0
             then partial_imported_head manifest (entry, True) else freeze_heads st account),
       restriction_heads := (\<lambda>account. case entry_at account of
           None \<Rightarrow> restriction_heads st account
         | Some entry \<Rightarrow> if partial_import_restricted entry
             then partial_imported_head manifest (entry, False) else restriction_heads st account),
       action_records := (\<lambda>action_id. case action_at action_id of
           None \<Rightarrow> action_records st action_id
         | Some effect \<Rightarrow> Some (partial_imported_action manifest effect)),
       effect_links := (\<lambda>action_id. case action_at action_id of
           None \<Rightarrow> effect_links st action_id
         | Some effect \<Rightarrow> Some \<lparr>effect_parent = None, effect_generation = 1\<rparr>),
       case_records := (\<lambda>case_id. case case_at case_id of
           None \<Rightarrow> case_records st case_id
         | Some effect \<Rightarrow> partial_imported_case manifest effect),
       dependency_epoch := 1\<rparr>)"

definition partial_imported_adapter ::
  "partial_import_entry list \<Rightarrow> adapter_state \<Rightarrow> adapter_state"
where
  "partial_imported_adapter entries ad =
     ad\<lparr>ad_kernel := partial_imported_kernel entries (ad_kernel ad),
        ad_applied := (\<lambda>account. case partial_import_entry_at entries account of
            None \<Rightarrow> ad_applied ad account
          | Some entry \<Rightarrow> partial_import_frozen entry)\<rparr>"

section \<open>Partial binding and its atomic result\<close>

text \<open>The input kernel carries the dependency bindings and their root. The
  import sets their profile epoch to one and writes only the declared overlay
  state. The upstream permission model combines the two partial freeze
  selectors into Perm_Partial_Freezer.\<close>

definition partial_binding_ready :: "erc3643_unit \<Rightarrow> trex_suite \<Rightarrow> bool" where
  "partial_binding_ready U s \<longleftrightarrow>
     \<not> unit_sealed_suite U \<and> unit_live U s \<and>
     unit_rule_module U \<noteq> unit_tracker_module U \<and> trex_verified s (unit_adapter U) \<and>
     (\<forall>permission\<in>{Perm_Partial_Freezer, Perm_Address_Freezer, Perm_Forced_Transfer,
                    Perm_Minter, Perm_Burner, Perm_Recovery}.
        unit_adapter U \<in> sx_members s permission)"

definition partial_adopt ::
  "erc3643_unit \<Rightarrow> bool \<Rightarrow> partial_import_entry list \<Rightarrow> adapter_state \<times> trex_suite \<Rightarrow>
   (bool \<times> (adapter_state \<times> trex_suite)) option"
where
  "partial_adopt U was_bound entries state =
     (case state of (ad, s) \<Rightarrow>
        if \<not> was_bound \<and> ad_recorded ad = None \<and> partial_binding_ready U s \<and>
           partial_manifest_canonical entries \<and> partial_manifest_matches s entries
        then Some (True, (partial_imported_adapter entries ad, s))
        else None)"

definition partial_adopt_transition ::
  "erc3643_unit \<Rightarrow> partial_import_entry list \<Rightarrow> bool \<times> (adapter_state \<times> trex_suite) \<Rightarrow>
   bool \<times> (adapter_state \<times> trex_suite)"
where
  "partial_adopt_transition U entries before =
     (case partial_adopt U (fst before) entries (snd before) of
        None \<Rightarrow> before
      | Some after \<Rightarrow> after)"

section \<open>Exact manifest and identifier lookups\<close>

lemma partial_canonical_accounts_distinct:
  assumes "partial_manifest_canonical entries"
  shows "distinct (map partial_import_account entries)"
  using assms by (simp add: partial_manifest_canonical_def strict_sorted_iff)

lemma partial_import_entry_at_known:
  assumes "partial_manifest_canonical entries" "entry \<in> set entries"
  shows "partial_import_entry_at entries (partial_import_account entry) = Some entry"
proof -
  let ?pairs = "map (\<lambda>declared. (partial_import_account declared, declared)) entries"
  have KEYS: "distinct (map fst ?pairs)"
    using partial_canonical_accounts_distinct[OF assms(1)] by (simp add: comp_def)
  have PAIR: "(partial_import_account entry, entry) \<in> set ?pairs"
    unfolding set_map by (rule imageI[OF assms(2)])
  show ?thesis unfolding partial_import_entry_at_def
    by (rule map_of_is_SomeI[OF KEYS PAIR])
qed

lemma partial_import_entry_at_missing:
  assumes "account \<notin> partial_import_account ` set entries"
  shows "partial_import_entry_at entries account = None"
  using assms by (auto simp: partial_import_entry_at_def map_of_eq_None_iff)

lemma partial_import_effect_member:
  "(entry, freeze) \<in> set (partial_import_effects entries) \<longleftrightarrow>
     entry \<in> set entries \<and>
     (if freeze then partial_import_frozen entry \<noteq> 0 else partial_import_restricted entry)"
  by (cases freeze) (auto simp: partial_import_effects_def)

lemma partial_import_case_key:
  "partial_import_case_id manifest first = partial_import_case_id manifest second \<longleftrightarrow>
     partial_import_account (fst first) = partial_import_account (fst second) \<and> snd first = snd second"
  by (auto simp: partial_import_case_id_def list_encode_eq simp del: list_encode.simps split: if_splits)

lemma partial_import_action_key:
  "partial_import_action_id manifest first = partial_import_action_id manifest second \<longleftrightarrow>
     partial_import_account (fst first) = partial_import_account (fst second) \<and> snd first = snd second"
  by (simp add: partial_import_action_id_def partial_import_case_key list_encode_eq del: list_encode.simps)

lemma partial_import_effect_keys_distinct:
  assumes "distinct (map partial_import_account entries)"
  shows "distinct (map (\<lambda>effect. (partial_import_account (fst effect), snd effect))
                    (partial_import_effects entries))"
proof -
  have F: "distinct (map (\<lambda>entry. (partial_import_account entry, True))
              (filter (\<lambda>entry. partial_import_frozen entry \<noteq> 0) entries))"
    using distinct_map_filter[OF assms, of "\<lambda>entry. partial_import_frozen entry \<noteq> 0"]
    by (auto simp: distinct_map inj_on_def)
  have R: "distinct (map (\<lambda>entry. (partial_import_account entry, False))
              (filter partial_import_restricted entries))"
    using distinct_map_filter[OF assms, of partial_import_restricted]
    by (auto simp: distinct_map inj_on_def)
  show ?thesis
    using F R by (auto simp: partial_import_effects_def distinct_append comp_def)
qed

lemma partial_import_effect_at_known:
  assumes CANONICAL: "partial_manifest_canonical entries"
      and MEMBER: "effect \<in> set (partial_import_effects entries)"
      and KEY: "\<And>first second. key first = key second \<Longrightarrow>
         (partial_import_account (fst first), snd first) = (partial_import_account (fst second), snd second)"
  shows "partial_import_effect_at key entries (key effect) = Some effect"
proof -
  note D = partial_import_effect_keys_distinct[OF partial_canonical_accounts_distinct[OF CANONICAL]]
  have K: "distinct (map key (partial_import_effects entries))"
    using D unfolding distinct_map inj_on_def by (blast dest: KEY)
  let ?pairs = "map (\<lambda>declared. (key declared, declared)) (partial_import_effects entries)"
  have KEYS: "distinct (map fst ?pairs)"
    using K by (simp add: comp_def)
  have PAIR: "(key effect, effect) \<in> set ?pairs"
    unfolding set_map by (rule imageI[OF MEMBER])
  show ?thesis unfolding partial_import_effect_at_def
    by (rule map_of_is_SomeI[OF KEYS PAIR])
qed

section \<open>What adoption accepts and preserves\<close>

theorem partial_adopt_accepts_the_checked_manifest:
  assumes "ad_recorded ad = None" "partial_binding_ready U s"
      "partial_manifest_canonical entries" "partial_manifest_matches s entries"
  shows "partial_adopt U False entries (ad, s) = Some (True, (partial_imported_adapter entries ad, s))"
  using assms by (simp add: partial_adopt_def)

theorem partial_adopt_seals_a_partial_suite_once:
  assumes OK: "partial_adopt U was_bound entries (ad, s) = Some (bound, (ad', s'))"
  shows "\<not> was_bound" "bound" "\<not> unit_sealed_suite U" "s' = s"
    "partial_manifest_canonical entries" "partial_manifest_matches s entries"
    "partial_adopt U bound another (ad', s') = None"
  using OK by (auto simp: partial_adopt_def partial_binding_ready_def split: if_splits)

lemma partial_adopt_imported_adapter:
  assumes "partial_adopt U was_bound entries (ad, s) = Some (bound, (ad', s'))"
  shows "ad' = partial_imported_adapter entries ad"
  using assms by (auto simp: partial_adopt_def split: if_splits)

theorem partial_adopt_malformed_manifest_is_atomic:
  assumes "(\<not> partial_manifest_canonical entries) \<or> (\<not> partial_manifest_matches s entries)"
  shows "partial_adopt U was_bound entries (ad, s) = None"
    and "partial_adopt_transition U entries (was_bound, (ad, s)) = (was_bound, (ad, s))"
  using assms by (auto simp: partial_adopt_def partial_adopt_transition_def)

theorem partial_adopt_rejects_either_upstream_mismatch:
  assumes "entry \<in> set entries"
      and "sx_frozen s (partial_import_account entry) \<noteq> partial_import_frozen entry \<or>
           sx_address_frozen s (partial_import_account entry) \<noteq> partial_import_restricted entry"
  shows "partial_adopt U was_bound entries (ad, s) = None"
    and "partial_adopt_transition U entries (was_bound, (ad, s)) = (was_bound, (ad, s))"
proof -
  have MISMATCH: "\<not> partial_manifest_matches s entries"
    using assms by (auto simp: partial_manifest_matches_def)
  show "partial_adopt U was_bound entries (ad, s) = None"
    and "partial_adopt_transition U entries (was_bound, (ad, s)) = (was_bound, (ad, s))"
    using MISMATCH by (simp_all add: partial_adopt_def partial_adopt_transition_def)
qed

theorem partial_adopt_owns_the_declared_account:
  assumes OK: "partial_adopt U was_bound entries (ad, s) = Some (bound, (ad', s'))"
      and ENTRY: "entry \<in> set entries"
  shows "frozen_targets (ad_kernel ad') (partial_import_account entry) = partial_import_frozen entry"
    and "restriction_flags (ad_kernel ad') (partial_import_account entry) = partial_import_restricted entry"
    and "ad_applied ad' (partial_import_account entry) = partial_import_frozen entry"
    and "adapter_owned ad' s' (partial_import_account entry)"
proof -
  note S = partial_adopt_seals_a_partial_suite_once[OF OK]
  note A = partial_adopt_imported_adapter[OF OK]
  note E = partial_import_entry_at_known[OF S(5) ENTRY]
  have M: "sx_frozen s (partial_import_account entry) = partial_import_frozen entry \<and>
           sx_address_frozen s (partial_import_account entry) = partial_import_restricted entry"
    using S(6) ENTRY by (auto simp: partial_manifest_matches_def)
  show "frozen_targets (ad_kernel ad') (partial_import_account entry) = partial_import_frozen entry"
    and "restriction_flags (ad_kernel ad') (partial_import_account entry) = partial_import_restricted entry"
    and "ad_applied ad' (partial_import_account entry) = partial_import_frozen entry"
    and "adapter_owned ad' s' (partial_import_account entry)"
    using A S(4) E M
    by (simp_all add: partial_imported_adapter_def partial_imported_kernel_def Let_def adapter_owned_def)
qed

theorem partial_adopt_leaves_undeclared_coordinates:
  assumes OK: "partial_adopt U was_bound entries (ad, s) = Some (bound, (ad', s'))"
      and OUT: "account \<notin> partial_import_account ` set entries"
  shows "frozen_targets (ad_kernel ad') account = frozen_targets (ad_kernel ad) account"
    and "restriction_flags (ad_kernel ad') account = restriction_flags (ad_kernel ad) account"
    and "ad_applied ad' account = ad_applied ad account"
    and "freeze_heads (ad_kernel ad') account = freeze_heads (ad_kernel ad) account"
    and "restriction_heads (ad_kernel ad') account = restriction_heads (ad_kernel ad) account"
    and "adapter_owned ad' s' account = adapter_owned ad s account"
  using partial_adopt_imported_adapter[OF OK] partial_adopt_seals_a_partial_suite_once(4)[OF OK]
        partial_import_entry_at_missing[OF OUT]
  by (simp_all add: partial_imported_adapter_def partial_imported_kernel_def Let_def adapter_owned_def)

theorem partial_adopt_preserves_transactions:
  assumes OK: "partial_adopt U was_bound entries (ad, s) = Some (bound, (ad', s'))"
  shows "physical_balances (unit_view ad' s') = physical_balances (unit_view ad s)"
    and "compositional_total_supply (unit_view ad' s') = compositional_total_supply (unit_view ad s)"
    and "custody_records (ad_kernel ad') = custody_records (ad_kernel ad)"
    and "custody_backing (ad_kernel ad') = custody_backing (ad_kernel ad)"
    and "compositional_receipts (ad_kernel ad') = compositional_receipts (ad_kernel ad)"
    and "compositional_consumed_nonces (ad_kernel ad') = compositional_consumed_nonces (ad_kernel ad)"
    and "holding_receipt_hashes (ad_kernel ad') = holding_receipt_hashes (ad_kernel ad)"
    and "holding_consumed_nonces (ad_kernel ad') = holding_consumed_nonces (ad_kernel ad)"
    and "consumed_entitlements (ad_kernel ad') = consumed_entitlements (ad_kernel ad)"
    and "dependency_epoch (ad_kernel ad') = 1"
  using partial_adopt_imported_adapter[OF OK] partial_adopt_seals_a_partial_suite_once(4)[OF OK]
  by (simp_all add: partial_imported_adapter_def partial_imported_kernel_def Let_def unit_view_fields)

theorem partial_adopt_imports_a_synthetic_applied_head:
  assumes OK: "partial_adopt U was_bound entries (ad, s) = Some (bound, (ad', s'))"
      and ENTRY: "entry \<in> set entries"
      and SELECTED: "if freeze then partial_import_frozen entry \<noteq> 0 else partial_import_restricted entry"
  shows "let effect = (entry, freeze);
             manifest = partial_import_manifest_id entries;
             account = partial_import_account entry;
             case_id = partial_import_case_id manifest effect;
             action_id = partial_import_action_id manifest effect;
             post = ad_kernel ad'
         in (if freeze then freeze_heads post account else restriction_heads post account) =
              \<lparr>head_action = Some action_id, head_generation = 1\<rparr> \<and>
            case_records post case_id =
              \<lparr>case_phase = Case_Open,
               case_family = (if freeze then Family_Freeze else Family_Restrict),
               case_head = Some action_id, case_generation = 1\<rparr> \<and>
            effect_links post action_id = Some \<lparr>effect_parent = None, effect_generation = 1\<rparr> \<and>
            action_records post action_id = Some (partial_imported_action manifest effect) \<and>
            map_option abstract_lifecycle (action_records post action_id) = Some Record_Applied \<and>
            map_option abstract_command_hash (action_records post action_id) = Some 0 \<and>
            map_option abstract_receipt_hash (action_records post action_id) = Some 0"
proof -
  let ?effect = "(entry, freeze)"
  let ?manifest = "partial_import_manifest_id entries"
  let ?action = "partial_import_action_id ?manifest"
  let ?case = "partial_import_case_id ?manifest"
  note C = partial_adopt_seals_a_partial_suite_once(5)[OF OK]
  note A = partial_adopt_imported_adapter[OF OK]
  note E = partial_import_entry_at_known[OF C ENTRY]
  have MEMBER: "?effect \<in> set (partial_import_effects entries)"
    using ENTRY SELECTED by (simp add: partial_import_effect_member)
  have ACTION: "partial_import_effect_at ?action entries (?action ?effect) = Some ?effect"
    by (rule partial_import_effect_at_known[OF C MEMBER]) (simp add: partial_import_action_key)
  have CASE: "partial_import_effect_at ?case entries (?case ?effect) = Some ?effect"
    by (rule partial_import_effect_at_known[OF C MEMBER]) (simp add: partial_import_case_key)
  show ?thesis
    using A E ACTION CASE SELECTED
    by (cases freeze)
       (simp_all add: partial_imported_adapter_def partial_imported_kernel_def partial_imported_head_def
          partial_imported_case_def partial_imported_action_def Let_def)
qed

lemma imported_freeze_and_restriction_have_distinct_identifiers:
  "partial_import_case_id manifest (entry, True) \<noteq> partial_import_case_id manifest (entry, False)"
  "partial_import_action_id manifest (entry, True) \<noteq> partial_import_action_id manifest (entry, False)"
  by (simp_all add: partial_import_case_key partial_import_action_key)

theorem partial_imported_overlay_is_reversible:
  assumes OK: "partial_adopt U was_bound entries (ad, s) = Some (bound, (ad', s'))"
      and ENTRY: "entry \<in> set entries"
      and SELECTED: "if freeze then partial_import_frozen entry \<noteq> 0 else partial_import_restricted entry"
      and ORIGINAL: "reversal_original_action_id command =
           partial_import_action_id (partial_import_manifest_id entries) (entry, freeze)"
      and KIND: "reversal_kind command = (if freeze then TRUST_UNFREEZE else TRUST_UNRESTRICT)"
      and FIELDS: "reversal_id command \<noteq> 0" "reversal_provenance_commitment command \<noteq> 0"
          "reversal_destination command = 0"
  shows "reversal_admissible (unit_view ad' s') command"
proof -
  note H = partial_adopt_imports_a_synthetic_applied_head[OF OK ENTRY SELECTED, unfolded Let_def]
  note O = partial_adopt_owns_the_declared_account[OF OK ENTRY]
  show ?thesis
    using H O ORIGINAL KIND FIELDS SELECTED
    by (cases freeze)
       (simp_all add: unit_view_def reversal_admissible_def reversal_original_def terminal_case_def
          reversal_pairs_def reversal_current_effect_def reversal_destination_rule_def partial_imported_action_def Let_def)
qed

theorem partial_unowned_account_refuses_a_typed_touch:
  assumes UNOWNED: "\<not> adapter_owned ad s account"
  shows "account \<in> set (forward_touched forward) \<Longrightarrow>
           adapter_forward U env sender time forward forward_witness (ad, s) = None"
    and "account \<in> set (reversal_touched (unit_adapter U) (unit_view ad s) reversal) \<Longrightarrow>
           adapter_reversal U env sender time reversal reversal_witness (ad, s) = None"
    and "account \<in> set (supply_touched holding) \<Longrightarrow>
           adapter_supply U env sender time holding holding_witness (ad, s) = None"
    and "adapter_resync U account (ad, s) = None"
proof -
  have DENIED: "\<And>touched. account \<in> set touched \<Longrightarrow> \<not> list_all (adapter_owned ad s) touched"
    using UNOWNED by (auto simp: list_all_iff)
  show "account \<in> set (forward_touched forward) \<Longrightarrow>
          adapter_forward U env sender time forward forward_witness (ad, s) = None"
    by (simp add: adapter_forward_def Let_def DENIED)
  show "account \<in> set (reversal_touched (unit_adapter U) (unit_view ad s) reversal) \<Longrightarrow>
          adapter_reversal U env sender time reversal reversal_witness (ad, s) = None"
    by (simp add: adapter_reversal_def Let_def DENIED)
  show "account \<in> set (supply_touched holding) \<Longrightarrow>
          adapter_supply U env sender time holding holding_witness (ad, s) = None"
    by (simp add: adapter_supply_def Let_def DENIED)
  show "adapter_resync U account (ad, s) = None" using UNOWNED by (simp add: adapter_resync_def)
qed

section \<open>Declaration controls\<close>

lemma partial_binding_ready_freeze_frame:
  "partial_binding_ready U (s\<lparr>sx_frozen := amounts, sx_address_frozen := flags\<rparr>) =
     partial_binding_ready U s"
proof -
  have ID: "trex_verified (s\<lparr>sx_frozen := amounts, sx_address_frozen := flags\<rparr>) = trex_verified s"
    by (rule registry_reads_frame(3)) simp_all
  show ?thesis using ID by (simp add: partial_binding_ready_def unit_live_def)
qed

theorem partial_adopt_accepts_both_freezes_and_rejects_each_mismatch:
  fixes legacy entry
  assumes "partial_binding_ready U s" "ad_recorded ad = None"
  defines "legacy \<equiv> s\<lparr>sx_frozen := (sx_frozen s)(1 := 1),
                          sx_address_frozen := (sx_address_frozen s)(1 := True)\<rparr>"
      and "entry \<equiv> \<lparr>partial_import_account = 1, partial_import_frozen = 1, partial_import_restricted = True\<rparr>"
  shows "partial_adopt U False [entry] (ad, legacy) =
            Some (True, (partial_imported_adapter [entry] ad, legacy))"
    and "partial_adopt U False [entry\<lparr>partial_import_frozen := 0\<rparr>] (ad, legacy) = None"
    and "partial_adopt U False [entry\<lparr>partial_import_restricted := False\<rparr>] (ad, legacy) = None"
  using assms(1,2)
  by (simp_all add: legacy_def entry_def partial_adopt_def partial_manifest_canonical_def
      partial_manifest_matches_def partial_binding_ready_freeze_frame)

lemma empty_manifest_changes_only_the_binding_epoch:
  "partial_imported_adapter [] ad = ad\<lparr>ad_kernel := (ad_kernel ad)\<lparr>dependency_epoch := 1\<rparr>\<rparr>"
  by (simp add: partial_imported_adapter_def partial_imported_kernel_def
      partial_import_entry_at_def partial_import_effect_at_def partial_import_effects_def Let_def)

theorem empty_partial_manifest_leaves_a_legacy_freeze_unclaimed:
  fixes legacy
  assumes "partial_binding_ready U s" "ad_recorded ad = None" "ad_applied ad 1 = 0"
  defines "legacy \<equiv> s\<lparr>sx_frozen := (sx_frozen s)(1 := 1)\<rparr>"
  shows "partial_adopt U False [] (ad, legacy) = Some (True, (partial_imported_adapter [] ad, legacy))"
    and "sx_frozen legacy 1 = 1"
    and "\<not> adapter_owned (partial_imported_adapter [] ad) legacy 1"
proof -
  have ID: "trex_verified legacy = trex_verified s"
    by (rule registry_reads_frame(3)) (simp_all add: legacy_def)
  have "partial_binding_ready U legacy" using ID assms(1)
    by (simp add: legacy_def partial_binding_ready_def unit_live_def)
  then show "partial_adopt U False [] (ad, legacy) = Some (True, (partial_imported_adapter [] ad, legacy))"
    using assms(2) by (simp add: partial_adopt_def partial_manifest_canonical_def partial_manifest_matches_def)
  show "sx_frozen legacy 1 = 1" by (simp add: legacy_def)
  show "\<not> adapter_owned (partial_imported_adapter [] ad) legacy 1"
    using assms(3) by (simp add: empty_manifest_changes_only_the_binding_epoch adapter_owned_def legacy_def)
qed

end
