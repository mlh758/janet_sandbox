# frozen_string_literal: true

require "spec_helper"

# These specs require the WASM binary to be present
# Skip them if janet.wasm is not available
RSpec.describe JanetSandbox::Sandbox, :wasm do
  let(:wasm_available?) do
    File.exist?(JanetSandbox.configuration.wasm_path)
  end

  before do
    skip "janet.wasm not available" unless wasm_available?
  end

  let(:engine) { JanetSandbox::Engine.new }

  describe "#evaluate" do
    context "with simple expressions" do
      it "evaluates arithmetic" do
        result = engine.evaluate(source: "(+ 1 2 3)", context: {})

        expect(result.raw).to eq(6)
      end

      it "evaluates string expressions" do
        result = engine.evaluate(source: '"hello"', context: {})

        expect(result.raw).to eq("hello")
      end

      it "evaluates arrays" do
        result = engine.evaluate(source: "[1 2 3]", context: {})

        expect(result.raw).to eq([1, 2, 3])
      end
    end

    context "with context access" do
      it "provides ctx variable" do
        result = engine.evaluate(
          source: '(get ctx :name)',
          context: { name: "Alice" }
        )

        expect(result.raw).to eq("Alice")
      end

      it "handles nested context" do
        result = engine.evaluate(
          source: '(get-in ctx [:user :role])',
          context: { user: { role: "admin" } }
        )

        expect(result.raw).to eq("admin")
      end
    end

    context "with DSLs" do
      before do
        JanetSandbox.configure do |config|
          config.register_dsl(:test_helpers, <<~'JANET')
            (defn double [x] (* x 2))
            (defn greet [name] (string "Hello, " name "!"))
          JANET
        end
      end

      it "makes DSL functions available" do
        result = engine.evaluate(
          source: "(double 21)",
          context: {},
          dsls: [:test_helpers]
        )

        expect(result.raw).to eq(42)
      end

      it "uses default DSLs when not specified" do
        JanetSandbox.configuration.enable_dsl(:test_helpers)

        result = engine.evaluate(
          source: '(greet "World")',
          context: {}
        )

        expect(result.raw).to eq("Hello, World!")
      end

      it "can override default DSLs per evaluation" do
        JanetSandbox.configuration.enable_dsl(:test_helpers)

        result = engine.evaluate(
          source: "(+ 1 2)",
          context: {},
          dsls: []  # Empty array disables all DSLs
        )

        expect(result.raw).to eq(3)
      end

      it "makes DSL functions unavailable when overridden with empty array" do
        JanetSandbox.configuration.enable_dsl(:test_helpers)

        expect {
          engine.evaluate(
            source: '(greet "World")',
            context: {},
            dsls: []
          )
        }.to raise_error(JanetSandbox::EvaluationError)
      end
    end

    context "with structured results" do
      it "parses visibility correctly" do
        result = engine.evaluate(
          source: '{:visibility {:admin true :secret false}}',
          context: {}
        )

        expect(result.visible?(:admin)).to be true
        expect(result.visible?(:secret)).to be false
      end

      it "parses validation correctly" do
        result = engine.evaluate(
          source: '{:validation {:email "Invalid email"}}',
          context: {}
        )

        expect(result.error_for(:email)).to eq("Invalid email")
        expect(result.valid?).to be false
      end

      it "parses computed values correctly" do
        result = engine.evaluate(
          source: '{:computed {:total 150 :tax 12}}',
          context: {}
        )

        expect(result.value_for(:total)).to eq(150)
        expect(result.value_for(:tax)).to eq(12)
      end
    end

    context "with security restrictions" do
      it "blocks file system access" do
        expect {
          engine.evaluate(source: '(file/open "/etc/passwd" :r)', context: {})
        }.to raise_error(JanetSandbox::EvaluationError)
      end

      it "blocks os/execute" do
        expect {
          engine.evaluate(source: '(os/execute ["ls"] :p)', context: {})
        }.to raise_error(JanetSandbox::EvaluationError)
      end

      it "blocks net operations" do
        expect {
          engine.evaluate(source: '(net/connect "example.com" "80")', context: {})
        }.to raise_error(JanetSandbox::EvaluationError)
      end

      it "blocks eval" do
        expect {
          engine.evaluate(source: '(eval (quote (os/exit 1)))', context: {})
        }.to raise_error(JanetSandbox::EvaluationError)
      end
    end

    context "with resource limits" do
      it "raises TimeoutError for infinite loops" do
        expect {
          engine.evaluate(source: "(while true nil)", context: {})
        }.to raise_error(JanetSandbox::TimeoutError)
      end

      it "respects custom fuel limit" do
        sandbox = engine.sandbox(fuel: 100)

        expect {
          sandbox.evaluate(source: "(for i 0 1000 (+ i 1))", context: {})
        }.to raise_error(JanetSandbox::TimeoutError)
      end
    end

    context "with evaluation errors" do
      it "raises EvaluationError for syntax errors" do
        expect {
          engine.evaluate(source: "(+ 1 2", context: {})  # Missing closing paren
        }.to raise_error(JanetSandbox::EvaluationError)
      end

      it "raises EvaluationError for undefined symbols" do
        expect {
          engine.evaluate(source: "(undefined-function)", context: {})
        }.to raise_error(JanetSandbox::EvaluationError)
      end

      it "includes Janet error message" do
        begin
          engine.evaluate(source: "(undefined-thing)", context: {})
        rescue JanetSandbox::EvaluationError => e
          expect(e.janet_error).to be_a(String)
          expect(e.janet_error).not_to be_empty
        end
      end
    end
  end
end
