# frozen_string_literal: true

require "spec_helper"

RSpec.describe JanetSandbox::Configuration do
  subject(:config) { described_class.new }

  describe "#initialize" do
    it "sets default fuel_limit" do
      expect(config.fuel_limit).to eq(100_000)
    end

    it "sets default memory_limit" do
      expect(config.memory_limit).to eq(4 * 1024 * 1024)
    end

    it "sets default max_result_size" do
      expect(config.max_result_size).to eq(64 * 1024)
    end

    it "sets default sandbox_flags" do
      expect(config.sandbox_flags).to eq(%i[nonet nofs noprocess noenv])
    end

    it "has empty default_dsls" do
      expect(config.default_dsls).to eq([])
    end

    it "blocks dangerous symbols by default" do
      expect(config.blocked_symbols).to include("os/execute")
      expect(config.blocked_symbols).to include("file/open")
      expect(config.blocked_symbols).to include("net/connect")
      expect(config.blocked_symbols).to include("eval")
    end
  end

  describe "#register_dsl" do
    it "registers a DSL module" do
      config.register_dsl(:test_dsl, "(defn foo [] 42)")

      expect(config.dsl_registered?(:test_dsl)).to be true
    end

    it "stores the Janet source" do
      source = "(defn bar [] 123)"
      config.register_dsl(:my_dsl, source)

      expect(config.dsl_source(:my_dsl)).to eq(source)
    end

    it "stores an optional description" do
      config.register_dsl(:my_dsl, "(defn x [] 1)", description: "Test DSL")

      info = config.dsl_info(:my_dsl)
      expect(info[:description]).to eq("Test DSL")
    end

    it "accepts string names and converts to symbols" do
      config.register_dsl("string_name", "(+ 1 2)")

      expect(config.dsl_registered?(:string_name)).to be true
      expect(config.dsl_registered?("string_name")).to be true
    end

    it "returns self for chaining" do
      result = config.register_dsl(:a, "code")

      expect(result).to eq(config)
    end
  end

  describe "#unregister_dsl" do
    before do
      config.register_dsl(:temp_dsl, "(+ 1 2)")
      config.enable_dsl(:temp_dsl)
    end

    it "removes the DSL" do
      config.unregister_dsl(:temp_dsl)

      expect(config.dsl_registered?(:temp_dsl)).to be false
    end

    it "removes from default_dsls" do
      config.unregister_dsl(:temp_dsl)

      expect(config.default_dsls).not_to include(:temp_dsl)
    end
  end

  describe "#dsl_source" do
    it "raises DSLNotFoundError for unknown DSL" do
      expect {
        config.dsl_source(:nonexistent)
      }.to raise_error(JanetSandbox::DSLNotFoundError)
    end
  end

  describe "#dsl_names" do
    it "returns all registered DSL names" do
      config.register_dsl(:alpha, "a")
      config.register_dsl(:beta, "b")

      expect(config.dsl_names).to contain_exactly(:alpha, :beta)
    end
  end

  describe "#enable_dsl" do
    before do
      config.register_dsl(:my_dsl, "(+ 1 2)")
    end

    it "adds DSL to default_dsls" do
      config.enable_dsl(:my_dsl)

      expect(config.default_dsls).to include(:my_dsl)
    end

    it "does not duplicate when called multiple times" do
      config.enable_dsl(:my_dsl)
      config.enable_dsl(:my_dsl)

      expect(config.default_dsls.count(:my_dsl)).to eq(1)
    end

    it "raises for unregistered DSL" do
      expect {
        config.enable_dsl(:nonexistent)
      }.to raise_error(JanetSandbox::DSLNotFoundError)
    end
  end

  describe "#disable_dsl" do
    before do
      config.register_dsl(:my_dsl, "(+ 1 2)")
      config.enable_dsl(:my_dsl)
    end

    it "removes DSL from default_dsls" do
      config.disable_dsl(:my_dsl)

      expect(config.default_dsls).not_to include(:my_dsl)
    end
  end

  describe "#combined_dsl_source" do
    before do
      config.register_dsl(:dsl_a, "(def a 1)")
      config.register_dsl(:dsl_b, "(def b 2)")
    end

    it "combines multiple DSL sources" do
      combined = config.combined_dsl_source([:dsl_a, :dsl_b])

      expect(combined).to include("(def a 1)")
      expect(combined).to include("(def b 2)")
    end
  end

  describe "#validate!" do
    context "with valid configuration" do
      before do
        allow(File).to receive(:exist?).and_return(true)
      end

      it "does not raise" do
        expect { config.validate! }.not_to raise_error
      end
    end

    context "with missing WASM file" do
      before do
        config.wasm_path = "/nonexistent/janet.wasm"
      end

      it "raises an error" do
        expect { config.validate! }.to raise_error(JanetSandbox::Error, /not found/)
      end
    end

    context "with invalid fuel_limit" do
      before do
        allow(File).to receive(:exist?).and_return(true)
        config.fuel_limit = 0
      end

      it "raises an error" do
        expect { config.validate! }.to raise_error(JanetSandbox::Error, /fuel_limit/)
      end
    end

    context "with invalid memory_limit" do
      before do
        allow(File).to receive(:exist?).and_return(true)
        config.memory_limit = -1
      end

      it "raises an error" do
        expect { config.validate! }.to raise_error(JanetSandbox::Error, /memory_limit/)
      end
    end
  end
end
