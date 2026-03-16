# Validation DSL Helpers
#
# This DSL provides common validation functions.
# Can be used standalone or combined with form_helpers.
#
# Register it in your application:
#
#   JanetSandbox.configure do |config|
#     config.register_dsl(:validation_helpers, File.read("path/to/validation_helpers.janet"))
#     config.enable_dsl(:validation_helpers)
#   end

# Email validation pattern
(def email-pattern
  ~{:main (* :start (some :local) "@" (some :domain) "." (between 2 10 :alpha) :end)
    :start (if-not :s 0)
    :end (if-not :s -1)
    :local (+ :w (set "._+-"))
    :domain (+ :w (set ".-"))})

(defn valid-email? [value]
  "Check if value is a valid email address"
  (if (nil? value)
    false
    (not (nil? (peg/match email-pattern value)))))

# Phone validation (basic - digits, spaces, dashes, parens)
(def phone-pattern
  ~{:main (* :start (between 10 20 :phone-char) :end)
    :start (if-not :s 0)
    :end (if-not :s -1)
    :phone-char (+ :d (set " ()-+"))})

(defn valid-phone? [value]
  "Check if value looks like a phone number"
  (if (nil? value)
    false
    (not (nil? (peg/match phone-pattern value)))))

(defn min-length? [value min]
  "Check if string has at least min characters"
  (if (nil? value)
    false
    (>= (length value) min)))

(defn max-length? [value max]
  "Check if string has at most max characters"
  (if (nil? value)
    true
    (<= (length value) max)))

(defn in-range? [value min max]
  "Check if numeric value is within range (inclusive)"
  (and (not (nil? value))
       (>= value min)
       (<= value max)))

(defn positive? [value]
  "Check if value is a positive number"
  (and (number? value) (> value 0)))

(defn non-negative? [value]
  "Check if value is zero or positive"
  (and (number? value) (>= value 0)))

(defn matches-pattern? [value pattern]
  "Check if value matches a PEG pattern"
  (if (nil? value)
    false
    (not (nil? (peg/match pattern value)))))

(defn not-blank? [value]
  "Check if value is not nil and not an empty string"
  (and (not (nil? value))
       (not= value "")
       (if (string? value)
         (not= (string/trim value) "")
         true)))

(defn all-valid? [& predicates]
  "Return true only if all predicates are truthy"
  (all truthy? predicates))

(defn any-valid? [& predicates]
  "Return true if any predicate is truthy"
  (some truthy? predicates))
