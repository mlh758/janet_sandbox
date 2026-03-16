# Math DSL Helpers
#
# This DSL provides utility functions for calculations and aggregations.
# Useful for computed fields, pricing calculations, etc.
#
# Register it in your application:
#
#   JanetSandbox.configure do |config|
#     config.register_dsl(:math_helpers, File.read("path/to/math_helpers.janet"))
#     config.enable_dsl(:math_helpers)
#   end

(defn safe-number [value &opt default]
  "Convert value to number, returning default (0) if nil or not a number"
  (default default 0)
  (if (number? value)
    value
    (if (and (string? value) (not= value ""))
      (or (scan-number value) default)
      default)))

(defn sum [& values]
  "Sum all values, treating nil as 0"
  (reduce + 0 (map |(safe-number $) values)))

(defn product [& values]
  "Multiply all values, treating nil as 1"
  (reduce * 1 (map |(safe-number $ 1) values)))

(defn average [& values]
  "Calculate average of values, ignoring nil"
  (def nums (filter number? values))
  (if (empty? nums)
    0
    (/ (sum ;nums) (length nums))))

(defn percentage [value total]
  "Calculate percentage (value / total * 100)"
  (def t (safe-number total 1))
  (if (= t 0)
    0
    (* (/ (safe-number value) t) 100)))

(defn round-to [value decimals]
  "Round value to specified decimal places"
  (def multiplier (math/pow 10 decimals))
  (/ (math/round (* (safe-number value) multiplier)) multiplier))

(defn clamp [value min-val max-val]
  "Clamp value to be within min and max"
  (max min-val (min max-val (safe-number value))))

(defn lerp [a b t]
  "Linear interpolation between a and b by factor t (0-1)"
  (+ a (* (- b a) (clamp t 0 1))))

(defn tax [amount rate]
  "Calculate tax amount"
  (* (safe-number amount) (/ (safe-number rate) 100)))

(defn with-tax [amount rate]
  "Add tax to amount"
  (+ (safe-number amount) (tax amount rate)))

(defn discount [amount percent]
  "Calculate discount amount"
  (* (safe-number amount) (/ (safe-number percent) 100)))

(defn with-discount [amount percent]
  "Apply percentage discount to amount"
  (- (safe-number amount) (discount amount percent)))
