# Form DSL Helpers
#
# This DSL provides functions for building dynamic form rules.
# Register it in your application:
#
#   JanetSandbox.configure do |config|
#     config.register_dsl(:form_helpers, File.read("path/to/form_helpers.janet"))
#     config.enable_dsl(:form_helpers)
#   end
#
# Expected context structure:
#   {
#     values: { field_name: value, ... },
#     user: { role: "admin", id: 1, ... },
#     meta: { form_id: 123, ... }
#   }

(defn get-field [name]
  "Get the current value of a form field"
  (get-in ctx [:values (keyword name)]))

(defn get-user [key]
  "Get a property from the current user context"
  (get-in ctx [:user (keyword key)]))

(defn get-meta [key]
  "Get form metadata"
  (get-in ctx [:meta (keyword key)]))

(defn show [field]
  "Mark a field as visible"
  {:action :show :field (keyword field)})

(defn hide [field]
  "Mark a field as hidden"
  {:action :hide :field (keyword field)})

(defn require-field [field message]
  "Add a required validation to a field"
  {:action :require :field (keyword field) :message message})

(defn set-value [field value]
  "Set a computed value for a field"
  {:action :set-value :field (keyword field) :value value})

(defn add-error [field message]
  "Add a validation error to a field"
  {:action :error :field (keyword field) :message message})

(defn add-warning [field message]
  "Add a validation warning to a field"
  {:action :warning :field (keyword field) :message message})

(defn validate [field pred message]
  "Conditionally add an error if pred is falsy"
  (when (not pred)
    (add-error field message)))

(defn field-present? [name]
  "Check if a field has a non-nil, non-empty value"
  (let [v (get-field name)]
    (and (not (nil? v)) (not= v ""))))

(defn field-matches? [name pattern]
  "Check if a field value matches a PEG pattern"
  (not (nil? (peg/find pattern (or (get-field name) "")))))

(defn when-field [name value body-fn]
  "Execute body-fn when field equals value"
  (when (= (get-field name) value) (body-fn)))

(defn one-of? [value options]
  "Check if value is one of the given options"
  (not (nil? (find |(= $ value) options))))

(defn collect-actions [& forms]
  "Collect all non-nil action results into categorized maps"
  (def actions (filter truthy? (flatten forms)))
  (def result {:visibility {} :validation {} :computed {}})
  (each a actions
    (case (a :action)
      :show     (put-in result [:visibility (a :field)] true)
      :hide     (put-in result [:visibility (a :field)] false)
      :error    (put-in result [:validation (a :field)] (a :message))
      :warning  (put-in result [:validation (a :field)]
                  (string "Warning: " (a :message)))
      :require  (when (not (field-present? (string (a :field))))
                  (put-in result [:validation (a :field)] (a :message)))
      :set-value (put-in result [:computed (a :field)] (a :value))))
  result)
