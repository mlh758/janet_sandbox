# frozen_string_literal: true

module JanetSandbox
  # Built-in DSLs provided by the janet_sandbox gem.
  #
  # These DSLs can be registered and enabled in your configuration:
  #
  #   JanetSandbox.configure do |config|
  #     config.register_dsl(:code_inspector, JanetSandbox::BuiltinDsls::CODE_INSPECTOR)
  #     config.enable_dsl(:code_inspector)
  #   end
  #
  module BuiltinDsls
    DSL_DIR = File.expand_path("dsls", __dir__)

    # Code Inspector DSL - Parse and inspect Janet code structure without execution.
    #
    # Provides functions:
    # - parse-to-tree: Parse code string into a structured tree
    # - parse-all-to-tree: Parse multiple expressions into array of trees
    # - to-tree: Convert a parsed Janet value into a tree representation
    # - extract-symbols: Get all symbol names from an expression
    # - extract-calls: Get all function/macro call names from an expression
    # - validate-syntax: Check if code is syntactically valid
    #
    # @example
    #   JanetSandbox.register_dsl(:code_inspector, JanetSandbox::BuiltinDsls::CODE_INSPECTOR)
    #   result = JanetSandbox.evaluate(
    #     source: '(parse-to-tree "(if (> x 3) (foo) (bar))")',
    #     context: {},
    #     dsls: [:code_inspector]
    #   )
    #   result.raw
    #   # => { type: "call", op: "if", args: [...] }
    #
    CODE_INSPECTOR = File.read(File.join(DSL_DIR, "code_inspector.janet")).freeze
  end
end
