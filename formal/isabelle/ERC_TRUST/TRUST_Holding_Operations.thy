(*
  Typed holding operations of kernel version 3: ISSUE, REDEEM, and REKEY.

  A holding operation is authorized by an issuer authority kept in a register
  apart from the command authorities, carries an operation identifier and a
  holding nonce that are consumed once, and writes only balances, the total
  supply, its two replay keys, and its receipt hash.  ISSUE and REDEEM change
  the balance of one account and the total supply.  REKEY moves the whole
  balance of one wallet to another and leaves the total supply as it is.  The
  two wallets of a REKEY have one holder under the same-holder judgment of the
  IDENTITY binding, an assumption the model states and does not prove.

  ISSUE consults the POLICY and then the IDENTITY binding about the receiving
  account.  REDEEM consults no binding and stops at the ordinary capacity of
  its account.  REKEY consults the IDENTITY binding about the two wallets and
  is admitted only on an endpoint whose IDENTITY binding judges holders.

  The endpoint address is a parameter of the admission predicate: it is fixed
  for an endpoint and no operation can change it.  The answers of the bound
  dependencies are an input of the admission predicate.

  The admission predicate checks that a holding request carries the domain of
  kernel version 3 and that its operation identifier is the identifier derived
  from the request.  The model has no chain identifier, so the identifier check
  accepts the derivation under any chain identifier and does not tell two
  chains apart.  The typed commands keep the convention of the kernel model:
  their domain and their identifiers are outside its admission predicates.  The
  predicate says whether a request is admitted, not which reason a refusal
  reports or in which order the checks run.
*)

theory TRUST_Holding_Operations
  imports TRUST_Dependency_Consultation
begin

section \<open>Replay keys, issuer authority, dependency currentness, validity window\<close>

definition holding_nonce_key :: "trust_holding_command \<Rightarrow> trust_nonce_key" where
  "holding_nonce_key command =
     (holding_authority_ref command, holding_authority_epoch command, holding_nonce command)"

definition issuer_authority_admits ::
  "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> trust_authority_ref \<Rightarrow> nat \<Rightarrow> bool"
where
  "issuer_authority_admits st sender ref epoch \<longleftrightarrow>
     (case issuer_authorities st ref of
        None \<Rightarrow> False
      | Some authority \<Rightarrow>
          authority_epoch authority = epoch \<and>
          authority_active authority \<and>
          authority_account authority = sender)"

definition holding_authorized ::
  "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> trust_holding_command \<Rightarrow> bool"
where
  "holding_authorized st sender command \<longleftrightarrow>
     issuer_authority_admits st sender
       (holding_authority_ref command) (holding_authority_epoch command)"

definition holding_current_dependency ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> bool"
where
  "holding_current_dependency st command \<longleftrightarrow>
     holding_dependency_root command = dependency_root st \<and>
     holding_dependency_epoch command = dependency_epoch st"

definition holding_fresh ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> bool"
where
  "holding_fresh st command \<longleftrightarrow>
     holding_receipt_hashes st (holding_operation_id command) = None \<and>
     holding_nonce_key command \<notin> holding_consumed_nonces st"

definition holding_in_window :: "nat \<Rightarrow> trust_holding_command \<Rightarrow> bool" where
  "holding_in_window time command \<longleftrightarrow>
     within_window time (holding_valid_after command) (holding_valid_before command)"

section \<open>Field and role rules, state rules\<close>

definition uint256_limit :: nat where
  "uint256_limit = 2 ^ 256 - 1"

text \<open>The custodian of an active custody record.\<close>

definition active_custodian :: "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> bool" where
  "active_custodian st account \<longleftrightarrow>
     (\<exists>case_id custody. custody_records st case_id = Some custody \<and>
        custody_active custody \<and> custody_custodian custody = account)"

text \<open>
  The field and role rules read the request, the endpoint address, the custody
  records, and the holder-judgment record of the IDENTITY binding.  Neither the
  account nor the counterparty of a REKEY is the endpoint or the custodian of
  an active custody record.  For the account both conditions stand beside the
  state rule that it carries no custody backing, and neither is derived from
  it.
\<close>

definition holding_field_rules ::
  "trust_address \<Rightarrow> trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> bool"
where
  "holding_field_rules endpoint st command \<longleftrightarrow>
     holding_reference_commitment command \<noteq> 0 \<and>
     holding_account command \<noteq> 0 \<and>
     holding_amount command > 0 \<and>
     (case holding_operation command of
        TRUST_ISSUE \<Rightarrow> holding_counterparty command = 0
      | TRUST_REDEEM \<Rightarrow> holding_counterparty command = 0
      | TRUST_REKEY \<Rightarrow>
          holding_counterparty command \<noteq> 0 \<and>
          holding_counterparty command \<noteq> holding_account command \<and>
          holding_account command \<noteq> endpoint \<and>
          \<not> active_custodian st (holding_account command) \<and>
          holding_counterparty command \<noteq> endpoint \<and>
          \<not> active_custodian st (holding_counterparty command) \<and>
          identity_judges_holders st)"

text \<open>
  The state rules.  The ordinary capacity of an account is its balance less
  its custody backing and its frozen target, or zero if that is negative.
\<close>

definition holding_state_rules ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> bool"
where
  "holding_state_rules st command \<longleftrightarrow>
     (case holding_operation command of
        TRUST_ISSUE \<Rightarrow>
          \<not> restriction_flags st (holding_account command) \<and>
          compositional_total_supply st + holding_amount command \<le> uint256_limit
      | TRUST_REDEEM \<Rightarrow>
          \<not> restriction_flags st (holding_account command) \<and>
          holding_amount command \<le> ordinary_available st (holding_account command)
      | TRUST_REKEY \<Rightarrow>
          \<not> restriction_flags st (holding_account command) \<and>
          head_action (freeze_heads st (holding_account command)) = None \<and>
          head_action (restriction_heads st (holding_account command)) = None \<and>
          frozen_targets st (holding_account command) = 0 \<and>
          custody_backing st (holding_account command) = 0 \<and>
          \<not> restriction_flags st (holding_counterparty command) \<and>
          head_action (freeze_heads st (holding_counterparty command)) = None \<and>
          head_action (restriction_heads st (holding_counterparty command)) = None \<and>
          frozen_targets st (holding_counterparty command) = 0 \<and>
          holding_amount command \<le> physical_balances st (holding_account command))"

theorem ordinary_available_is_the_ordinary_capacity:
  "ordinary_available st account =
     physical_balances st account - custody_backing st account - frozen_targets st account"
  by (simp add: ordinary_available_def required_floor_def own_frozen_floor_def own_physical_def
      min_def)

section \<open>Consultations\<close>

fun solidity_holding_code :: "trust_holding_kind \<Rightarrow> nat" where
  "solidity_holding_code TRUST_ISSUE = 0"
| "solidity_holding_code TRUST_REDEEM = 1"
| "solidity_holding_code TRUST_REKEY = 2"

definition holding_operation_code :: "trust_holding_kind \<Rightarrow> nat" where
  "holding_operation_code kind = 64 + solidity_holding_code kind"

theorem holding_operation_codes:
  "holding_operation_code TRUST_ISSUE = 64 \<and> holding_operation_code TRUST_REDEEM = 65 \<and>
   holding_operation_code TRUST_REKEY = 66"
  by (simp add: holding_operation_code_def)

theorem operation_codes_of_the_three_request_kinds_are_disjoint:
  "solidity_action_code act < 64 \<and>
   64 \<le> holding_operation_code hk \<and> holding_operation_code hk < 128 \<and>
   128 \<le> reversal_operation_code rk"
  by (cases act; cases hk)
     (simp_all add: holding_operation_code_def reversal_operation_code_def)

theorem rekey_is_a_holder_judgment_operation_and_issue_and_redeem_are_not:
  "holder_judgment_operation (holding_operation_code TRUST_REKEY) \<and>
   \<not> holder_judgment_operation (holding_operation_code TRUST_ISSUE) \<and>
   \<not> holder_judgment_operation (holding_operation_code TRUST_REDEEM)"
  by (simp add: holder_judgment_operation_def holding_operation_code_def)

definition holding_consultation ::
  "trust_binding_kind \<Rightarrow> trust_holding_command \<Rightarrow> trust_consultation"
where
  "holding_consultation kind command =
     \<lparr>consultation_kind = kind,
      consultation_operation = holding_operation_code (holding_operation command),
      consultation_subject = holding_account command,
      consultation_destination = holding_account command,
      consultation_amount = holding_amount command\<rparr>"

definition rekey_consultation ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> trust_consultation"
where
  "rekey_consultation st command =
     \<lparr>consultation_kind = TRUST_IDENTITY,
      consultation_operation = holding_operation_code TRUST_REKEY,
      consultation_subject = holding_account command,
      consultation_destination = holding_counterparty command,
      consultation_amount = physical_balances st (holding_account command)\<rparr>"

definition holding_consultations ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> trust_consultation list"
where
  "holding_consultations st command =
     (case holding_operation command of
        TRUST_ISSUE \<Rightarrow>
          [holding_consultation TRUST_POLICY command, holding_consultation TRUST_IDENTITY command]
      | TRUST_REDEEM \<Rightarrow> []
      | TRUST_REKEY \<Rightarrow> [rekey_consultation st command])"

section \<open>Domain and operation identifier\<close>

text \<open>
  The first two checks of a holding request: the request carries the domain
  of kernel version 3, and its operation identifier is the identifier derived
  from the request.  The preimage of a command identifier is the domain, the
  endpoint address, the chain identifier, and the words of the request.  The
  preimage of a holding operation identifier carries a tag between the domain
  and the endpoint address, and its request words have the identifier set to
  zero.  The tag is not an address, so the two preimages differ in their
  second word whatever the lengths of the requests.  The model takes the
  derived identifier as the injective encoding of its preimage words and does
  not claim its value.  It has no chain identifier: a request is identified
  when its identifier is the derivation under some chain identifier.
\<close>

definition trust_domain_v3 :: trust_hash where
  "trust_domain_v3 =
     87353572529006721867241710376449496248777512241904725651036384083982254289742"

definition holding_operation_tag :: nat where
  "holding_operation_tag =
     32531948806586821014937201978625132684467413551770491614866792113632928280865"

definition command_identifier_preimage ::
  "trust_hash \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> nat list \<Rightarrow> nat list"
where
  "command_identifier_preimage domain endpoint chain request_words =
     domain # endpoint # chain # request_words"

definition holding_identifier_preimage ::
  "trust_hash \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> nat list \<Rightarrow> nat list"
where
  "holding_identifier_preimage domain endpoint chain request_words =
     domain # holding_operation_tag # endpoint # chain # request_words"

text \<open>The fourteen words of a holding request in declared order.\<close>

definition holding_request_words :: "trust_holding_command \<Rightarrow> nat list" where
  "holding_request_words command =
     [holding_domain command, holding_operation_id command,
      solidity_holding_code (holding_operation command),
      holding_account command, holding_counterparty command, holding_amount command,
      holding_dependency_root command, holding_dependency_epoch command,
      holding_reference_commitment command, holding_authority_ref command,
      holding_authority_epoch command, holding_nonce command,
      holding_valid_after command, holding_valid_before command]"

definition holding_operation_id_preimage ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command \<Rightarrow> nat list"
where
  "holding_operation_id_preimage endpoint chain command =
     holding_identifier_preimage (holding_domain command) endpoint chain
       (holding_request_words (command\<lparr>holding_operation_id := 0\<rparr>))"

definition holding_operation_id_derivation ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command \<Rightarrow> trust_action_id"
where
  "holding_operation_id_derivation endpoint chain command =
     list_encode (holding_operation_id_preimage endpoint chain command)"

definition holding_request_identified ::
  "trust_address \<Rightarrow> trust_holding_command \<Rightarrow> bool"
where
  "holding_request_identified endpoint command \<longleftrightarrow>
     holding_domain command = trust_domain_v3 \<and>
     (\<exists>chain. holding_operation_id command = holding_operation_id_derivation endpoint chain command)"

text \<open>A caller completes a request by writing the derived identifier into it.\<close>

definition complete_holding_request ::
  "trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command \<Rightarrow> trust_holding_command"
where
  "complete_holding_request endpoint chain command =
     command\<lparr>holding_operation_id := holding_operation_id_derivation endpoint chain command\<rparr>"

section \<open>Admission and effect\<close>

definition holding_admitted ::
  "trust_address \<Rightarrow> trust_dependency_answers \<Rightarrow> trust_compositional_state \<Rightarrow>
   trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command \<Rightarrow> bool"
where
  "holding_admitted endpoint answers st sender time command \<longleftrightarrow>
     holding_request_identified endpoint command \<and>
     holding_field_rules endpoint st command \<and>
     holding_state_rules st command \<and>
     holding_fresh st command \<and>
     holding_authorized st sender command \<and>
     holding_current_dependency st command \<and>
     holding_in_window time command \<and>
     list_all (consultation_applicable answers) (holding_consultations st command)"

definition issue_effect ::
  "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_compositional_state"
where
  "issue_effect st account amount =
     st\<lparr>physical_balances :=
          (physical_balances st)(account := physical_balances st account + amount),
        compositional_total_supply := compositional_total_supply st + amount\<rparr>"

definition redeem_effect ::
  "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> nat \<Rightarrow> trust_compositional_state"
where
  "redeem_effect st account amount =
     st\<lparr>physical_balances :=
          (physical_balances st)(account := physical_balances st account - amount),
        compositional_total_supply := compositional_total_supply st - amount\<rparr>"

definition rekey_effect ::
  "trust_compositional_state \<Rightarrow> trust_address \<Rightarrow> trust_address \<Rightarrow> trust_compositional_state"
where
  "rekey_effect st account counterparty =
     st\<lparr>physical_balances :=
          move_balance (physical_balances st) account counterparty
            (physical_balances st account)\<rparr>"

definition holding_balance_effect ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> trust_compositional_state"
where
  "holding_balance_effect st command =
     (case holding_operation command of
        TRUST_ISSUE \<Rightarrow> issue_effect st (holding_account command) (holding_amount command)
      | TRUST_REDEEM \<Rightarrow> redeem_effect st (holding_account command) (holding_amount command)
      | TRUST_REKEY \<Rightarrow>
          rekey_effect st (holding_account command) (holding_counterparty command))"

definition holding_support :: "trust_holding_command \<Rightarrow> trust_address set" where
  "holding_support command =
     (case holding_operation command of
        TRUST_REKEY \<Rightarrow> {holding_account command, holding_counterparty command}
      | _ \<Rightarrow> {holding_account command})"

section \<open>The holding receipt\<close>

text \<open>
  The fields of a holding receipt in declared order.  The endpoint emits them
  in the event of the operation and stores only the receipt hash.  The model
  takes the state commitment and the receipt hash as injective encodings of
  their preimage words, which is all it needs from them; it does not claim the
  value of either hash.  The first word of each preimage is the domain the
  request carries.
\<close>

record trust_holding_receipt =
  holding_receipt_operation_id :: trust_action_id
  holding_receipt_operation :: nat
  holding_receipt_account :: trust_address
  holding_receipt_counterparty :: trust_address
  holding_receipt_amount :: nat
  holding_receipt_reference_commitment :: trust_hash
  holding_receipt_authority_ref :: trust_authority_ref
  holding_receipt_dependency_root :: trust_hash
  holding_receipt_assessment_evidence :: trust_hash
  holding_receipt_state_commitment :: trust_hash
  holding_receipt_account_balance_before :: nat
  holding_receipt_account_balance_after :: nat
  holding_receipt_counterparty_balance_before :: nat
  holding_receipt_counterparty_balance_after :: nat
  holding_receipt_total_supply_before :: nat
  holding_receipt_total_supply_after :: nat
  holding_receipt_hash :: trust_hash

definition holding_receipt_tag :: nat where
  "holding_receipt_tag =
     10439409802571327508913586687530503743807503322997084332552937231480353594940"

definition holding_state_commitment ::
  "trust_hash \<Rightarrow> nat \<Rightarrow> nat \<Rightarrow> nat \<Rightarrow> nat \<Rightarrow> nat \<Rightarrow> nat \<Rightarrow> trust_hash"
where
  "holding_state_commitment domain account_before account_after
     counterparty_before counterparty_after supply_before supply_after =
     list_encode [domain, account_before, account_after, counterparty_before,
       counterparty_after, supply_before, supply_after]"

definition holding_receipt_preimage :: "trust_hash \<Rightarrow> trust_holding_receipt \<Rightarrow> nat list" where
  "holding_receipt_preimage domain receipt =
     [domain, holding_receipt_tag,
      holding_receipt_operation_id receipt,
      holding_receipt_operation receipt,
      holding_receipt_account receipt,
      holding_receipt_counterparty receipt,
      holding_receipt_amount receipt,
      holding_receipt_reference_commitment receipt,
      holding_receipt_authority_ref receipt,
      holding_receipt_dependency_root receipt,
      holding_receipt_assessment_evidence receipt,
      holding_receipt_state_commitment receipt]"

definition holding_receipt_commitment :: "trust_hash \<Rightarrow> trust_holding_receipt \<Rightarrow> trust_hash" where
  "holding_receipt_commitment domain receipt =
     list_encode (holding_receipt_preimage domain receipt)"

text \<open>The amount an operation moves: the request amount of an ISSUE or a REDEEM, and
  the balance of the account at execution for a REKEY.\<close>

definition holding_moved_amount ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> nat"
where
  "holding_moved_amount st command =
     (case holding_operation command of
        TRUST_REKEY \<Rightarrow> physical_balances st (holding_account command)
      | _ \<Rightarrow> holding_amount command)"

text \<open>Both balances of a zero counterparty are taken as zero.\<close>

definition holding_counterparty_balance ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> nat"
where
  "holding_counterparty_balance st command =
     (if holding_counterparty command = 0 then 0
      else physical_balances st (holding_counterparty command))"

definition holding_receipt_of ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> trust_holding_witness \<Rightarrow>
   trust_holding_receipt"
where
  "holding_receipt_of st command witness =
     (let after = holding_balance_effect st command;
          body =
            \<lparr>holding_receipt_operation_id = holding_operation_id command,
             holding_receipt_operation = solidity_holding_code (holding_operation command),
             holding_receipt_account = holding_account command,
             holding_receipt_counterparty = holding_counterparty command,
             holding_receipt_amount = holding_moved_amount st command,
             holding_receipt_reference_commitment = holding_reference_commitment command,
             holding_receipt_authority_ref = holding_authority_ref command,
             holding_receipt_dependency_root = holding_dependency_root command,
             holding_receipt_assessment_evidence =
               (case holding_operation command of
                  TRUST_REDEEM \<Rightarrow> 0
                | _ \<Rightarrow> holding_witness_evidence_hash witness),
             holding_receipt_state_commitment =
               holding_state_commitment (holding_domain command)
                 (physical_balances st (holding_account command))
                 (physical_balances after (holding_account command))
                 (holding_counterparty_balance st command)
                 (holding_counterparty_balance after command)
                 (compositional_total_supply st)
                 (compositional_total_supply after),
             holding_receipt_account_balance_before =
               physical_balances st (holding_account command),
             holding_receipt_account_balance_after =
               physical_balances after (holding_account command),
             holding_receipt_counterparty_balance_before =
               holding_counterparty_balance st command,
             holding_receipt_counterparty_balance_after =
               holding_counterparty_balance after command,
             holding_receipt_total_supply_before = compositional_total_supply st,
             holding_receipt_total_supply_after = compositional_total_supply after,
             holding_receipt_hash = 0\<rparr>
      in body\<lparr>holding_receipt_hash :=
                holding_receipt_commitment (holding_domain command) body\<rparr>)"

section \<open>Success state and transition\<close>

definition holding_success_state ::
  "trust_compositional_state \<Rightarrow> trust_holding_command \<Rightarrow> trust_holding_witness \<Rightarrow>
   trust_compositional_state"
where
  "holding_success_state st command witness =
     (holding_balance_effect st command)\<lparr>
        holding_consumed_nonces :=
          insert (holding_nonce_key command) (holding_consumed_nonces st),
        holding_receipt_hashes :=
          (holding_receipt_hashes st)
            (holding_operation_id command :=
               Some (holding_receipt_hash (holding_receipt_of st command witness)))\<rparr>"

definition holding_transition ::
  "trust_address \<Rightarrow> trust_dependency_answers \<Rightarrow> trust_compositional_state \<Rightarrow>
   trust_address \<Rightarrow> nat \<Rightarrow> trust_holding_command \<Rightarrow> trust_holding_witness \<Rightarrow>
   trust_compositional_state"
where
  "holding_transition endpoint answers st sender time command witness =
     (if holding_admitted endpoint answers st sender time command
      then holding_success_state st command witness else st)"

definition rotate_issuer_authority ::
  "trust_compositional_state \<Rightarrow> trust_authority_ref \<Rightarrow> trust_address \<Rightarrow> bool \<Rightarrow>
   trust_compositional_state"
where
  "rotate_issuer_authority st ref account active =
     st\<lparr>issuer_authorities := (issuer_authorities st)
          (ref := Some
            \<lparr>authority_account = account,
             authority_epoch =
               (case issuer_authorities st ref of
                  Some authority \<Rightarrow> authority_epoch authority | None \<Rightarrow> 0) + 1,
             authority_active = active\<rparr>)\<rparr>"

section \<open>Failure is a full-state stutter\<close>

theorem rejected_holding_is_full_state_stutter:
  assumes "\<not> holding_admitted endpoint answers st sender time command"
  shows "holding_transition endpoint answers st sender time command witness = st"
  using assms by (simp add: holding_transition_def)

theorem denied_issue_is_full_state_stutter:
  assumes "holding_operation command = TRUST_ISSUE"
      and "\<not> consultation_applicable answers (holding_consultation TRUST_POLICY command) \<or>
           \<not> consultation_applicable answers (holding_consultation TRUST_IDENTITY command)"
  shows "holding_transition endpoint answers st sender time command witness = st"
  using assms by (auto simp: holding_transition_def holding_admitted_def holding_consultations_def)

theorem rekey_denied_by_identity_is_full_state_stutter:
  assumes "holding_operation command = TRUST_REKEY"
      and "\<not> consultation_applicable answers (rekey_consultation st command)"
  shows "holding_transition endpoint answers st sender time command witness = st"
  using assms by (simp add: holding_transition_def holding_admitted_def holding_consultations_def)

theorem rejected_holding_consumes_no_key:
  assumes "\<not> holding_admitted endpoint answers st sender time command"
  shows "holding_receipt_hashes (holding_transition endpoint answers st sender time command witness) =
           holding_receipt_hashes st \<and>
         holding_consumed_nonces (holding_transition endpoint answers st sender time command witness) =
           holding_consumed_nonces st"
  using assms by (simp add: holding_transition_def)

section \<open>Exact effects and the regulatory frame\<close>

theorem holding_success_exact_effects:
  "physical_balances (holding_success_state st command witness) =
     (case holding_operation command of
        TRUST_ISSUE \<Rightarrow>
          (physical_balances st)
            (holding_account command :=
               physical_balances st (holding_account command) + holding_amount command)
      | TRUST_REDEEM \<Rightarrow>
          (physical_balances st)
            (holding_account command :=
               physical_balances st (holding_account command) - holding_amount command)
      | TRUST_REKEY \<Rightarrow>
          move_balance (physical_balances st) (holding_account command)
            (holding_counterparty command) (physical_balances st (holding_account command))) \<and>
   compositional_total_supply (holding_success_state st command witness) =
     (case holding_operation command of
        TRUST_ISSUE \<Rightarrow> compositional_total_supply st + holding_amount command
      | TRUST_REDEEM \<Rightarrow> compositional_total_supply st - holding_amount command
      | TRUST_REKEY \<Rightarrow> compositional_total_supply st) \<and>
   holding_consumed_nonces (holding_success_state st command witness) =
     insert (holding_nonce_key command) (holding_consumed_nonces st) \<and>
   holding_receipt_hashes (holding_success_state st command witness) =
     (holding_receipt_hashes st)
       (holding_operation_id command :=
          Some (holding_receipt_hash (holding_receipt_of st command witness)))"
  by (cases "holding_operation command")
     (simp_all add: holding_success_state_def holding_balance_effect_def issue_effect_def
        redeem_effect_def rekey_effect_def)

theorem holding_success_regulatory_frame:
  "frozen_targets (holding_success_state st command witness) = frozen_targets st \<and>
   restriction_flags (holding_success_state st command witness) = restriction_flags st \<and>
   custody_backing (holding_success_state st command witness) = custody_backing st \<and>
   freeze_heads (holding_success_state st command witness) = freeze_heads st \<and>
   restriction_heads (holding_success_state st command witness) = restriction_heads st \<and>
   effect_links (holding_success_state st command witness) = effect_links st \<and>
   action_records (holding_success_state st command witness) = action_records st \<and>
   custody_records (holding_success_state st command witness) = custody_records st \<and>
   case_records (holding_success_state st command witness) = case_records st \<and>
   consumed_entitlements (holding_success_state st command witness) = consumed_entitlements st \<and>
   compositional_receipts (holding_success_state st command witness) = compositional_receipts st \<and>
   authorities (holding_success_state st command witness) = authorities st \<and>
   compositional_consumed_nonces (holding_success_state st command witness) =
     compositional_consumed_nonces st \<and>
   compositional_bindings (holding_success_state st command witness) = compositional_bindings st \<and>
   dependency_root (holding_success_state st command witness) = dependency_root st \<and>
   dependency_epoch (holding_success_state st command witness) = dependency_epoch st \<and>
   compositional_allowances (holding_success_state st command witness) =
     compositional_allowances st \<and>
   issuer_authorities (holding_success_state st command witness) = issuer_authorities st"
  by (cases "holding_operation command")
     (simp_all add: holding_success_state_def holding_balance_effect_def issue_effect_def
        redeem_effect_def rekey_effect_def)

theorem holding_never_touches_cases:
  "case_records (holding_success_state st command witness) = case_records st \<and>
   action_records (holding_success_state st command witness) = action_records st \<and>
   custody_records (holding_success_state st command witness) = custody_records st \<and>
   freeze_heads (holding_success_state st command witness) = freeze_heads st \<and>
   restriction_heads (holding_success_state st command witness) = restriction_heads st \<and>
   effect_links (holding_success_state st command witness) = effect_links st \<and>
   terminal_case (holding_success_state st command witness) = terminal_case st \<and>
   open_case (holding_success_state st command witness) = open_case st"
  using holding_success_regulatory_frame[of st command witness]
  by (simp add: terminal_case_def open_case_def fun_eq_iff)

theorem holding_touches_at_most_two_balances:
  assumes "other \<noteq> holding_account command"
      and "other \<noteq> holding_counterparty command"
  shows "physical_balances (holding_success_state st command witness) other =
         physical_balances st other"
  using assms
  by (cases "holding_operation command")
     (simp_all add: holding_success_state_def holding_balance_effect_def issue_effect_def
        redeem_effect_def rekey_effect_def move_balance_def)

theorem issue_and_redeem_touch_one_balance:
  assumes "holding_operation command \<noteq> TRUST_REKEY"
      and "other \<noteq> holding_account command"
  shows "physical_balances (holding_success_state st command witness) other =
         physical_balances st other"
  using assms
  by (cases "holding_operation command")
     (simp_all add: holding_success_state_def holding_balance_effect_def issue_effect_def
        redeem_effect_def rekey_effect_def)

section \<open>Replay\<close>

text \<open>An applied operation identifier and a consumed holding nonce are not admitted again
  in the state the operation leaves.\<close>

theorem applied_holding_operation_is_not_fresh_afterwards:
  "\<not> holding_fresh (holding_success_state st command witness) command"
  by (simp add: holding_fresh_def holding_success_state_def)

theorem holding_operation_id_is_exactly_once:
  assumes "holding_operation_id other = holding_operation_id command"
  shows "\<not> holding_admitted endpoint answers (holding_success_state st command witness)
           sender time other"
  using assms by (simp add: holding_admitted_def holding_fresh_def holding_success_state_def)

theorem holding_nonce_is_exactly_once:
  assumes "holding_nonce_key other = holding_nonce_key command"
  shows "\<not> holding_admitted endpoint answers (holding_success_state st command witness)
           sender time other"
  using assms by (simp add: holding_admitted_def holding_fresh_def holding_success_state_def)

section \<open>The two registers are apart\<close>

theorem forward_command_keeps_the_holding_registers:
  "issuer_authorities (forward_success_state st command witness) = issuer_authorities st \<and>
   holding_consumed_nonces (forward_success_state st command witness) = holding_consumed_nonces st \<and>
   holding_receipt_hashes (forward_success_state st command witness) = holding_receipt_hashes st"
  by (cases "forward_action command")
     (simp_all add: forward_success_state_def base_forward_success_def Let_def)

theorem reversal_command_keeps_the_holding_registers:
  "issuer_authorities (reversal_success_state st command witness) = issuer_authorities st \<and>
   holding_consumed_nonces (reversal_success_state st command witness) = holding_consumed_nonces st \<and>
   holding_receipt_hashes (reversal_success_state st command witness) = holding_receipt_hashes st"
  by (cases "reversal_kind command")
     (auto simp: reversal_success_state_def Let_def split: option.splits)

text \<open>A holding operation consumes no command identifier or command nonce, and a typed
  command consumes no holding identifier or holding nonce.\<close>

theorem holding_and_command_nonces_are_independent:
  "forward_fresh (holding_success_state st command witness) forward = forward_fresh st forward \<and>
   reversal_fresh (holding_success_state st command witness) reversal = reversal_fresh st reversal \<and>
   holding_fresh (forward_success_state st forward forward_witness) command =
     holding_fresh st command \<and>
   holding_fresh (reversal_success_state st reversal reversal_witness) command =
     holding_fresh st command"
proof -
  have WRITES: "action_records (holding_success_state st command witness) = action_records st \<and>
      compositional_receipts (holding_success_state st command witness) =
        compositional_receipts st \<and>
      compositional_consumed_nonces (holding_success_state st command witness) =
        compositional_consumed_nonces st"
    by (cases "holding_operation command")
       (simp_all add: holding_success_state_def holding_balance_effect_def issue_effect_def
          redeem_effect_def rekey_effect_def)
  show ?thesis
    using WRITES forward_command_keeps_the_holding_registers[of st forward forward_witness]
      reversal_command_keeps_the_holding_registers[of st reversal reversal_witness]
    by (simp add: forward_fresh_def reversal_fresh_def holding_fresh_def)
qed

theorem issuer_authority_separation:
  "holding_authorized (rotate_authority st ref account active) sender command =
     holding_authorized st sender command \<and>
   forward_authorized (rotate_issuer_authority st ref account active) sender forward =
     forward_authorized st sender forward \<and>
   reversal_authorized (rotate_issuer_authority st ref account active) sender reversal =
     reversal_authorized st sender reversal"
  by (simp add: holding_authorized_def issuer_authority_admits_def rotate_authority_def
      forward_authorized_def reversal_authorized_def authority_admits_def
      rotate_issuer_authority_def)

theorem admitted_holding_was_sent_by_the_registered_issuer_account:
  assumes "holding_admitted endpoint answers st sender time command"
  shows "\<exists>authority. issuer_authorities st (holding_authority_ref command) = Some authority \<and>
           authority_account authority = sender \<and> authority_active authority \<and>
           authority_epoch authority = holding_authority_epoch command"
  using assms
  by (auto simp: holding_admitted_def holding_authorized_def issuer_authority_admits_def
      split: option.splits)

theorem command_authority_alone_cannot_submit_a_holding_operation:
  assumes "issuer_authorities st (holding_authority_ref command) = None"
  shows "\<not> holding_admitted endpoint answers st sender time command"
  using assms by (simp add: holding_admitted_def holding_authorized_def issuer_authority_admits_def)

theorem issuer_authority_alone_cannot_submit_a_command:
  assumes "authorities st (forward_authority_ref forward) = None"
      and "authorities st (reversal_authority_ref reversal) = None"
  shows "\<not> forward_authorized st sender forward \<and> \<not> reversal_authorized st sender reversal"
  using assms by (simp add: forward_authorized_def reversal_authorized_def authority_admits_def)

theorem issuer_authority_rotation_makes_prior_requests_stale:
  assumes "holding_authorized st sender command"
  shows "\<not> holding_authorized
           (rotate_issuer_authority st (holding_authority_ref command) account active)
           other_sender command"
  using assms
  by (auto simp: holding_authorized_def issuer_authority_admits_def rotate_issuer_authority_def
      split: option.splits)

theorem rebind_makes_prior_holding_requests_stale:
  assumes "holding_current_dependency st command"
  shows "\<not> holding_current_dependency (rebind_dependency st kind binding root) command"
  using assms by (simp add: holding_current_dependency_def rebind_dependency_def)

section \<open>State rules and consultations of an admitted operation\<close>

theorem holding_respects_restriction_flags:
  assumes "holding_admitted endpoint answers st sender time command"
  shows "\<not> restriction_flags st (holding_account command) \<and>
         (holding_operation command = TRUST_REKEY \<longrightarrow>
            \<not> restriction_flags st (holding_counterparty command))"
  using assms
  by (cases "holding_operation command")
     (simp_all add: holding_admitted_def holding_state_rules_def)

theorem redeem_stops_at_the_ordinary_capacity:
  assumes "holding_admitted endpoint answers st sender time command"
      and "holding_operation command = TRUST_REDEEM"
  shows "holding_amount command \<le> ordinary_available st (holding_account command)"
  using assms by (simp add: holding_admitted_def holding_state_rules_def)

theorem issue_within_uint256:
  assumes "holding_admitted endpoint answers st sender time command"
      and "holding_operation command = TRUST_ISSUE"
  shows "compositional_total_supply (holding_success_state st command witness) \<le> uint256_limit"
  using assms
  by (simp add: holding_admitted_def holding_state_rules_def holding_success_state_def
      holding_balance_effect_def issue_effect_def)

theorem holding_never_raises_the_supply_above_uint256:
  assumes "holding_admitted endpoint answers st sender time command"
      and "compositional_total_supply st \<le> uint256_limit"
  shows "compositional_total_supply (holding_success_state st command witness) \<le> uint256_limit"
  using assms
  by (cases "holding_operation command")
     (simp_all add: holding_admitted_def holding_state_rules_def holding_success_state_def
        holding_balance_effect_def issue_effect_def redeem_effect_def rekey_effect_def)

theorem issue_consults_policy_then_identity:
  assumes "holding_admitted endpoint answers st sender time command"
      and "holding_operation command = TRUST_ISSUE"
  shows "holding_consultations st command =
           [holding_consultation TRUST_POLICY command, holding_consultation TRUST_IDENTITY command] \<and>
         consultation_applicable answers (holding_consultation TRUST_POLICY command) \<and>
         consultation_applicable answers (holding_consultation TRUST_IDENTITY command) \<and>
         consultation_destination (holding_consultation TRUST_IDENTITY command) =
           holding_account command \<and>
         consultation_amount (holding_consultation TRUST_IDENTITY command) =
           holding_amount command \<and>
         consultation_operation (holding_consultation TRUST_IDENTITY command) = 64"
  using assms
  by (simp add: holding_admitted_def holding_consultations_def holding_consultation_def
      holding_operation_code_def)

theorem redeem_consults_no_binding:
  assumes "holding_operation command = TRUST_REDEEM"
  shows "holding_consultations st command = [] \<and>
         holding_admitted endpoint answers st sender time command =
           holding_admitted endpoint other_answers st sender time command"
  using assms by (simp add: holding_admitted_def holding_consultations_def)

theorem issue_and_redeem_carry_no_counterparty:
  assumes "holding_admitted endpoint answers st sender time command"
      and "holding_operation command \<noteq> TRUST_REKEY"
  shows "holding_counterparty command = 0"
  using assms
  by (cases "holding_operation command") (simp_all add: holding_admitted_def holding_field_rules_def)

text \<open>The rules of an ISSUE or a REDEEM read the endpoint address only through the
  derived identifier: the field rules do not read it.\<close>

theorem issue_and_redeem_read_the_endpoint_address_only_in_the_identifier:
  assumes "holding_operation command \<noteq> TRUST_REKEY"
  shows "holding_field_rules endpoint st command = holding_field_rules other_endpoint st command"
    and "holding_request_identified endpoint command = holding_request_identified other_endpoint command \<Longrightarrow>
         holding_admitted endpoint answers st sender time command =
         holding_admitted other_endpoint answers st sender time command"
proof -
  show FIELDS: "holding_field_rules endpoint st command = holding_field_rules other_endpoint st command"
    using assms by (cases "holding_operation command") (simp_all add: holding_field_rules_def)
  show "holding_request_identified endpoint command = holding_request_identified other_endpoint command \<Longrightarrow>
        holding_admitted endpoint answers st sender time command =
        holding_admitted other_endpoint answers st sender time command"
    using FIELDS by (simp add: holding_admitted_def)
qed

section \<open>Wallet replacement (REKEY)\<close>

text \<open>
  A REKEY moves the whole balance of one wallet to another.  That the two
  wallets have one holder rests on the same-holder judgment of the IDENTITY
  binding, which the model assumes and does not prove; the assume-guarantee
  result of this section states it.  It is admitted only from a wallet that
  no regulatory effect holds (no restriction flag, no live FREEZE or RESTRICT
  head, a zero frozen target, no custody backing), into a wallet that no
  freeze or restriction holds (no restriction flag, no live FREEZE or RESTRICT
  head, a zero frozen target), when neither wallet is the endpoint or the
  custodian of an active custody record, on an endpoint whose IDENTITY binding
  judges holders, and it consults that binding only.  The requested amount is
  a lower bound of the balance at execution.
\<close>

theorem rekey_keeps_the_total_supply:
  assumes "holding_operation command = TRUST_REKEY"
  shows "compositional_total_supply (holding_success_state st command witness) =
         compositional_total_supply st"
  using assms by (simp add: holding_success_state_def holding_balance_effect_def rekey_effect_def)

theorem rekey_moves_the_whole_balance:
  assumes "holding_operation command = TRUST_REKEY"
      and "holding_counterparty command \<noteq> holding_account command"
  shows "physical_balances (holding_success_state st command witness) (holding_account command) = 0 \<and>
         physical_balances (holding_success_state st command witness) (holding_counterparty command) =
           physical_balances st (holding_counterparty command) +
           physical_balances st (holding_account command)"
  using assms
  by (simp add: holding_success_state_def holding_balance_effect_def rekey_effect_def move_balance_def)

theorem rekey_requires_a_clear_account:
  assumes "holding_admitted endpoint answers st sender time command"
      and "holding_operation command = TRUST_REKEY"
  shows "\<not> restriction_flags st (holding_account command) \<and>
         head_action (freeze_heads st (holding_account command)) = None \<and>
         head_action (restriction_heads st (holding_account command)) = None \<and>
         frozen_targets st (holding_account command) = 0 \<and>
         custody_backing st (holding_account command) = 0 \<and>
         \<not> restriction_flags st (holding_counterparty command) \<and>
         head_action (freeze_heads st (holding_counterparty command)) = None \<and>
         head_action (restriction_heads st (holding_counterparty command)) = None \<and>
         frozen_targets st (holding_counterparty command) = 0 \<and>
         holding_counterparty command \<noteq> 0 \<and>
         holding_counterparty command \<noteq> holding_account command \<and>
         holding_amount command \<le> physical_balances st (holding_account command)"
  using assms by (simp add: holding_admitted_def holding_field_rules_def holding_state_rules_def)

theorem rekey_requires_the_role_rules:
  assumes "holding_admitted endpoint answers st sender time command"
      and "holding_operation command = TRUST_REKEY"
  shows "holding_account command \<noteq> endpoint \<and>
         \<not> active_custodian st (holding_account command) \<and>
         holding_counterparty command \<noteq> endpoint \<and>
         \<not> active_custodian st (holding_counterparty command)"
  using assms by (simp add: holding_admitted_def holding_field_rules_def)

theorem rekey_of_the_endpoint_account_is_not_admitted:
  assumes "holding_operation command = TRUST_REKEY"
      and "holding_account command = endpoint"
  shows "\<not> holding_admitted endpoint answers st sender time command"
  using assms by (simp add: holding_admitted_def holding_field_rules_def)

theorem rekey_of_an_active_custodian_is_not_admitted:
  assumes "holding_operation command = TRUST_REKEY"
      and "custody_records st case_id = Some custody"
      and "custody_active custody"
      and "custody_custodian custody = holding_account command"
  shows "\<not> holding_admitted endpoint answers st sender time command"
  using assms by (auto simp: holding_admitted_def holding_field_rules_def active_custodian_def)

theorem rekey_to_the_endpoint_account_is_not_admitted:
  assumes "holding_operation command = TRUST_REKEY"
      and "holding_counterparty command = endpoint"
  shows "\<not> holding_admitted endpoint answers st sender time command"
  using assms by (simp add: holding_admitted_def holding_field_rules_def)

theorem rekey_to_an_active_custodian_is_not_admitted:
  assumes "holding_operation command = TRUST_REKEY"
      and "custody_records st case_id = Some custody"
      and "custody_active custody"
      and "custody_custodian custody = holding_counterparty command"
  shows "\<not> holding_admitted endpoint answers st sender time command"
  using assms by (auto simp: holding_admitted_def holding_field_rules_def active_custodian_def)

theorem rekey_moves_only_ordinary_capacity:
  assumes "holding_admitted endpoint answers st sender time command"
      and "holding_operation command = TRUST_REKEY"
  shows "own_frozen_floor st (holding_account command) = 0 \<and>
         ordinary_available st (holding_account command) =
           physical_balances st (holding_account command)"
  using assms
  by (simp add: holding_admitted_def holding_state_rules_def ordinary_available_def
      required_floor_def own_frozen_floor_def own_physical_def)

theorem rekey_requires_holder_judging_identity:
  assumes "holding_operation command = TRUST_REKEY"
      and "\<not> identity_judges_holders st"
  shows "\<not> holding_admitted endpoint answers st sender time command"
  using assms by (simp add: holding_admitted_def holding_field_rules_def)

theorem rekey_consults_identity_only:
  assumes "holding_admitted endpoint answers st sender time command"
      and "holding_operation command = TRUST_REKEY"
  shows "holding_consultations st command = [rekey_consultation st command] \<and>
         consultation_applicable answers (rekey_consultation st command) \<and>
         consultation_kind (rekey_consultation st command) = TRUST_IDENTITY \<and>
         consultation_operation (rekey_consultation st command) = 66 \<and>
         consultation_subject (rekey_consultation st command) = holding_account command \<and>
         consultation_destination (rekey_consultation st command) = holding_counterparty command \<and>
         consultation_amount (rekey_consultation st command) =
           physical_balances st (holding_account command)"
  using assms
  by (simp add: holding_admitted_def holding_consultations_def rekey_consultation_def
      holding_operation_code_def)

text \<open>A holding operation changes no custody record, so it changes no custodian role.\<close>

theorem holding_operation_keeps_the_custodian_role:
  "active_custodian (holding_success_state st command witness) = active_custodian st"
  by (simp add: active_custodian_def holding_success_regulatory_frame fun_eq_iff)

text \<open>
  Assume-guarantee.  The assumption is the same-holder judgment of the
  IDENTITY dependency for the REKEY operation code; it is required only of a
  binding that recorded that its dependency judges holders, and a REKEY is
  admitted on no other binding.
\<close>

theorem rekey_same_holder_under_identity_guarantee:
  assumes AD: "holding_admitted endpoint answers st sender time command"
      and KIND: "holding_operation command = TRUST_REKEY"
      and SOUND: "identity_judges_holders st \<Longrightarrow>
                  identity_holder_judgment_sound holder_of answers"
  shows "holder_of (holding_counterparty command) = holder_of (holding_account command)"
proof -
  let ?c = "rekey_consultation st command"
  have JUDGES: "identity_judges_holders st"
    using AD KIND by (simp add: holding_admitted_def holding_field_rules_def)
  have S: "identity_holder_judgment_sound holder_of answers" by (rule SOUND[OF JUDGES])
  have STEP: "consultation_kind ?c = TRUST_IDENTITY \<and>
              holder_judgment_operation (consultation_operation ?c) \<and>
              consultation_applicable answers ?c"
    using AD KIND
    by (simp add: holding_admitted_def holding_consultations_def rekey_consultation_def
        holding_operation_code_def holder_judgment_operation_def)
  have SAME: "holder_of (consultation_destination ?c) = holder_of (consultation_subject ?c)"
    using S STEP unfolding identity_holder_judgment_sound_def by blast
  show ?thesis using SAME by (simp add: rekey_consultation_def)
qed

text \<open>
  A single holding operation moves no tokens from an account of one holder to
  an account of another.  Whenever an admitted operation lowers the balance of
  one account and raises the balance of another, the two accounts have one
  holder under the same-holder judgment: an ISSUE lowers no balance, a REDEEM
  raises none, and a REKEY moves tokens between the two wallets it names.  The
  statement is about one operation; it says nothing about a sequence.
\<close>

theorem holding_moves_no_tokens_between_holders:
  assumes AD: "holding_admitted endpoint answers st sender time command"
      and SOUND: "identity_judges_holders st \<Longrightarrow>
                  identity_holder_judgment_sound holder_of answers"
      and DOWN: "physical_balances (holding_success_state st command witness) loser <
                 physical_balances st loser"
      and UP: "physical_balances st gainer <
               physical_balances (holding_success_state st command witness) gainer"
  shows "holder_of gainer = holder_of loser"
proof (cases "holding_operation command")
  case TRUST_ISSUE
  have "physical_balances st loser \<le>
        physical_balances (holding_success_state st command witness) loser"
    using TRUST_ISSUE by (simp add: holding_success_exact_effects)
  then show ?thesis using DOWN by simp
next
  case TRUST_REDEEM
  have "physical_balances (holding_success_state st command witness) gainer \<le>
        physical_balances st gainer"
    using TRUST_REDEEM by (simp add: holding_success_exact_effects)
  then show ?thesis using UP by simp
next
  case TRUST_REKEY
  have NE: "holding_counterparty command \<noteq> holding_account command"
    using rekey_requires_a_clear_account[OF AD TRUST_REKEY] by simp
  have LOSER: "loser = holding_account command"
  proof (rule ccontr)
    assume OTHER: "loser \<noteq> holding_account command"
    have "physical_balances st loser \<le>
          physical_balances (holding_success_state st command witness) loser"
      using TRUST_REKEY OTHER by (simp add: holding_success_exact_effects move_balance_def)
    then show False using DOWN by simp
  qed
  have GAINER: "gainer = holding_counterparty command"
  proof (rule ccontr)
    assume OTHER: "gainer \<noteq> holding_counterparty command"
    have "physical_balances (holding_success_state st command witness) gainer \<le>
          physical_balances st gainer"
      using TRUST_REKEY OTHER NE by (simp add: holding_success_exact_effects move_balance_def)
    then show False using UP by simp
  qed
  show ?thesis
    using rekey_same_holder_under_identity_guarantee[OF AD TRUST_REKEY SOUND] LOSER GAINER
    by simp
qed

text \<open>
  A holding operation writes nothing the admission of a reversal reads.  In
  particular a REKEY of the declared prior holder of an open custody case
  leaves the case, its custody record, and the admission of its RELEASE by the
  endpoint rules as they were, so a RELEASE whose destination is the new wallet
  can still be admitted after it.
\<close>

theorem holding_operation_keeps_reversal_admissibility:
  "reversal_admissible (holding_success_state st command witness) reversal =
   reversal_admissible st reversal"
  by (simp add: reversal_admissible_def reversal_original_def terminal_case_def
      reversal_current_effect_def reversal_destination_rule_def identity_judges_holders_def
      holding_success_regulatory_frame Let_def
      cong: option.case_cong trust_reversal_kind.case_cong)

section \<open>A holding operation releases no regulatory hold\<close>

text \<open>
  The capacity bound of a REDEEM is exact.  For an account whose custody
  backing its balance covers, an amount is within the ordinary capacity
  exactly when debiting it leaves the balance covering the custody backing
  and leaves the frozen floor of the account as it was.
\<close>

theorem redeem_capacity_is_exact:
  assumes "custody_backing st account \<le> physical_balances st account"
  shows "amount \<le> ordinary_available st account \<longleftrightarrow>
           amount \<le> physical_balances st account \<and>
           custody_backing st account \<le> physical_balances st account - amount \<and>
           own_frozen_floor (redeem_effect st account amount) account =
             own_frozen_floor st account"
  using assms
  by (auto simp: ordinary_available_def required_floor_def own_frozen_floor_def
      own_physical_def redeem_effect_def min_def)

text \<open>
  Typed holding operations cannot reach tokens that a regulatory effect holds.
  An admitted operation leaves every custody backing as it was, lowers the
  frozen floor of no account, and changes the balance of no restricted
  account.  An ISSUE can raise a frozen floor, as an ordinary transfer
  received does.
\<close>

theorem holding_operation_releases_no_regulatory_hold:
  assumes AD: "holding_admitted endpoint answers st sender time command"
  shows "custody_backing (holding_success_state st command witness) = custody_backing st"
    and "own_frozen_floor st account \<le>
         own_frozen_floor (holding_success_state st command witness) account"
    and "restriction_flags st account \<Longrightarrow>
         physical_balances (holding_success_state st command witness) account =
         physical_balances st account"
proof -
  show "custody_backing (holding_success_state st command witness) = custody_backing st"
    by (simp add: holding_success_regulatory_frame)
  show "own_frozen_floor st account \<le>
        own_frozen_floor (holding_success_state st command witness) account"
  proof (cases "holding_operation command")
    case TRUST_ISSUE
    then show ?thesis
      by (auto simp: own_frozen_floor_def own_physical_def holding_success_state_def
          holding_balance_effect_def issue_effect_def min_def)
  next
    case TRUST_REDEEM
    have POS: "0 < holding_amount command"
      using AD by (simp add: holding_admitted_def holding_field_rules_def)
    have CAP: "holding_amount command \<le> ordinary_available st (holding_account command)"
      by (rule redeem_stops_at_the_ordinary_capacity[OF AD TRUST_REDEEM])
    show ?thesis
      using TRUST_REDEEM POS CAP
      by (auto simp: own_frozen_floor_def own_physical_def holding_success_state_def
          holding_balance_effect_def redeem_effect_def ordinary_available_def
          required_floor_def min_def)
  next
    case TRUST_REKEY
    have OLD: "own_frozen_floor st (holding_account command) = 0"
      using rekey_moves_only_ordinary_capacity[OF AD TRUST_REKEY] by simp
    have NE: "holding_counterparty command \<noteq> holding_account command"
      using rekey_requires_a_clear_account[OF AD TRUST_REKEY] by simp
    show ?thesis
    proof (cases "account = holding_account command")
      case True
      then show ?thesis using OLD by simp
    next
      case False
      then show ?thesis
        using TRUST_REKEY NE
        by (auto simp: own_frozen_floor_def own_physical_def holding_success_state_def
            holding_balance_effect_def rekey_effect_def move_balance_def min_def)
    qed
  qed
  show "restriction_flags st account \<Longrightarrow>
        physical_balances (holding_success_state st command witness) account =
        physical_balances st account"
  proof -
    assume FLAG: "restriction_flags st account"
    have NOT_ACCOUNT: "account \<noteq> holding_account command"
      using holding_respects_restriction_flags[OF AD] FLAG by auto
    show ?thesis
    proof (cases "holding_operation command = TRUST_REKEY")
      case True
      have NOT_COUNTERPARTY: "account \<noteq> holding_counterparty command"
        using holding_respects_restriction_flags[OF AD] True FLAG by auto
      show ?thesis
        by (rule holding_touches_at_most_two_balances[OF NOT_ACCOUNT NOT_COUNTERPARTY])
    next
      case False
      show ?thesis by (rule issue_and_redeem_touch_one_balance[OF False NOT_ACCOUNT])
    qed
  qed
qed

section \<open>A transfer into the old wallet does not block a wallet replacement\<close>

text \<open>
  The request amount of a REKEY is a lower bound, so an ordinary transfer that
  reaches the old wallet after the request was prepared leaves the request
  admitted, given the answer of the IDENTITY binding about the larger amount,
  and the replacement moves the larger balance.  A rule that required the
  request amount to equal the balance would refuse the request after any such
  transfer of a positive amount.
\<close>

theorem rekey_survives_a_transfer_into_the_old_wallet:
  assumes AD: "holding_admitted endpoint answers st sender time command"
      and KIND: "holding_operation command = TRUST_REKEY"
      and TRANSFER: "ordinary_transfer_allowed st payer (holding_account command) amount"
      and AGAIN: "consultation_applicable later_answers
                    (rekey_consultation
                       (ordinary_transfer_state st payer (holding_account command) amount) command)"
  shows "holding_admitted endpoint later_answers
           (ordinary_transfer_state st payer (holding_account command) amount) sender time command"
    and "physical_balances st (holding_account command) \<le>
         physical_balances (ordinary_transfer_state st payer (holding_account command) amount)
           (holding_account command)"
proof -
  let ?after = "ordinary_transfer_state st payer (holding_account command) amount"
  show GREW: "physical_balances st (holding_account command) \<le>
              physical_balances ?after (holding_account command)"
    using TRANSFER
    by (auto simp: ordinary_transfer_state_def ordinary_transfer_allowed_def move_balance_def)
  have ROLE: "active_custodian ?after = active_custodian st"
    by (simp add: active_custodian_def ordinary_transfer_state_def fun_eq_iff)
  have JUDGE: "identity_judges_holders ?after = identity_judges_holders st"
    by (simp add: identity_judges_holders_def ordinary_transfer_state_def)
  show "holding_admitted endpoint later_answers ?after sender time command"
    using AD KIND AGAIN GREW ROLE JUDGE
    by (simp add: holding_admitted_def holding_field_rules_def holding_state_rules_def
        holding_fresh_def holding_authorized_def issuer_authority_admits_def
        holding_current_dependency_def holding_consultations_def ordinary_transfer_state_def)
qed

theorem exact_amount_rule_would_refuse_after_a_transfer_into_the_old_wallet:
  assumes "holding_amount command = physical_balances st (holding_account command)"
      and "ordinary_transfer_allowed st payer (holding_account command) amount"
      and "payer \<noteq> holding_account command"
      and "0 < amount"
  shows "holding_amount command \<noteq>
         physical_balances (ordinary_transfer_state st payer (holding_account command) amount)
           (holding_account command)"
  using assms by (simp add: ordinary_transfer_state_def move_balance_def)

section \<open>The effects applied to the new wallet after a replacement\<close>

text \<open>
  After a REKEY, a FREEZE or a RESTRICT whose subject is the new wallet gives
  that wallet the frozen target of the command or the restriction flag, the
  balance the replacement moved stays in the new wallet, and the old wallet
  stays empty with the frozen target and the flag it had.  Whether the command
  is admitted is a separate question: an overlay command on a subject with a
  live head of another case is refused, and the new wallet of an admitted
  REKEY carries no live head.
\<close>

theorem effects_applied_after_a_replacement_reach_the_new_wallet:
  assumes KIND: "holding_operation rekey = TRUST_REKEY"
      and NE: "holding_counterparty rekey \<noteq> holding_account rekey"
      and SUBJECT: "forward_subject again = holding_counterparty rekey"
      and OVERLAY: "forward_action again = Legal_Freeze \<or> forward_action again = Legal_Restrict"
  shows "forward_action again = Legal_Freeze \<Longrightarrow>
           frozen_targets
             (forward_success_state (holding_success_state st rekey witness) again again_witness)
             (holding_counterparty rekey) = forward_amount again"
    and "forward_action again = Legal_Restrict \<Longrightarrow>
           restriction_flags
             (forward_success_state (holding_success_state st rekey witness) again again_witness)
             (holding_counterparty rekey)"
    and "physical_balances
           (forward_success_state (holding_success_state st rekey witness) again again_witness)
           (holding_counterparty rekey) =
         physical_balances st (holding_counterparty rekey) +
           physical_balances st (holding_account rekey)"
    and "physical_balances
           (forward_success_state (holding_success_state st rekey witness) again again_witness)
           (holding_account rekey) = 0"
    and "frozen_targets
           (forward_success_state (holding_success_state st rekey witness) again again_witness)
           (holding_account rekey) = frozen_targets st (holding_account rekey)"
    and "restriction_flags
           (forward_success_state (holding_success_state st rekey witness) again again_witness)
           (holding_account rekey) = restriction_flags st (holding_account rekey)"
proof -
  let ?mid = "holding_success_state st rekey witness"
  let ?post = "forward_success_state ?mid again again_witness"
  have MOVED: "physical_balances ?mid (holding_account rekey) = 0 \<and>
               physical_balances ?mid (holding_counterparty rekey) =
                 physical_balances st (holding_counterparty rekey) +
                 physical_balances st (holding_account rekey)"
    by (rule rekey_moves_the_whole_balance[OF KIND NE])
  have FRAME: "frozen_targets ?mid = frozen_targets st \<and> restriction_flags ?mid = restriction_flags st"
    using holding_success_regulatory_frame[of st rekey witness] by simp
  have BALANCES: "physical_balances ?post = physical_balances ?mid"
    using OVERLAY by (auto simp: forward_success_state_def base_forward_success_def Let_def)
  show "forward_action again = Legal_Freeze \<Longrightarrow>
        frozen_targets ?post (holding_counterparty rekey) = forward_amount again"
    using freeze_success_sets_absolute_target[of again ?mid again_witness] SUBJECT by simp
  show "forward_action again = Legal_Restrict \<Longrightarrow>
        restriction_flags ?post (holding_counterparty rekey)"
    using restrict_success_sets_flag[of again ?mid again_witness] SUBJECT by simp
  show "physical_balances ?post (holding_counterparty rekey) =
        physical_balances st (holding_counterparty rekey) +
          physical_balances st (holding_account rekey)"
    using BALANCES MOVED by simp
  show "physical_balances ?post (holding_account rekey) = 0"
    using BALANCES MOVED by simp
  show "frozen_targets ?post (holding_account rekey) = frozen_targets st (holding_account rekey)"
    using OVERLAY SUBJECT NE FRAME
    by (auto simp: forward_success_state_def base_forward_success_def Let_def)
  show "restriction_flags ?post (holding_account rekey) =
        restriction_flags st (holding_account rekey)"
    using OVERLAY SUBJECT NE FRAME
    by (auto simp: forward_success_state_def base_forward_success_def Let_def)
qed

text \<open>
  Where the FREEZE on the new wallet lands follows from the live FREEZE head
  the new wallet carried before the replacement, which the replacement leaves
  as it was.  Without such a head the command is admitted only in an unused
  case; with one it is admitted only in the case of that head.  In both cases
  its target is above the frozen target the new wallet already carries.  The
  premise is the shape rule alone, which every admitted command meets.
\<close>

theorem freeze_of_the_new_wallet_after_a_replacement_follows_its_live_head:
  assumes SHAPE: "forward_shape_wf (holding_success_state st rekey witness) again"
      and FREEZE: "forward_action again = Legal_Freeze"
      and SUBJECT: "forward_subject again = holding_counterparty rekey"
  shows "(case head_action (freeze_heads st (holding_counterparty rekey)) of
            None \<Rightarrow> case_phase (case_records st (forward_case again)) = Case_None
          | Some action_id \<Rightarrow>
              case_head (case_records st (forward_case again)) = Some action_id) \<and>
         frozen_targets st (holding_counterparty rekey) < forward_amount again"
  using assms holding_success_regulatory_frame[of st rekey witness]
  by (simp add: forward_shape_wf_def overlay_admissible_def)

text \<open>
  The new wallet of an admitted REKEY carries no live FREEZE or RESTRICT head,
  and the REKEY changes no head and no case record.  A FREEZE or a RESTRICT of
  the new wallet after it therefore meets the shape rule only in an unused
  case: an effect imposed again on the new wallet opens a new case.
\<close>

theorem overlay_on_the_new_wallet_after_an_admitted_replacement_opens_a_new_case:
  assumes AD: "holding_admitted endpoint answers st sender time rekey"
      and KIND: "holding_operation rekey = TRUST_REKEY"
      and SHAPE: "forward_shape_wf (holding_success_state st rekey witness) again"
      and OVERLAY: "forward_action again = Legal_Freeze \<or> forward_action again = Legal_Restrict"
      and SUBJECT: "forward_subject again = holding_counterparty rekey"
  shows "case_phase (case_records st (forward_case again)) = Case_None"
proof -
  have CLEAR: "head_action (freeze_heads st (holding_counterparty rekey)) = None \<and>
               head_action (restriction_heads st (holding_counterparty rekey)) = None"
    using rekey_requires_a_clear_account[OF AD KIND] by simp
  show ?thesis
    using SHAPE OVERLAY SUBJECT CLEAR holding_success_regulatory_frame[of st rekey witness]
    by (auto simp: forward_shape_wf_def overlay_admissible_def)
qed

section \<open>An endpoint whose IDENTITY binding lacks the declaration replaces no wallet\<close>

theorem binding_without_the_declaration_refuses_every_rekey:
  assumes BOUND: "bind_dependency domain st TRUST_IDENTITY candidate observation = Some post"
      and MISSING: "\<not> judgment_call_ok observation \<or> judgment_length observation \<noteq> 32 \<or>
                    judgment_word observation \<noteq> holder_judgment_tag"
      and KIND: "holding_operation command = TRUST_REKEY"
  shows "\<not> holding_admitted endpoint answers post sender time command"
proof -
  have "\<not> identity_judges_holders post"
    using bound_identity_judges_holders_exactly_on_the_declared_tag[OF BOUND] MISSING by blast
  then show ?thesis by (rule rekey_requires_holder_judging_identity[OF KIND])
qed

section \<open>The receipt recomputes from the fields of the event\<close>

theorem holding_state_commitment_is_injective:
  assumes "holding_state_commitment d1 a1 b1 c1 e1 f1 g1 =
           holding_state_commitment d2 a2 b2 c2 e2 f2 g2"
  shows "d1 = d2 \<and> a1 = a2 \<and> b1 = b2 \<and> c1 = c2 \<and> e1 = e2 \<and> f1 = f2 \<and> g1 = g2"
  using assms by (simp add: holding_state_commitment_def)

theorem holding_receipt_commitment_is_injective:
  assumes "holding_receipt_commitment d1 r1 = holding_receipt_commitment d2 r2"
  shows "d1 = d2 \<and>
         holding_receipt_operation_id r1 = holding_receipt_operation_id r2 \<and>
         holding_receipt_operation r1 = holding_receipt_operation r2 \<and>
         holding_receipt_account r1 = holding_receipt_account r2 \<and>
         holding_receipt_counterparty r1 = holding_receipt_counterparty r2 \<and>
         holding_receipt_amount r1 = holding_receipt_amount r2 \<and>
         holding_receipt_reference_commitment r1 = holding_receipt_reference_commitment r2 \<and>
         holding_receipt_authority_ref r1 = holding_receipt_authority_ref r2 \<and>
         holding_receipt_dependency_root r1 = holding_receipt_dependency_root r2 \<and>
         holding_receipt_assessment_evidence r1 = holding_receipt_assessment_evidence r2 \<and>
         holding_receipt_state_commitment r1 = holding_receipt_state_commitment r2"
  using assms by (simp add: holding_receipt_commitment_def holding_receipt_preimage_def)

theorem holding_receipt_takes_its_request_fields_from_the_request:
  "holding_receipt_operation_id (holding_receipt_of st command witness) =
     holding_operation_id command \<and>
   holding_receipt_operation (holding_receipt_of st command witness) =
     solidity_holding_code (holding_operation command) \<and>
   holding_receipt_account (holding_receipt_of st command witness) = holding_account command \<and>
   holding_receipt_counterparty (holding_receipt_of st command witness) =
     holding_counterparty command \<and>
   holding_receipt_reference_commitment (holding_receipt_of st command witness) =
     holding_reference_commitment command \<and>
   holding_receipt_authority_ref (holding_receipt_of st command witness) =
     holding_authority_ref command \<and>
   holding_receipt_dependency_root (holding_receipt_of st command witness) =
     holding_dependency_root command"
  by (simp add: holding_receipt_of_def Let_def)

theorem holding_receipt_reports_the_balances_and_the_supply:
  "holding_receipt_account_balance_before (holding_receipt_of st command witness) =
     physical_balances st (holding_account command) \<and>
   holding_receipt_account_balance_after (holding_receipt_of st command witness) =
     physical_balances (holding_success_state st command witness) (holding_account command) \<and>
   holding_receipt_counterparty_balance_before (holding_receipt_of st command witness) =
     (if holding_counterparty command = 0 then 0
      else physical_balances st (holding_counterparty command)) \<and>
   holding_receipt_counterparty_balance_after (holding_receipt_of st command witness) =
     (if holding_counterparty command = 0 then 0
      else physical_balances (holding_success_state st command witness)
             (holding_counterparty command)) \<and>
   holding_receipt_total_supply_before (holding_receipt_of st command witness) =
     compositional_total_supply st \<and>
   holding_receipt_total_supply_after (holding_receipt_of st command witness) =
     compositional_total_supply (holding_success_state st command witness)"
  by (simp add: holding_receipt_of_def holding_counterparty_balance_def
      holding_success_state_def Let_def)

theorem holding_receipt_amount_is_the_amount_moved:
  "holding_receipt_amount (holding_receipt_of st command witness) =
     (case holding_operation command of
        TRUST_REKEY \<Rightarrow> physical_balances st (holding_account command)
      | _ \<Rightarrow> holding_amount command)"
  by (simp add: holding_receipt_of_def holding_moved_amount_def Let_def)

theorem rekey_receipt_amount_is_the_balance_the_new_wallet_gained:
  assumes "holding_operation command = TRUST_REKEY"
      and "holding_counterparty command \<noteq> holding_account command"
  shows "physical_balances (holding_success_state st command witness)
           (holding_counterparty command) =
         physical_balances st (holding_counterparty command) +
           holding_receipt_amount (holding_receipt_of st command witness)"
  using assms rekey_moves_the_whole_balance[OF assms, of st witness]
  by (simp add: holding_receipt_amount_is_the_amount_moved)

theorem redeem_receipt_carries_no_assessment_evidence:
  assumes "holding_operation command = TRUST_REDEEM"
  shows "holding_receipt_assessment_evidence (holding_receipt_of st command witness) = 0"
  using assms by (simp add: holding_receipt_of_def Let_def)

theorem holding_receipt_recomputes_from_event:
  fixes st command witness
  defines "event \<equiv> holding_receipt_of st command witness"
  shows "holding_receipt_hashes (holding_success_state st command witness)
           (holding_operation_id command) = Some (holding_receipt_hash event) \<and>
         holding_receipt_hash event =
           holding_receipt_commitment (holding_domain command) event \<and>
         holding_receipt_state_commitment event =
           holding_state_commitment (holding_domain command)
             (holding_receipt_account_balance_before event)
             (holding_receipt_account_balance_after event)
             (holding_receipt_counterparty_balance_before event)
             (holding_receipt_counterparty_balance_after event)
             (holding_receipt_total_supply_before event)
             (holding_receipt_total_supply_after event)"
  unfolding event_def
  by (simp add: holding_success_state_def holding_receipt_of_def holding_receipt_commitment_def
      holding_receipt_preimage_def Let_def)

section \<open>Identifiers\<close>

theorem holding_operation_tag_is_not_an_address:
  "2 ^ 160 \<le> holding_operation_tag"
  by (simp add: holding_operation_tag_def)

theorem holding_identifier_separated:
  assumes "command_endpoint < 2 ^ 160"
  shows "holding_identifier_preimage domain endpoint chain request_words \<noteq>
           command_identifier_preimage command_domain command_endpoint command_chain
             command_words \<and>
         list_encode (holding_identifier_preimage domain endpoint chain request_words) \<noteq>
           list_encode (command_identifier_preimage command_domain command_endpoint
             command_chain command_words)"
  using assms holding_operation_tag_is_not_an_address
  by (auto simp: holding_identifier_preimage_def command_identifier_preimage_def)

theorem holding_operation_id_preimage_has_eighteen_words_and_the_request_has_fourteen:
  "length (holding_operation_id_preimage endpoint chain command) = 18 \<and>
   length (holding_request_words command) = shape_word_count holding_shape_v3 \<and>
   holding_operation_id_preimage endpoint chain command ! 1 = holding_operation_tag \<and>
   holding_operation_id_preimage endpoint chain command ! 5 = 0"
  by (simp add: holding_operation_id_preimage_def holding_identifier_preimage_def
      holding_request_words_def holding_shape_v3_def)

text \<open>The derivation reads every word of the request except the identifier itself, so
  completing a request does not change the identifier it derives.\<close>

theorem holding_operation_id_derivation_ignores_the_identifier:
  "holding_operation_id_derivation endpoint chain (command\<lparr>holding_operation_id := identifier\<rparr>) =
   holding_operation_id_derivation endpoint chain command"
  by (simp add: holding_operation_id_derivation_def holding_operation_id_preimage_def)

text \<open>Two derivations are equal exactly when they are taken for the same endpoint address
  and chain identifier over the same request words.\<close>

theorem holding_operation_id_derivation_eq_iff:
  "holding_operation_id_derivation endpoint chain first =
     holding_operation_id_derivation other_endpoint other_chain second \<longleftrightarrow>
   endpoint = other_endpoint \<and> chain = other_chain \<and>
   holding_request_words (first\<lparr>holding_operation_id := 0\<rparr>) =
     holding_request_words (second\<lparr>holding_operation_id := 0\<rparr>)"
  by (auto simp: holding_operation_id_derivation_def holding_operation_id_preimage_def
      holding_identifier_preimage_def holding_request_words_def list_encode_eq
      simp del: list_encode.simps)

theorem derived_identifier_is_not_zero:
  "holding_operation_id_derivation endpoint chain command \<noteq> 0"
  by (simp add: holding_operation_id_derivation_def holding_operation_id_preimage_def
      holding_identifier_preimage_def)

theorem completed_holding_request_is_identified:
  "holding_request_identified endpoint (complete_holding_request endpoint chain command) \<longleftrightarrow>
   holding_domain command = trust_domain_v3"
  by (auto simp: holding_request_identified_def complete_holding_request_def
      holding_operation_id_derivation_ignores_the_identifier)

theorem completed_holding_request_fields:
  "holding_operation_id (complete_holding_request endpoint chain command) =
     holding_operation_id_derivation endpoint chain command \<and>
   holding_domain (complete_holding_request endpoint chain command) = holding_domain command \<and>
   holding_operation (complete_holding_request endpoint chain command) =
     holding_operation command \<and>
   holding_account (complete_holding_request endpoint chain command) = holding_account command \<and>
   holding_counterparty (complete_holding_request endpoint chain command) =
     holding_counterparty command \<and>
   holding_amount (complete_holding_request endpoint chain command) = holding_amount command \<and>
   holding_dependency_root (complete_holding_request endpoint chain command) =
     holding_dependency_root command \<and>
   holding_dependency_epoch (complete_holding_request endpoint chain command) =
     holding_dependency_epoch command \<and>
   holding_reference_commitment (complete_holding_request endpoint chain command) =
     holding_reference_commitment command \<and>
   holding_authority_ref (complete_holding_request endpoint chain command) =
     holding_authority_ref command \<and>
   holding_authority_epoch (complete_holding_request endpoint chain command) =
     holding_authority_epoch command \<and>
   holding_nonce (complete_holding_request endpoint chain command) = holding_nonce command \<and>
   holding_valid_after (complete_holding_request endpoint chain command) =
     holding_valid_after command \<and>
   holding_valid_before (complete_holding_request endpoint chain command) =
     holding_valid_before command"
  by (simp add: complete_holding_request_def)

text \<open>An admitted request carries the domain and a derived identifier, so its identifier is
  not zero.  A request with another domain, or whose identifier is not derived from it, is
  not admitted.\<close>

theorem admitted_holding_carries_the_domain_and_a_derived_identifier:
  assumes "holding_admitted endpoint answers st sender time command"
  shows "holding_domain command = trust_domain_v3 \<and>
         (\<exists>chain. holding_operation_id command =
            holding_operation_id_derivation endpoint chain command) \<and>
         holding_operation_id command \<noteq> 0"
  using assms derived_identifier_is_not_zero
  by (auto simp: holding_admitted_def holding_request_identified_def)

theorem holding_with_another_domain_is_not_admitted:
  assumes "holding_domain command \<noteq> trust_domain_v3"
  shows "\<not> holding_admitted endpoint answers st sender time command"
  using assms by (simp add: holding_admitted_def holding_request_identified_def)

theorem holding_with_an_identifier_not_derived_is_not_admitted:
  assumes "\<And>chain. holding_operation_id command \<noteq>
             holding_operation_id_derivation endpoint chain command"
  shows "\<not> holding_admitted endpoint answers st sender time command"
  using assms by (simp add: holding_admitted_def holding_request_identified_def)

text \<open>A request completed for another endpoint address is admitted by no endpoint but that
  one: the endpoint address is a word of the preimage.\<close>

theorem request_completed_for_another_endpoint_is_not_admitted:
  assumes OTHER: "other_endpoint \<noteq> endpoint"
  shows "\<not> holding_admitted endpoint answers st sender time
           (complete_holding_request other_endpoint chain command)"
proof
  assume "holding_admitted endpoint answers st sender time
            (complete_holding_request other_endpoint chain command)"
  then obtain other_chain where SAME:
      "holding_operation_id_derivation other_endpoint chain command =
       holding_operation_id_derivation endpoint other_chain command"
    by (auto simp: holding_admitted_def holding_request_identified_def complete_holding_request_def
        holding_operation_id_derivation_ignores_the_identifier)
  then show False using OTHER by (simp add: holding_operation_id_derivation_eq_iff)
qed

text \<open>An identifier names one request: two identified requests with the same identifier are
  the same request.\<close>

theorem identified_requests_with_one_identifier_are_one_request:
  assumes FIRST: "holding_request_identified endpoint first"
      and SECOND: "holding_request_identified endpoint second"
      and SAME: "holding_operation_id first = holding_operation_id second"
  shows "first = second"
proof -
  obtain first_chain where C1:
      "holding_operation_id first = holding_operation_id_derivation endpoint first_chain first"
    using FIRST by (auto simp: holding_request_identified_def)
  obtain second_chain where C2:
      "holding_operation_id second = holding_operation_id_derivation endpoint second_chain second"
    using SECOND by (auto simp: holding_request_identified_def)
  have WORDS: "holding_request_words (first\<lparr>holding_operation_id := 0\<rparr>) =
               holding_request_words (second\<lparr>holding_operation_id := 0\<rparr>)"
    using C1 C2 SAME by (simp add: holding_operation_id_derivation_eq_iff)
  have KIND: "holding_operation first = holding_operation second"
    using WORDS
    by (cases "holding_operation first"; cases "holding_operation second")
       (simp_all add: holding_request_words_def)
  show ?thesis
    using WORDS KIND SAME
    by (intro trust_holding_command.equality) (simp_all add: holding_request_words_def)
qed

text \<open>The identifier of an identified holding request is apart from every command
  identifier derived for an endpoint address.\<close>

theorem identified_holding_identifier_is_apart_from_every_command_identifier:
  assumes IDENTIFIED: "holding_request_identified endpoint command"
      and ADDRESS: "command_endpoint < 2 ^ 160"
  shows "holding_operation_id command \<noteq>
           list_encode (command_identifier_preimage command_domain command_endpoint command_chain
             command_words)"
proof -
  obtain chain where ID:
      "holding_operation_id command = holding_operation_id_derivation endpoint chain command"
    using IDENTIFIED by (auto simp: holding_request_identified_def)
  show ?thesis
    unfolding ID holding_operation_id_derivation_def holding_operation_id_preimage_def
    by (rule conjunct2[OF holding_identifier_separated[OF ADDRESS]])
qed

section \<open>The holding branch of an abstract transaction\<close>

text \<open>A holding step carries the request and the evidence of a holding operation and
  neither witness of a typed command, so it reports no kernel receipt.\<close>

definition expected_holding_state ::
  "trust_address \<Rightarrow> trust_transaction_abstraction \<Rightarrow> trust_compositional_state option"
where
  "expected_holding_state endpoint abstraction =
     (case (abstraction_command abstraction, abstraction_holding_witness abstraction,
            abstraction_forward_witness abstraction, abstraction_reversal_witness abstraction) of
        (Some (TRUST_Holding command), Some witness, None, None) \<Rightarrow>
          (if (\<exists>answers. holding_admitted endpoint answers (abstraction_pre_state abstraction)
                 (abstraction_sender abstraction) (abstraction_time abstraction) command)
           then Some (holding_success_state (abstraction_pre_state abstraction) command witness)
           else None)
      | _ \<Rightarrow> None)"

theorem expected_holding_state_is_an_admitted_holding_operation:
  assumes "expected_holding_state endpoint abstraction = Some post"
  shows "\<exists>command witness answers.
           abstraction_command abstraction = Some (TRUST_Holding command) \<and>
           abstraction_holding_witness abstraction = Some witness \<and>
           holding_admitted endpoint answers (abstraction_pre_state abstraction)
             (abstraction_sender abstraction) (abstraction_time abstraction) command \<and>
           post = holding_success_state (abstraction_pre_state abstraction) command witness"
  using assms
  by (auto simp: expected_holding_state_def
      split: option.splits trust_typed_command.splits if_splits)

theorem kernel_and_holding_branches_are_exclusive:
  assumes "expected_success_state abstraction = Some post"
  shows "expected_holding_state endpoint abstraction = None"
  using assms
  by (auto simp: expected_success_state_def expected_holding_state_def
      split: option.splits trust_typed_command.splits if_splits)

theorem holding_branch_carries_no_kernel_receipt:
  assumes "expected_holding_state endpoint abstraction = Some post"
  shows "abstraction_forward_witness abstraction = None \<and>
         abstraction_reversal_witness abstraction = None \<and>
         abstraction_receipt abstraction = None"
  using assms
  by (auto simp: expected_holding_state_def abstraction_receipt_def
      split: option.splits trust_typed_command.splits if_splits)

end
