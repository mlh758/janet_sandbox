# config/initializers/janet_sandbox.rb
#
# Example Rails initializer for JanetSandbox
# Copy and customize for your application.

JanetSandbox.configure do |config|
  # Execution limits
  config.fuel_limit    = 100_000   # ~100ms of computation
  config.memory_limit  = 4 * 1024 * 1024  # 4MB
  config.max_result_size = 64 * 1024  # 64KB

  # Optional: Override WASM path if you vendor it
  # config.wasm_path = Rails.root.join("vendor", "wasm", "janet.wasm").to_s

  # Register your DSLs
  # You can load from files or define inline

  # Option 1: Load from file
  # config.register_dsl(
  #   :form_helpers,
  #   File.read(Rails.root.join("lib", "janet_dsls", "form_helpers.janet")),
  #   description: "Form field helpers for visibility and validation"
  # )

  # Option 2: Define inline
  config.register_dsl(:form_helpers, <<~'JANET', description: "Form field helpers")
    (defn get-field [name]
      "Get the current value of a form field"
      (get-in ctx [:values (keyword name)]))

    (defn get-user [key]
      "Get a property from the current user context"
      (get-in ctx [:user (keyword key)]))

    (defn show [field]
      "Mark a field as visible"
      {:action :show :field (keyword field)})

    (defn hide [field]
      "Mark a field as hidden"
      {:action :hide :field (keyword field)})

    (defn add-error [field message]
      "Add a validation error to a field"
      {:action :error :field (keyword field) :message message})

    (defn set-value [field value]
      "Set a computed value for a field"
      {:action :set-value :field (keyword field) :value value})

    (defn field-present? [name]
      "Check if a field has a non-nil, non-empty value"
      (let [v (get-field name)]
        (and (not (nil? v)) (not= v ""))))

    (defn collect-actions [& forms]
      "Collect all non-nil action results into categorized maps"
      (def actions (filter truthy? (flatten forms)))
      (def result {:visibility {} :validation {} :computed {}})
      (each a actions
        (case (a :action)
          :show     (put-in result [:visibility (a :field)] true)
          :hide     (put-in result [:visibility (a :field)] false)
          :error    (put-in result [:validation (a :field)] (a :message))
          :set-value (put-in result [:computed (a :field)] (a :value))))
      result)
  JANET

  # Enable DSLs by default for all evaluations
  config.enable_dsl(:form_helpers)

  # Block additional symbols if needed
  # config.blocked_symbols << "some/dangerous-fn"
end
