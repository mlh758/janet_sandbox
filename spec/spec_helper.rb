# frozen_string_literal: true

require "janet_sandbox"

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.filter_run_when_matching :focus
  config.disable_monkey_patching!
  config.warnings = true

  config.default_formatter = "doc" if config.files_to_run.one?
  config.order = :random
  Kernel.srand config.seed

  config.before(:each) do
    # Configure with test-friendly limits
    # Note: fuel_limit needs to be high enough for Janet initialization overhead
    # (sandbox setup, symbol blocking, JSON parsing, etc.)
    JanetSandbox.configure do |c|
      c.fuel_limit = 100_000_000
      # The sandbox() function doesn't work in WASM builds, but features are
      # already disabled at compile time (JANET_NO_NET, JANET_NO_PROCESSES, etc.)
      c.sandbox_flags = []
    end
  end

  config.after(:each) do
    # Reset configuration between tests
    JanetSandbox.reset_configuration!
  end
end
