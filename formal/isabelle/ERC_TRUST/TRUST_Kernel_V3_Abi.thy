(*
  ABI shapes of the kernel version 3 requests, apart from the generated
  runtime bridge.  The word layouts, lengths, and selectors below are decimal
  constants written from the values the version 3 specification states; no
  theory derives them from a machine-readable kernel definition.

  The generated bridge binds the anchor runtimes and keeps the version 2
  shapes.  The canonical-form predicate below takes the shape as a parameter,
  so the same guard theorems hold for the version 2 constants of the bridge
  and for the version 3 shapes of the reversal and holding requests.  The
  action request has the same shape and the same selectors in both versions.
*)

theory TRUST_Kernel_V3_Abi
  imports TRUST_C0_Decode_Slices
begin

record abi_request_shape =
  shape_word_count :: nat
  shape_enum_words :: "(nat \<times> nat) list"
  shape_address_words :: "nat list"
  shape_uint64_words :: "nat list"
  shape_uint48_words :: "nat list"

definition canonical_shape_words :: "abi_request_shape \<Rightarrow> nat list \<Rightarrow> bool" where
  "canonical_shape_words shape words \<longleftrightarrow>
     length words = shape_word_count shape \<and>
     enums_fit words (shape_enum_words shape) \<and>
     words_fit 160 words (shape_address_words shape) \<and>
     words_fit 64 words (shape_uint64_words shape) \<and>
     words_fit 48 words (shape_uint48_words shape)"

definition shape_calldata_bytes :: "abi_request_shape \<Rightarrow> nat" where
  "shape_calldata_bytes shape = 4 + 32 * shape_word_count shape"

section \<open>The shapes of the bridge constants are instances\<close>

definition action_shape :: abi_request_shape where
  "action_shape =
     \<lparr>shape_word_count = action_word_count,
      shape_enum_words = action_enum_words,
      shape_address_words = action_address_words,
      shape_uint64_words = action_uint64_words,
      shape_uint48_words = action_uint48_words\<rparr>"

definition reversal_shape_v2 :: abi_request_shape where
  "reversal_shape_v2 =
     \<lparr>shape_word_count = reversal_word_count,
      shape_enum_words = reversal_enum_words,
      shape_address_words = reversal_address_words,
      shape_uint64_words = reversal_uint64_words,
      shape_uint48_words = reversal_uint48_words\<rparr>"

theorem action_canonicality_is_the_shape_instance:
  "canonical_action_words words \<longleftrightarrow> canonical_shape_words action_shape words"
  by (simp add: canonical_action_words_def canonical_shape_words_def action_shape_def)

theorem version_2_reversal_canonicality_is_the_shape_instance:
  "canonical_reversal_words words \<longleftrightarrow> canonical_shape_words reversal_shape_v2 words"
  by (simp add: canonical_reversal_words_def canonical_shape_words_def reversal_shape_v2_def)

section \<open>Version 3 shapes (kernel definition, reversal and holding requests)\<close>

text \<open>
  A version 3 reversal request has thirteen words: the destination is the
  address word after the reversal kind.  A holding request has fourteen
  words: the operation kind, then the account and the counterparty.
\<close>

definition reversal_shape_v3 :: abi_request_shape where
  "reversal_shape_v3 =
     \<lparr>shape_word_count = 13,
      shape_enum_words = [(3, 3)],
      shape_address_words = [4],
      shape_uint64_words = [6, 9],
      shape_uint48_words = [11, 12]\<rparr>"

definition holding_shape_v3 :: abi_request_shape where
  "holding_shape_v3 =
     \<lparr>shape_word_count = 14,
      shape_enum_words = [(2, 3)],
      shape_address_words = [3, 4],
      shape_uint64_words = [7, 10],
      shape_uint48_words = [12, 13]\<rparr>"

definition reversal_entrypoint_selector_v3 :: nat where
  "reversal_entrypoint_selector_v3 = 3080191785"
definition native_route_reversal_selector_v3 :: nat where
  "native_route_reversal_selector_v3 = 773917151"
definition holding_entrypoint_selector_v3 :: nat where
  "holding_entrypoint_selector_v3 = 2431572503"

definition reversal_selectors_v3 :: "nat set" where
  "reversal_selectors_v3 = {reversal_entrypoint_selector_v3, native_route_reversal_selector_v3}"

theorem version_3_calldata_lengths:
  "shape_calldata_bytes action_shape = 644 \<and>
   shape_calldata_bytes reversal_shape_v3 = 420 \<and>
   shape_calldata_bytes holding_shape_v3 = 452 \<and>
   shape_calldata_bytes reversal_shape_v2 = 388"
  by (simp add: shape_calldata_bytes_def reversal_shape_v3_def holding_shape_v3_def
      reversal_shape_v2_def reversal_word_count_def action_shape_def action_word_count_def)

section \<open>Guard theorems, generic in the shape\<close>

theorem shape_canonicality_is_exact_guard_conjunction:
  "canonical_shape_words shape words \<longleftrightarrow>
     (length words = shape_word_count shape \<and>
      (\<forall>(index, bound)\<in>set (shape_enum_words shape). c0_enum_guard bound (words ! index)) \<and>
      (\<forall>index\<in>set (shape_address_words shape). c0_unsigned_guard 160 (words ! index)) \<and>
      (\<forall>index\<in>set (shape_uint64_words shape). c0_unsigned_guard 64 (words ! index)) \<and>
      (\<forall>index\<in>set (shape_uint48_words shape). c0_unsigned_guard 48 (words ! index)))"
  by (simp add: canonical_shape_words_def enums_fit_def words_fit_def c0_enum_guard_def
      c0_unsigned_guard_accepts_iff_word_fits)

theorem noncanonical_shape_length_is_rejected:
  assumes "length words \<noteq> shape_word_count shape"
  shows "\<not> canonical_shape_words shape words"
  using assms by (simp add: canonical_shape_words_def)

theorem dirty_shape_address_high_bits_are_rejected:
  assumes "index \<in> set (shape_address_words shape)"
      and "words ! index \<ge> 2 ^ 160"
  shows "\<not> canonical_shape_words shape words"
proof
  assume CANONICAL: "canonical_shape_words shape words"
  have FIT: "words_fit 160 words (shape_address_words shape)"
    using CANONICAL by (simp add: canonical_shape_words_def)
  have "word_fits 160 (words ! index)" using FIT assms(1) unfolding words_fit_def by blast
  then show False using assms(2) by (simp add: word_fits_def)
qed

theorem dirty_shape_enum_is_rejected:
  assumes "(index, bound) \<in> set (shape_enum_words shape)"
      and "words ! index \<ge> bound"
  shows "\<not> canonical_shape_words shape words"
proof
  assume CANONICAL: "canonical_shape_words shape words"
  have FIT: "enums_fit words (shape_enum_words shape)"
    using CANONICAL by (simp add: canonical_shape_words_def)
  have "words ! index < bound" using FIT assms(1) by (fastforce simp: enums_fit_def)
  then show False using assms(2) by simp
qed

theorem dirty_shape_uint64_high_bits_are_rejected:
  assumes "index \<in> set (shape_uint64_words shape)"
      and "words ! index \<ge> 2 ^ 64"
  shows "\<not> canonical_shape_words shape words"
proof
  assume CANONICAL: "canonical_shape_words shape words"
  have FIT: "words_fit 64 words (shape_uint64_words shape)"
    using CANONICAL by (simp add: canonical_shape_words_def)
  have "word_fits 64 (words ! index)" using FIT assms(1) unfolding words_fit_def by blast
  then show False using assms(2) by (simp add: word_fits_def)
qed

theorem dirty_shape_uint48_high_bits_are_rejected:
  assumes "index \<in> set (shape_uint48_words shape)"
      and "words ! index \<ge> 2 ^ 48"
  shows "\<not> canonical_shape_words shape words"
proof
  assume CANONICAL: "canonical_shape_words shape words"
  have FIT: "words_fit 48 words (shape_uint48_words shape)"
    using CANONICAL by (simp add: canonical_shape_words_def)
  have "word_fits 48 (words ! index)" using FIT assms(1) unfolding words_fit_def by blast
  then show False using assms(2) by (simp add: word_fits_def)
qed

section \<open>Version 3 instances\<close>

theorem noncanonical_reversal_length_is_rejected_v3:
  assumes "length words \<noteq> 13"
  shows "\<not> canonical_shape_words reversal_shape_v3 words"
  using assms by (simp add: canonical_shape_words_def reversal_shape_v3_def)

theorem noncanonical_holding_length_is_rejected:
  assumes "length words \<noteq> 14"
  shows "\<not> canonical_shape_words holding_shape_v3 words"
  using assms by (simp add: canonical_shape_words_def holding_shape_v3_def)

theorem dirty_reversal_destination_high_bits_are_rejected:
  assumes "words ! 4 \<ge> 2 ^ 160"
  shows "\<not> canonical_shape_words reversal_shape_v3 words"
  by (rule dirty_shape_address_high_bits_are_rejected[where index = 4])
     (use assms in \<open>simp_all add: reversal_shape_v3_def\<close>)

theorem dirty_reversal_kind_is_rejected_v3:
  assumes "words ! 3 \<ge> 3"
  shows "\<not> canonical_shape_words reversal_shape_v3 words"
  by (rule dirty_shape_enum_is_rejected[where index = 3 and bound = 3])
     (use assms in \<open>simp_all add: reversal_shape_v3_def\<close>)

theorem dirty_holding_account_high_bits_are_rejected:
  assumes "words ! 3 \<ge> 2 ^ 160"
  shows "\<not> canonical_shape_words holding_shape_v3 words"
  by (rule dirty_shape_address_high_bits_are_rejected[where index = 3])
     (use assms in \<open>simp_all add: holding_shape_v3_def\<close>)

theorem dirty_holding_counterparty_high_bits_are_rejected:
  assumes "words ! 4 \<ge> 2 ^ 160"
  shows "\<not> canonical_shape_words holding_shape_v3 words"
  by (rule dirty_shape_address_high_bits_are_rejected[where index = 4])
     (use assms in \<open>simp_all add: holding_shape_v3_def\<close>)

theorem dirty_holding_kind_is_rejected:
  assumes "words ! 2 \<ge> 3"
  shows "\<not> canonical_shape_words holding_shape_v3 words"
  by (rule dirty_shape_enum_is_rejected[where index = 2 and bound = 3])
     (use assms in \<open>simp_all add: holding_shape_v3_def\<close>)

theorem dirty_holding_epoch_high_bits_are_rejected:
  assumes "words ! 7 \<ge> 2 ^ 64 \<or> words ! 10 \<ge> 2 ^ 64"
  shows "\<not> canonical_shape_words holding_shape_v3 words"
  using assms
    dirty_shape_uint64_high_bits_are_rejected[where shape = holding_shape_v3 and index = 7
      and words = words]
    dirty_shape_uint64_high_bits_are_rejected[where shape = holding_shape_v3 and index = 10
      and words = words]
  by (auto simp: holding_shape_v3_def)

theorem dirty_holding_window_high_bits_are_rejected:
  assumes "words ! 12 \<ge> 2 ^ 48 \<or> words ! 13 \<ge> 2 ^ 48"
  shows "\<not> canonical_shape_words holding_shape_v3 words"
  using assms
    dirty_shape_uint48_high_bits_are_rejected[where shape = holding_shape_v3 and index = 12
      and words = words]
    dirty_shape_uint48_high_bits_are_rejected[where shape = holding_shape_v3 and index = 13
      and words = words]
  by (auto simp: holding_shape_v3_def)

theorem version_3_reversal_has_an_address_word_that_version_2_lacks:
  "shape_address_words reversal_shape_v2 = [] \<and> shape_address_words reversal_shape_v3 = [4]"
  by (simp add: reversal_shape_v2_def reversal_shape_v3_def reversal_address_words_def)

section \<open>The three version 3 requests are told apart by selector and by shape\<close>

datatype v3_request_class = V3_Action | V3_Reversal | V3_Holding

definition decode_v3_request :: "nat \<Rightarrow> nat list \<Rightarrow> v3_request_class option" where
  "decode_v3_request selector words =
     (if selector \<in> action_selectors \<and> canonical_shape_words action_shape words
      then Some V3_Action
      else if selector \<in> reversal_selectors_v3 \<and> canonical_shape_words reversal_shape_v3 words
      then Some V3_Reversal
      else if selector = holding_entrypoint_selector_v3 \<and> canonical_shape_words holding_shape_v3 words
      then Some V3_Holding
      else None)"

theorem version_3_selectors_are_pairwise_distinct:
  "action_selectors \<inter> reversal_selectors_v3 = {} \<and>
   holding_entrypoint_selector_v3 \<notin> action_selectors \<and>
   holding_entrypoint_selector_v3 \<notin> reversal_selectors_v3 \<and>
   reversal_selectors_v3 \<inter> reversal_selectors = {}"
  by (simp add: reversal_selectors_v3_def reversal_selectors_def action_selectors_def
      holding_entrypoint_selector_v3_def reversal_entrypoint_selector_v3_def
      native_route_reversal_selector_v3_def reversal_entrypoint_selector_def
      native_route_reversal_selector_def action_entrypoint_selector_def
      native_route_action_selector_def)

theorem no_words_are_canonical_under_two_version_3_shapes:
  "\<not> (canonical_shape_words action_shape words \<and> canonical_shape_words reversal_shape_v3 words) \<and>
   \<not> (canonical_shape_words action_shape words \<and> canonical_shape_words holding_shape_v3 words) \<and>
   \<not> (canonical_shape_words reversal_shape_v3 words \<and> canonical_shape_words holding_shape_v3 words)"
  by (auto simp: canonical_shape_words_def reversal_shape_v3_def holding_shape_v3_def
      action_shape_def action_word_count_def)

theorem decoded_class_follows_selector_and_shape:
  "(decode_v3_request selector words = Some V3_Action \<longleftrightarrow>
      selector \<in> action_selectors \<and> canonical_shape_words action_shape words) \<and>
   (decode_v3_request selector words = Some V3_Reversal \<longleftrightarrow>
      selector \<in> reversal_selectors_v3 \<and> canonical_shape_words reversal_shape_v3 words) \<and>
   (decode_v3_request selector words = Some V3_Holding \<longleftrightarrow>
      selector = holding_entrypoint_selector_v3 \<and> canonical_shape_words holding_shape_v3 words)"
  using version_3_selectors_are_pairwise_distinct
  by (auto simp: decode_v3_request_def)

theorem unknown_selector_is_rejected_v3:
  assumes "selector \<notin> action_selectors"
      and "selector \<notin> reversal_selectors_v3"
      and "selector \<noteq> holding_entrypoint_selector_v3"
  shows "decode_v3_request selector words = None"
  using assms by (simp add: decode_v3_request_def)

theorem request_under_the_selector_of_another_class_is_rejected:
  assumes "canonical_shape_words holding_shape_v3 words"
      and "selector \<noteq> holding_entrypoint_selector_v3"
  shows "decode_v3_request selector words = None"
  using assms no_words_are_canonical_under_two_version_3_shapes[of words]
  by (auto simp: decode_v3_request_def)

section \<open>Calldata lengths the transaction relation refers to\<close>

definition holding_calldata_length :: nat where "holding_calldata_length = 452"
definition reversal_calldata_length_v3 :: nat where "reversal_calldata_length_v3 = 420"

theorem version_3_lengths_are_the_shape_lengths:
  "shape_calldata_bytes holding_shape_v3 = holding_calldata_length \<and>
   shape_calldata_bytes reversal_shape_v3 = reversal_calldata_length_v3"
  by (simp add: shape_calldata_bytes_def holding_shape_v3_def reversal_shape_v3_def
      holding_calldata_length_def reversal_calldata_length_v3_def)

end
