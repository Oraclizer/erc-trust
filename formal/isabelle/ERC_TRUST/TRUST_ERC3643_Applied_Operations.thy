(*
  The success direction of an ERC-3643 adapter's operations.

  The refinement theorems say what a successful operation did.  The facts
  here say when the upstream call and the mirror writes of an operation
  succeed, and with which result: the mirror writes of an adapter that holds
  both freeze permissions, the four recorded movements, and a typed command
  whose checks pass.  A movement requires successful local upstream processing
  and the trackers' acceptance.  The controls instantiate them, so that the refinement
  theorems are not about operations that never succeed.

  FREEZE and RESTRICT read neither the pause nor a movement permission, which
  is the applied half of the pause row of the profile draft.
*)

theory TRUST_ERC3643_Applied_Operations
  imports TRUST_ERC3643_Sealed_Unit
begin

section \<open>Mirror writes\<close>

lemma adapter_mirror_all_applies:
  assumes "self \<in> sx_members s Perm_Partial_Freezer" and "self \<in> sx_members s Perm_Address_Freezer"
  shows "adapter_mirror_all self st accounts s = Some (mirrored_all st accounts s)"
  using assms
proof (induction accounts arbitrary: s)
  case Nil
  then show ?case by simp
next
  case (Cons account rest)
  have ONE: "adapter_mirror self st account s = Some (mirrored st account s)"
    by (rule adapter_mirror_succeeds[OF Cons.prems])
  have KEPT: "self \<in> sx_members (mirrored st account s) Perm_Partial_Freezer"
      "self \<in> sx_members (mirrored st account s) Perm_Address_Freezer"
    using Cons.prems by (simp_all add: mirrored_def)
  have REST: "adapter_mirror_all self st rest (mirrored st account s) =
              Some (mirrored_all st rest (mirrored st account s))"
    by (rule Cons.IH[OF KEPT])
  show ?case using ONE REST by simp
qed

definition settled_adapter ::
  "trust_compositional_state \<Rightarrow> trust_address list \<Rightarrow> adapter_state \<Rightarrow> trex_suite \<Rightarrow> adapter_state"
where
  "settled_adapter k touched ad s =
     ad\<lparr>ad_kernel := k,
        ad_applied :=
          (\<lambda>account. if account \<in> set touched then sx_frozen (mirrored_all k touched s) account
                     else ad_applied ad account)\<rparr>"

lemma adapter_settle_applies:
  assumes "self \<in> sx_members s Perm_Partial_Freezer" and "self \<in> sx_members s Perm_Address_Freezer"
  shows "adapter_settle self k touched ad s =
           Some (settled_adapter k touched ad s, mirrored_all k touched s)"
  using adapter_mirror_all_applies[OF assms] by (simp add: adapter_settle_def settled_adapter_def)

section \<open>Recorded movements\<close>

lemma recorded_movement_is_consumed:
  assumes "unit_tracker_module U \<in> sx_modules s" and "im_trackers_accept env"
      and "im_upstream_movement_ok env" and "privileged_kind (move_kind m)"
  shows "hook_tracker (unit_hooks U env) s m (ad\<lparr>ad_recorded := Some m\<rparr>) =
           Some (ad\<lparr>ad_recorded := None\<rparr>)"
  using assms
  by (auto simp: unit_hooks_def trust_tracker_def privileged_kind_def
      split: trex_movement_kind.splits)

lemma can_transfer_ignores_the_record:
  "trex_can_transfer (unit_hooks U env) (ad\<lparr>ad_recorded := recorded\<rparr>) s m =
   trex_can_transfer (unit_hooks U env) ad s m"
  by (simp add: U7_can_transfer unit_hooks_def unit_view_def)

lemma unrecorded_adapter_state:
  assumes "ad_recorded ad = None"
  shows "ad\<lparr>ad_recorded := None\<rparr> = ad"
  using assms by (cases ad) simp

lemma adapter_forced_move_applies:
  assumes KIND: "move_kind m = Move_Forced"
      and PERM: "unit_adapter U \<in> sx_members s Perm_Forced_Transfer"
      and NZ: "move_source m \<noteq> 0" "move_destination m \<noteq> 0"
      and UNPAUSED: "\<not> sx_paused s" and VERIFIED: "trex_verified s (move_destination m)"
      and ROOM: "move_amount m \<le> sx_balance s (move_source m)"
      and TRACKER: "unit_tracker_module U \<in> sx_modules s" and ACCEPT: "im_trackers_accept env"
      and UPSTREAM: "im_upstream_movement_ok env"
  shows "adapter_move U env m holder ad s =
           Some (s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                                    (move_amount m),
                   sx_frozen := (sx_frozen s)
                     (move_source m := min (sx_frozen s (move_source m))
                                          (sx_balance s (move_source m) - move_amount m))\<rparr>,
                 ad\<lparr>ad_recorded := None\<rparr>)"
proof -
  let ?armed = "ad\<lparr>ad_recorded := Some m\<rparr>"
  have M: "\<lparr>move_source = move_source m, move_destination = move_destination m,
            move_amount = move_amount m, move_kind = Move_Forced\<rparr> = m"
    using KIND by simp
  have TR: "hook_tracker (unit_hooks U env) s m ?armed = Some (ad\<lparr>ad_recorded := None\<rparr>)"
    by (rule recorded_movement_is_consumed[OF TRACKER ACCEPT UPSTREAM]) (simp add: KIND privileged_kind_def)
  have CALL: "trex_forced_transfer (unit_hooks U env) (unit_adapter U) (move_source m)
                (move_destination m) (move_amount m) s ?armed =
              Some (s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                                       (move_amount m),
                      sx_frozen := (sx_frozen s)
                        (move_source m := min (sx_frozen s (move_source m))
                                             (sx_balance s (move_source m) - move_amount m))\<rparr>,
                    ad\<lparr>ad_recorded := None\<rparr>)"
    using PERM NZ UNPAUSED VERIFIED ROOM TR by (simp add: U1_forced_transfer M)
  show ?thesis using CALL KIND by (simp add: adapter_move_def Let_def)
qed

lemma adapter_mint_move_applies:
  assumes KIND: "move_kind m = Move_Mint" and SRC: "move_source m = 0"
      and PERM: "unit_adapter U \<in> sx_members s Perm_Minter"
      and NZ: "move_destination m \<noteq> 0" and VERIFIED: "trex_verified s (move_destination m)"
      and RULES: "trex_can_transfer (unit_hooks U env) ad s m"
      and TRACKER: "unit_tracker_module U \<in> sx_modules s" and ACCEPT: "im_trackers_accept env"
      and UPSTREAM: "im_upstream_movement_ok env"
  shows "adapter_move U env m holder ad s =
           Some (s\<lparr>sx_balance := (sx_balance s)
                     (move_destination m := sx_balance s (move_destination m) + move_amount m),
                   sx_native_supply := sx_native_supply s + move_amount m\<rparr>,
                 ad\<lparr>ad_recorded := None\<rparr>)"
proof -
  let ?armed = "ad\<lparr>ad_recorded := Some m\<rparr>"
  have M: "\<lparr>move_source = 0, move_destination = move_destination m,
            move_amount = move_amount m, move_kind = Move_Mint\<rparr> = m"
    using KIND SRC by simp
  have TR: "hook_tracker (unit_hooks U env) s m ?armed = Some (ad\<lparr>ad_recorded := None\<rparr>)"
    by (rule recorded_movement_is_consumed[OF TRACKER ACCEPT UPSTREAM]) (simp add: KIND privileged_kind_def)
  have CAN: "trex_can_transfer (unit_hooks U env) ?armed s m"
    using RULES by (simp add: can_transfer_ignores_the_record)
  have CALL: "trex_mint (unit_hooks U env) (unit_adapter U) (move_destination m) (move_amount m) s
                ?armed =
              Some (s\<lparr>sx_balance := (sx_balance s)
                        (move_destination m := sx_balance s (move_destination m) + move_amount m),
                      sx_native_supply := sx_native_supply s + move_amount m\<rparr>,
                    ad\<lparr>ad_recorded := None\<rparr>)"
    using PERM NZ VERIFIED CAN TR by (simp add: U3_issuance M)
  show ?thesis using CALL KIND by (simp add: adapter_move_def Let_def)
qed

lemma adapter_burn_move_applies:
  assumes KIND: "move_kind m = Move_Burn" and DST: "move_destination m = 0"
      and PERM: "unit_adapter U \<in> sx_members s Perm_Burner"
      and NZ: "move_source m \<noteq> 0" and ROOM: "move_amount m \<le> sx_balance s (move_source m)"
      and TRACKER: "unit_tracker_module U \<in> sx_modules s" and ACCEPT: "im_trackers_accept env"
      and UPSTREAM: "im_upstream_movement_ok env"
  shows "adapter_move U env m holder ad s =
           Some (s\<lparr>sx_balance := (sx_balance s)
                     (move_source m := sx_balance s (move_source m) - move_amount m),
                   sx_native_supply := sx_native_supply s - move_amount m,
                   sx_frozen := (sx_frozen s)
                     (move_source m := min (sx_frozen s (move_source m))
                                          (sx_balance s (move_source m) - move_amount m))\<rparr>,
                 ad\<lparr>ad_recorded := None\<rparr>)"
proof -
  let ?armed = "ad\<lparr>ad_recorded := Some m\<rparr>"
  have M: "\<lparr>move_source = move_source m, move_destination = 0,
            move_amount = move_amount m, move_kind = Move_Burn\<rparr> = m"
    using KIND DST by simp
  have TR: "hook_tracker (unit_hooks U env) s m ?armed = Some (ad\<lparr>ad_recorded := None\<rparr>)"
    by (rule recorded_movement_is_consumed[OF TRACKER ACCEPT UPSTREAM]) (simp add: KIND privileged_kind_def)
  have CALL: "trex_burn (unit_hooks U env) (unit_adapter U) (move_source m) (move_amount m) s ?armed =
              Some (s\<lparr>sx_balance := (sx_balance s)
                        (move_source m := sx_balance s (move_source m) - move_amount m),
                      sx_native_supply := sx_native_supply s - move_amount m,
                      sx_frozen := (sx_frozen s)
                        (move_source m := min (sx_frozen s (move_source m))
                                             (sx_balance s (move_source m) - move_amount m))\<rparr>,
                    ad\<lparr>ad_recorded := None\<rparr>)"
    using PERM NZ ROOM TR by (simp add: U4_burn M)
  show ?thesis using CALL KIND by (simp add: adapter_move_def Let_def)
qed

text \<open>For an already known recipient, the token uses its registry permission to revoke a
  locally active source wallet. A source resolved through the factory alone has no local
  registration to revoke.\<close>

lemma adapter_recovery_move_applies:
  assumes KIND: "move_kind m = Move_Recovery"
      and AMOUNT: "move_amount m = sx_balance s (move_source m)"
      and PERM: "unit_adapter U \<in> sx_members s Perm_Recovery"
      and UNPAUSED: "\<not> sx_paused s"
      and DISTINCT: "move_source m \<noteq> move_destination m"
      and NZ: "move_source m \<noteq> 0" "move_destination m \<noteq> 0" "sx_balance s (move_source m) \<noteq> 0"
      and OLD: "trex_identity_of s (move_source m) = holder"
      and NEW: "trex_identity_of s (move_destination m) = holder" "holder \<noteq> 0"
      and VERIFIED: "trex_verified s (move_destination m)"
      and TOKEN: "trex_locally_active s (move_source m) \<longrightarrow>
                   sx_token s \<in> sx_members s Perm_Registry_Agent"
      and TRACKER: "unit_tracker_module U \<in> sx_modules s" and ACCEPT: "im_trackers_accept env"
      and UPSTREAM: "im_upstream_movement_ok env"
  shows "adapter_move U env m holder ad s =
           Some (s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                                    (sx_balance s (move_source m)),
                   sx_frozen := (sx_frozen s)
                     (move_source m := 0,
                      move_destination m := sx_frozen s (move_destination m) +
                                            sx_frozen s (move_source m)),
                   sx_address_frozen :=
                     (if sx_address_frozen s (move_source m)
                      then (sx_address_frozen s)(move_source m := False, move_destination m := True)
                      else sx_address_frozen s),
                   sx_revoked :=
                     (if trex_locally_active s (move_source m)
                      then (sx_revoked s)(move_source m := True) else sx_revoked s)\<rparr>,
                 ad\<lparr>ad_recorded := None\<rparr>)"
proof -
  let ?armed = "ad\<lparr>ad_recorded := Some m\<rparr>"
  have KNOWN: "trex_contains s (move_destination m)"
    using NEW by (simp add: U8_contains_is_attribution)
  have M: "\<lparr>move_source = move_source m, move_destination = move_destination m,
            move_amount = sx_balance s (move_source m), move_kind = Move_Recovery\<rparr> = m"
    using KIND AMOUNT by simp
  have TR: "hook_tracker (unit_hooks U env) s m ?armed = Some (ad\<lparr>ad_recorded := None\<rparr>)"
    by (rule recorded_movement_is_consumed[OF TRACKER ACCEPT UPSTREAM]) (simp add: KIND privileged_kind_def)
  have CALL: "trex_recovery (unit_hooks U env) (unit_adapter U) (move_source m) (move_destination m)
                holder s ?armed =
              Some (s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                                       (sx_balance s (move_source m)),
                      sx_frozen := (sx_frozen s)
                        (move_source m := 0,
                         move_destination m := sx_frozen s (move_destination m) +
                                               sx_frozen s (move_source m)),
                      sx_address_frozen :=
                        (if sx_address_frozen s (move_source m)
                         then (sx_address_frozen s)(move_source m := False, move_destination m := True)
                         else sx_address_frozen s),
                      sx_revoked :=
                        (if trex_locally_active s (move_source m)
                         then (sx_revoked s)(move_source m := True) else sx_revoked s)\<rparr>,
                    ad\<lparr>ad_recorded := None\<rparr>)"
    using PERM UNPAUSED DISTINCT NZ OLD NEW VERIFIED TOKEN TR
    by (simp add: U2_recovery_to_a_known_wallet[OF KNOWN] M)
  show ?thesis using CALL KIND by (simp add: adapter_move_def Let_def)
qed

section \<open>A typed command whose checks pass is applied\<close>

definition forward_upstream :: "trust_forward_command \<Rightarrow> trex_suite \<Rightarrow> trex_suite" where
  "forward_upstream command s =
     (if forward_moves (forward_action command)
      then s\<lparr>sx_balance := move_balance (sx_balance s) (forward_source command)
                               (forward_target command) (forward_amount command),
             sx_frozen := (sx_frozen s)
               (forward_source command :=
                  min (sx_frozen s (forward_source command))
                      (sx_balance s (forward_source command) - forward_amount command))\<rparr>
      else s)"

definition forward_custody_identity ::
  "adapter_state \<Rightarrow> trex_suite \<Rightarrow> trust_forward_command \<Rightarrow> trust_case_id \<Rightarrow> trex_identity"
where
  "forward_custody_identity ad s command =
     (if forward_action command = Legal_Seize
      then (ad_custody_identity ad)
             (forward_case command := trex_identity_of s (forward_subject command))
      else ad_custody_identity ad)"

theorem adapter_forward_applies:
  assumes LIVE: "unit_live U s"
      and AD: "forward_admitted (unit_view ad s) sender time command witness"
      and NARROW: "forward_action command = Legal_Seize \<longrightarrow> forward_custodian command = unit_adapter U"
      and JUDGMENT: "adapter_forward_judgment U ad s command"
      and OWNED: "list_all (adapter_owned ad s) (forward_touched command)"
      and BOUNDARY: "ad_recorded ad = None"
      and FREEZER: "unit_adapter U \<in> sx_members s Perm_Partial_Freezer"
                   "unit_adapter U \<in> sx_members s Perm_Address_Freezer"
      and MOVES: "forward_moves (forward_action command) \<longrightarrow>
                    \<not> sx_paused s \<and> unit_adapter U \<in> sx_members s Perm_Forced_Transfer \<and>
                    forward_source command \<noteq> 0 \<and> forward_target command \<noteq> 0 \<and>
                    trex_verified s (forward_target command) \<and>
                    forward_amount command \<le> sx_balance s (forward_source command) \<and>
                    unit_tracker_module U \<in> sx_modules s \<and> im_trackers_accept env \<and>
                    im_upstream_movement_ok env"
  shows "adapter_forward U env sender time command witness (ad, s) =
           Some (settled_adapter (forward_success_state (unit_view ad s) command witness)
                   (forward_touched command)
                   (ad\<lparr>ad_custody_identity := forward_custody_identity ad s command\<rparr>)
                   (forward_upstream command s),
                 mirrored_all (forward_success_state (unit_view ad s) command witness)
                   (forward_touched command) (forward_upstream command s))"
proof -
  let ?self = "unit_adapter U"
  let ?k = "forward_success_state (unit_view ad s) command witness"
  let ?touched = "forward_touched command"
  let ?s1 = "forward_upstream command s"
  have MOVE: "(if forward_moves (forward_action command)
               then adapter_move U env (forward_movement command) 0 ad s
               else Some (s, ad)) = Some (?s1, ad)"
  proof (cases "forward_moves (forward_action command)")
    case True
    have "adapter_move U env (forward_movement command) 0 ad s =
          Some (s\<lparr>sx_balance := move_balance (sx_balance s) (move_source (forward_movement command))
                                   (move_destination (forward_movement command))
                                   (move_amount (forward_movement command)),
                  sx_frozen := (sx_frozen s)
                    (move_source (forward_movement command) :=
                       min (sx_frozen s (move_source (forward_movement command)))
                           (sx_balance s (move_source (forward_movement command)) -
                            move_amount (forward_movement command)))\<rparr>,
                ad\<lparr>ad_recorded := None\<rparr>)"
      by (rule adapter_forced_move_applies) (use MOVES True in \<open>simp_all add: forward_movement_def\<close>)
    then show ?thesis
      using True by (simp add: forward_upstream_def forward_movement_def unrecorded_adapter_state[OF BOUNDARY])
  next
    case False
    then show ?thesis by (simp add: forward_upstream_def)
  qed
  have FREEZER1: "?self \<in> sx_members ?s1 Perm_Partial_Freezer"
      "?self \<in> sx_members ?s1 Perm_Address_Freezer"
    using FREEZER by (simp_all add: forward_upstream_def)
  have SETTLE: "adapter_settle ?self ?k ?touched
                  (ad\<lparr>ad_custody_identity :=
                        (if forward_action command = Legal_Seize
                         then (ad_custody_identity ad)
                                (forward_case command := trex_identity_of s (forward_subject command))
                         else ad_custody_identity ad)\<rparr>) ?s1 =
                Some (settled_adapter ?k ?touched
                        (ad\<lparr>ad_custody_identity := forward_custody_identity ad s command\<rparr>) ?s1,
                      mirrored_all ?k ?touched ?s1)"
    unfolding forward_custody_identity_def by (rule adapter_settle_applies[OF FREEZER1])
  have GUARD: "\<not> (\<not> unit_live U s \<or> \<not> forward_admitted (unit_view ad s) sender time command witness \<or>
                   (forward_action command = Legal_Seize \<and> forward_custodian command \<noteq> ?self) \<or>
                   \<not> adapter_forward_judgment U ad s command \<or>
                   (forward_moves (forward_action command) \<and> sx_paused s) \<or>
                   \<not> list_all (adapter_owned ad s) ?touched \<or> ad_recorded ad \<noteq> None)"
    using LIVE AD NARROW JUDGMENT OWNED BOUNDARY MOVES by auto
  show ?thesis
    unfolding adapter_forward_def Let_def prod.case
    by (simp only: if_not_P[OF GUARD] MOVE option.case prod.case SETTLE)
qed

text \<open>FREEZE and RESTRICT read neither the pause nor a movement permission.\<close>

theorem freeze_and_restrict_are_applied_while_paused:
  assumes LIVE: "unit_live U s"
      and AD: "forward_admitted (unit_view ad s) sender time command witness"
      and KIND: "\<not> forward_moves (forward_action command)"
      and OWNED: "adapter_owned ad s (forward_subject command)"
      and BOUNDARY: "ad_recorded ad = None"
      and FREEZER: "unit_adapter U \<in> sx_members s Perm_Partial_Freezer"
                   "unit_adapter U \<in> sx_members s Perm_Address_Freezer"
  shows "adapter_forward U env sender time command witness (ad, s) \<noteq> None"
proof -
  have ACTION: "forward_action command = Legal_Freeze \<or> forward_action command = Legal_Restrict"
    using KIND by (simp add: forward_moves_def)
  have J: "adapter_forward_judgment U ad s command"
    using ACTION by (auto simp: adapter_forward_judgment_def)
  have N: "forward_action command = Legal_Seize \<longrightarrow> forward_custodian command = unit_adapter U"
    using ACTION by auto
  have O: "list_all (adapter_owned ad s) (forward_touched command)"
    using KIND OWNED by (simp add: forward_touched_def)
  have M: "forward_moves (forward_action command) \<longrightarrow>
             \<not> sx_paused s \<and> unit_adapter U \<in> sx_members s Perm_Forced_Transfer \<and>
             forward_source command \<noteq> 0 \<and> forward_target command \<noteq> 0 \<and>
             trex_verified s (forward_target command) \<and>
             forward_amount command \<le> sx_balance s (forward_source command) \<and>
             unit_tracker_module U \<in> sx_modules s \<and> im_trackers_accept env \<and>
             im_upstream_movement_ok env"
    using KIND by simp
  show ?thesis using adapter_forward_applies[OF LIVE AD N J O BOUNDARY FREEZER M] by simp
qed

section \<open>A reversal whose checks pass is applied\<close>

definition reversal_upstream ::
  "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_reversal_command \<Rightarrow> trex_suite \<Rightarrow> trex_suite"
where
  "reversal_upstream self st command s =
     (case (if reversal_kind command = TRUST_RELEASE then reversal_movement self st command
            else None) of
        None \<Rightarrow> s
      | Some m \<Rightarrow>
          s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                             (move_amount m),
            sx_frozen := (sx_frozen s)
              (move_source m := min (sx_frozen s (move_source m))
                                   (sx_balance s (move_source m) - move_amount m))\<rparr>)"

lemma reversal_movement_shape:
  assumes "reversal_movement self st command = Some m"
  shows "move_source m = self \<and> move_kind m = Move_Forced"
  using assms by (auto simp: reversal_movement_def split: option.splits)

theorem adapter_reversal_applies:
  assumes LIVE: "unit_live U s"
      and AD: "reversal_admitted (unit_view ad s) sender time command witness"
      and JUDGMENT: "adapter_reversal_judgment U ad s command"
      and OWNED: "list_all (adapter_owned ad s)
                    (reversal_touched (unit_adapter U) (unit_view ad s) command)"
      and BOUNDARY: "ad_recorded ad = None"
      and FREEZER: "unit_adapter U \<in> sx_members s Perm_Partial_Freezer"
                   "unit_adapter U \<in> sx_members s Perm_Address_Freezer"
      and RELEASE: "reversal_kind command = TRUST_RELEASE \<longrightarrow>
                      \<not> sx_paused s \<and> unit_adapter U \<in> sx_members s Perm_Forced_Transfer \<and>
                      unit_adapter U \<noteq> 0 \<and> unit_tracker_module U \<in> sx_modules s \<and>
                      im_trackers_accept env \<and> im_upstream_movement_ok env \<and>
                      (\<exists>m. reversal_movement (unit_adapter U) (unit_view ad s) command = Some m \<and>
                           move_destination m \<noteq> 0 \<and> trex_verified s (move_destination m) \<and>
                           move_amount m \<le> sx_balance s (unit_adapter U))"
  shows "adapter_reversal U env sender time command witness (ad, s) =
           Some (settled_adapter (reversal_success_state (unit_view ad s) command witness)
                   (reversal_touched (unit_adapter U) (unit_view ad s) command) ad
                   (reversal_upstream (unit_adapter U) (unit_view ad s) command s),
                 mirrored_all (reversal_success_state (unit_view ad s) command witness)
                   (reversal_touched (unit_adapter U) (unit_view ad s) command)
                   (reversal_upstream (unit_adapter U) (unit_view ad s) command s))"
proof -
  let ?self = "unit_adapter U"
  let ?view = "unit_view ad s"
  let ?k = "reversal_success_state ?view command witness"
  let ?touched = "reversal_touched ?self ?view command"
  let ?s1 = "reversal_upstream ?self ?view command s"
  have MOVE: "(if reversal_kind command = TRUST_RELEASE
               then (case reversal_movement ?self ?view command of
                       None \<Rightarrow> None
                     | Some m \<Rightarrow> adapter_move U env m 0 ad s)
               else Some (s, ad)) = Some (?s1, ad)"
  proof (cases "reversal_kind command = TRUST_RELEASE")
    case True
    obtain m where M: "reversal_movement ?self ?view command = Some m"
        and DST: "move_destination m \<noteq> 0" and VERIFIED: "trex_verified s (move_destination m)"
        and ROOM: "move_amount m \<le> sx_balance s ?self"
      using RELEASE True by blast
    note SHAPE = reversal_movement_shape[OF M]
    have "adapter_move U env m 0 ad s =
          Some (s\<lparr>sx_balance := move_balance (sx_balance s) (move_source m) (move_destination m)
                                   (move_amount m),
                  sx_frozen := (sx_frozen s)
                    (move_source m := min (sx_frozen s (move_source m))
                                         (sx_balance s (move_source m) - move_amount m))\<rparr>,
                ad\<lparr>ad_recorded := None\<rparr>)"
      by (rule adapter_forced_move_applies) (use RELEASE True SHAPE DST VERIFIED ROOM in simp_all)
    then show ?thesis
      using True M by (simp add: reversal_upstream_def unrecorded_adapter_state[OF BOUNDARY])
  next
    case False
    then show ?thesis by (simp add: reversal_upstream_def)
  qed
  have SAME: "sx_members ?s1 = sx_members s"
    by (simp add: reversal_upstream_def split: option.splits)
  have FREEZER1: "?self \<in> sx_members ?s1 Perm_Partial_Freezer"
      "?self \<in> sx_members ?s1 Perm_Address_Freezer"
    using FREEZER SAME by simp_all
  have SETTLE: "adapter_settle ?self ?k ?touched ad ?s1 =
                Some (settled_adapter ?k ?touched ad ?s1, mirrored_all ?k ?touched ?s1)"
    by (rule adapter_settle_applies[OF FREEZER1])
  have GUARD: "\<not> (\<not> unit_live U s \<or> \<not> reversal_admitted ?view sender time command witness \<or>
                   \<not> adapter_reversal_judgment U ad s command \<or>
                   (reversal_kind command = TRUST_RELEASE \<and> sx_paused s) \<or>
                   \<not> list_all (adapter_owned ad s) ?touched \<or> ad_recorded ad \<noteq> None)"
    using LIVE AD JUDGMENT OWNED BOUNDARY RELEASE by auto
  show ?thesis
    unfolding adapter_reversal_def Let_def prod.case
    by (simp only: if_not_P[OF GUARD] MOVE option.case prod.case SETTLE)
qed

section \<open>A holding operation whose checks pass is applied\<close>

definition supply_upstream :: "trust_holding_command \<Rightarrow> trex_suite \<Rightarrow> trex_suite" where
  "supply_upstream command s =
     (let account = holding_account command; amount = holding_amount command;
          counterparty = holding_counterparty command
      in case holding_operation command of
           TRUST_ISSUE \<Rightarrow>
             s\<lparr>sx_balance := (sx_balance s)(account := sx_balance s account + amount),
               sx_native_supply := sx_native_supply s + amount\<rparr>
         | TRUST_REDEEM \<Rightarrow>
             s\<lparr>sx_balance := (sx_balance s)(account := sx_balance s account - amount),
               sx_native_supply := sx_native_supply s - amount,
               sx_frozen := (sx_frozen s)
                 (account := min (sx_frozen s account) (sx_balance s account - amount))\<rparr>
         | TRUST_REKEY \<Rightarrow>
             s\<lparr>sx_balance := move_balance (sx_balance s) account counterparty (sx_balance s account),
               sx_frozen := (sx_frozen s)
                 (account := 0, counterparty := sx_frozen s counterparty + sx_frozen s account),
               sx_address_frozen :=
                 (if sx_address_frozen s account
                  then (sx_address_frozen s)(account := False, counterparty := True)
                  else sx_address_frozen s),
               sx_revoked :=
                 (if trex_locally_active s account then (sx_revoked s)(account := True)
                  else sx_revoked s)\<rparr>)"

theorem adapter_supply_applies:
  assumes LIVE: "unit_live U s"
      and AD: "holding_admitted (unit_adapter U) (adapter_answers U env ad s) (unit_view ad s) sender time command"
      and REKEY: "holding_operation command = TRUST_REKEY \<longrightarrow>
                    holding_account command \<noteq> unit_adapter U \<and> \<not> sx_paused s \<and>
                    (trex_locally_active s (holding_account command) \<longrightarrow>
                       sx_token s \<in> sx_members s Perm_Registry_Agent)"
      and OWNED: "list_all (adapter_owned ad s) (supply_touched command)"
      and BOUNDARY: "ad_recorded ad = None"
      and FREEZER: "unit_adapter U \<in> sx_members s Perm_Partial_Freezer"
                   "unit_adapter U \<in> sx_members s Perm_Address_Freezer"
      and PERM: "unit_adapter U \<in> sx_members s
                   (case holding_operation command of
                      TRUST_ISSUE \<Rightarrow> Perm_Minter | TRUST_REDEEM \<Rightarrow> Perm_Burner
                    | TRUST_REKEY \<Rightarrow> Perm_Recovery)"
      and TRACKER: "unit_tracker_module U \<in> sx_modules s" and ACCEPT: "im_trackers_accept env"
      and ISSUE_LIMIT: "holding_operation command = TRUST_ISSUE \<Longrightarrow>
                         trex_total_supply s + holding_amount command \<le> uint256_limit"
      and UPSTREAM: "im_upstream_movement_ok env"
  shows "adapter_supply U env sender time command witness (ad, s) =
           Some (settled_adapter (holding_success_state (unit_view ad s) command witness)
                   (supply_touched command) ad (supply_upstream command s),
                 mirrored_all (holding_success_state (unit_view ad s) command witness)
                   (supply_touched command) (supply_upstream command s))"
proof -
  let ?self = "unit_adapter U"
  let ?view = "unit_view ad s"
  let ?answers = "adapter_answers U env ad s"
  let ?k = "holding_success_state ?view command witness"
  let ?touched = "supply_touched command"
  let ?s1 = "supply_upstream command s"
  let ?m = "supply_movement s command"
  let ?account = "holding_account command"
  have FIELDS: "holding_field_rules ?self ?view command"
    and STATE: "holding_state_rules ?view command"
    using AD by (simp_all add: holding_admitted_def)
  have NZ: "?account \<noteq> 0" and POSITIVE: "0 < holding_amount command"
    using FIELDS by (simp_all add: holding_field_rules_def)
  have MOVE: "adapter_move U env ?m (trex_identity_of s ?account) ad s = Some (?s1, ad)"
  proof (cases "holding_operation command")
    case TRUST_ISSUE
    note C = issue_consults_policy_then_identity[OF AD TRUST_ISSUE]
    have VERIFIED: "trex_verified s ?account"
      using C TRUST_ISSUE
      by (simp add: adapter_answer_applicable holding_consultation_def holding_operation_code_def)
    have RULES: "trex_can_transfer (unit_hooks U env) ad s ?m"
      using C TRUST_ISSUE
      by (simp add: adapter_answer_applicable holding_consultation_def holding_operation_code_def
          supply_movement_def)
    have "adapter_move U env ?m (trex_identity_of s ?account) ad s =
          Some (s\<lparr>sx_balance := (sx_balance s)
                    (move_destination ?m := sx_balance s (move_destination ?m) + move_amount ?m),
                  sx_native_supply := sx_native_supply s + move_amount ?m\<rparr>,
                ad\<lparr>ad_recorded := None\<rparr>)"
      by (rule adapter_mint_move_applies)
         (use PERM NZ VERIFIED RULES TRACKER ACCEPT UPSTREAM TRUST_ISSUE in \<open>simp_all add: supply_movement_def\<close>)
    then show ?thesis
      using TRUST_ISSUE
      by (simp add: supply_upstream_def supply_movement_def Let_def unrecorded_adapter_state[OF BOUNDARY])
  next
    case TRUST_REDEEM
    have "holding_amount command \<le> ordinary_available ?view ?account"
      using STATE TRUST_REDEEM by (simp add: holding_state_rules_def)
    then have ROOM: "holding_amount command \<le> sx_balance s ?account"
      by (simp add: ordinary_available_def unit_view_fields)
    have "adapter_move U env ?m (trex_identity_of s ?account) ad s =
          Some (s\<lparr>sx_balance := (sx_balance s)
                    (move_source ?m := sx_balance s (move_source ?m) - move_amount ?m),
                  sx_native_supply := sx_native_supply s - move_amount ?m,
                  sx_frozen := (sx_frozen s)
                    (move_source ?m := min (sx_frozen s (move_source ?m))
                                          (sx_balance s (move_source ?m) - move_amount ?m))\<rparr>,
                ad\<lparr>ad_recorded := None\<rparr>)"
      by (rule adapter_burn_move_applies)
         (use PERM NZ ROOM TRACKER ACCEPT UPSTREAM TRUST_REDEEM in \<open>simp_all add: supply_movement_def\<close>)
    then show ?thesis
      using TRUST_REDEEM
      by (simp add: supply_upstream_def supply_movement_def Let_def unrecorded_adapter_state[OF BOUNDARY])
  next
    case TRUST_REKEY
    note J = adapter_rekey_judgment[OF AD TRUST_REKEY]
    have PARTS: "holding_counterparty command \<noteq> 0" "holding_counterparty command \<noteq> ?account"
        "holding_amount command \<le> sx_balance s ?account"
      using FIELDS STATE TRUST_REKEY
      by (simp_all add: holding_field_rules_def holding_state_rules_def unit_view_fields)
    have HELD: "sx_balance s ?account \<noteq> 0" using PARTS(3) POSITIVE by simp
    have "adapter_move U env ?m (trex_identity_of s ?account) ad s =
          Some (s\<lparr>sx_balance := move_balance (sx_balance s) (move_source ?m) (move_destination ?m)
                                   (sx_balance s (move_source ?m)),
                  sx_frozen := (sx_frozen s)
                    (move_source ?m := 0,
                     move_destination ?m := sx_frozen s (move_destination ?m) +
                                            sx_frozen s (move_source ?m)),
                  sx_address_frozen :=
                    (if sx_address_frozen s (move_source ?m)
                     then (sx_address_frozen s)(move_source ?m := False, move_destination ?m := True)
                     else sx_address_frozen s),
                  sx_revoked :=
                    (if trex_locally_active s (move_source ?m)
                     then (sx_revoked s)(move_source ?m := True) else sx_revoked s)\<rparr>,
                ad\<lparr>ad_recorded := None\<rparr>)"
      by (rule adapter_recovery_move_applies)
         (use PERM NZ PARTS HELD J REKEY TRACKER ACCEPT UPSTREAM TRUST_REKEY in
            \<open>simp_all add: supply_movement_def\<close>)
    then show ?thesis
      using TRUST_REKEY
      by (simp add: supply_upstream_def supply_movement_def Let_def unrecorded_adapter_state[OF BOUNDARY])
  qed
  have SAME: "sx_members ?s1 = sx_members s"
    by (cases "holding_operation command") (simp_all add: supply_upstream_def Let_def)
  have FREEZER1: "?self \<in> sx_members ?s1 Perm_Partial_Freezer"
      "?self \<in> sx_members ?s1 Perm_Address_Freezer"
    using FREEZER SAME by simp_all
  have SETTLE: "adapter_settle ?self ?k ?touched ad ?s1 =
                Some (settled_adapter ?k ?touched ad ?s1, mirrored_all ?k ?touched ?s1)"
    by (rule adapter_settle_applies[OF FREEZER1])
  have GUARD: "\<not> (\<not> unit_live U s \<or> \<not> holding_admitted ?self ?answers ?view sender time command \<or>
                   (holding_operation command = TRUST_ISSUE \<and>
                     uint256_limit < trex_total_supply s + holding_amount command) \<or>
                   (holding_operation command = TRUST_REKEY \<and> sx_paused s) \<or>
                   \<not> list_all (adapter_owned ad s) ?touched \<or> ad_recorded ad \<noteq> None)"
    using LIVE AD REKEY ISSUE_LIMIT OWNED BOUNDARY by auto
  show ?thesis
    unfolding adapter_supply_def Let_def prod.case
    by (simp only: if_not_P[OF GUARD] MOVE option.case prod.case SETTLE)
qed

theorem applied_holding_is_the_kernel_transition:
  assumes "adapter_supply U env sender time command witness (ad, s) = Some (ad', s')"
  shows "unit_view ad' s' =
    holding_transition (unit_adapter U) (adapter_answers U env ad s) (unit_view ad s)
      sender time command witness"
  using adapter_supply_refines_kernel(1,2)[OF assms] by (simp add: holding_transition_def)

section \<open>Failure before movement tracking\<close>

lemma adapter_move_refuses_upstream_processing_failure:
  assumes FAILURE: "\<not> im_upstream_movement_ok env"
  shows "adapter_move U env m holder ad s = None"
proof -
  let ?hooks = "unit_hooks U env"
  let ?self = "unit_adapter U"
  let ?src = "move_source m"
  let ?dst = "move_destination m"
  let ?amount = "move_amount m"
  let ?armed = "ad\<lparr>ad_recorded := Some m\<rparr>"
  note NO_TRACKING = upstream_movement_processing_failure_prevents_tracking[OF FAILURE]
  have no_application: "result = None"
    if "\<And>s' ad'. result \<noteq> Some (s', ad')" for result
  proof (cases result)
    case None
    then show ?thesis by simp
  next
    case (Some pair)
    obtain s' ad' where PAIR: "pair = (s', ad')" by (cases pair)
    show ?thesis using Some PAIR that[of s' ad'] by simp
  qed
  have FORCED: "trex_forced_transfer ?hooks ?self ?src ?dst ?amount s ?armed = None"
    by (rule no_application) (simp add: U1_forced_transfer NO_TRACKING)
  have MINT: "trex_mint ?hooks ?self ?dst ?amount s ?armed = None"
    by (rule no_application) (simp add: U3_issuance NO_TRACKING)
  have BURN: "trex_burn ?hooks ?self ?src ?amount s ?armed = None"
    by (rule no_application) (simp add: U4_burn NO_TRACKING)
  have RECOVERY: "trex_recovery ?hooks ?self ?src ?dst holder s ?armed = None"
    by (rule no_application) (auto dest: U2_recovery_gates simp: NO_TRACKING)
  show ?thesis
    by (cases "move_kind m") (simp_all add: adapter_move_def Let_def FORCED MINT BURN RECOVERY)
qed

lemma adapter_supply_refuses_upstream_movement_failure:
  assumes "\<not> im_upstream_movement_ok env"
  shows "adapter_supply U env sender time command witness (ad, s) = None"
  by (simp add: adapter_supply_def Let_def adapter_move_refuses_upstream_processing_failure[OF assms]
      cong: if_cong)

theorem upstream_movement_failure_rolls_back_unit_operation:
  assumes FAILURE: "\<not> im_upstream_movement_ok env"
  shows "forward_moves (forward_action command) \<Longrightarrow>
           unit_transaction_state U [Unit_Forward env sender time command witness] (ad, s) = (ad, s)"
    and "reversal_kind reversal = TRUST_RELEASE \<Longrightarrow>
           unit_transaction_state U [Unit_Reversal env sender time reversal reversal_witness] (ad, s) = (ad, s)"
    and "unit_transaction_state U [Unit_Holding env sender time holding holding_witness] (ad, s) = (ad, s)"
proof -
  note REFUSED = adapter_move_refuses_upstream_processing_failure[OF FAILURE]
  show "unit_transaction_state U [Unit_Forward env sender time command witness] (ad, s) = (ad, s)"
    if "forward_moves (forward_action command)"
  proof -
    have "adapter_forward U env sender time command witness (ad, s) = None"
      using that by (simp add: adapter_forward_def Let_def REFUSED cong: if_cong)
    then show ?thesis by (simp add: unit_transaction_state_def unit_step_def)
  qed
  show "unit_transaction_state U [Unit_Reversal env sender time reversal reversal_witness] (ad, s) = (ad, s)"
    if "reversal_kind reversal = TRUST_RELEASE"
  proof -
    have "adapter_reversal U env sender time reversal reversal_witness (ad, s) = None"
      using that by (auto simp: adapter_reversal_def Let_def REFUSED split: if_splits option.splits)
    then show ?thesis by (simp add: unit_transaction_state_def unit_step_def)
  qed
  show "unit_transaction_state U [Unit_Holding env sender time holding holding_witness] (ad, s) = (ad, s)"
    using adapter_supply_refuses_upstream_movement_failure[OF FAILURE]
    by (simp add: unit_transaction_state_def unit_step_def)
qed

end
