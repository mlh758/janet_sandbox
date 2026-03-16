# frozen_string_literal: true

require "spec_helper"

RSpec.describe JanetSandbox do
  describe ".configuration" do
    it "returns a Configuration instance" do
      expect(described_class.configuration).to be_a(JanetSandbox::Configuration)
    end

    it "returns the same instance on multiple calls" do
      config1 = described_class.configuration
      config2 = described_class.configuration

      expect(config1).to equal(config2)
    end
  end

  describe ".configure" do
    it "yields the configuration" do
      yielded = nil
      described_class.configure { |c| yielded = c }

      expect(yielded).to be_a(JanetSandbox::Configuration)
    end

    it "allows setting configuration values" do
      described_class.configure do |config|
        config.fuel_limit = 200_000
      end

      expect(described_class.configuration.fuel_limit).to eq(200_000)
    end

    it "returns the configuration" do
      result = described_class.configure { |c| }

      expect(result).to eq(described_class.configuration)
    end
  end

  describe ".reset_configuration!" do
    it "creates a fresh configuration" do
      described_class.configure { |c| c.fuel_limit = 999 }

      described_class.reset_configuration!

      expect(described_class.configuration.fuel_limit).to eq(100_000)
    end
  end

  describe ".register_dsl" do
    it "registers a DSL via the configuration" do
      described_class.register_dsl(:my_dsl, "(+ 1 2)")

      expect(described_class.dsl_registered?(:my_dsl)).to be true
    end
  end

  describe ".dsl_names" do
    it "returns registered DSL names" do
      described_class.register_dsl(:foo, "code")
      described_class.register_dsl(:bar, "code")

      expect(described_class.dsl_names).to include(:foo, :bar)
    end
  end

  describe "VERSION" do
    it "is defined" do
      expect(JanetSandbox::VERSION).to be_a(String)
      expect(JanetSandbox::VERSION).to match(/\d+\.\d+\.\d+/)
    end
  end
end
