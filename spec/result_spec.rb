# frozen_string_literal: true

require "spec_helper"

RSpec.describe JanetSandbox::Result do
  describe "#initialize" do
    it "accepts raw data" do
      result = described_class.new(raw: { foo: "bar" })

      expect(result.raw).to eq({ foo: "bar" })
    end

    it "accepts non-hash raw data" do
      result = described_class.new(raw: 42)

      expect(result.raw).to eq(42)
    end
  end

  describe "#raw" do
    it "returns the raw data" do
      result = described_class.new(raw: [1, 2, 3])

      expect(result.raw).to eq([1, 2, 3])
    end
  end

  describe "#to_h" do
    it "returns hash directly when raw is a hash" do
      result = described_class.new(raw: { name: "test", value: 42 })

      expect(result.to_h).to eq({ name: "test", value: 42 })
    end

    it "wraps non-hash raw data in value key" do
      result = described_class.new(raw: 42)

      expect(result.to_h).to eq({ value: 42 })
    end

    it "wraps array in value key" do
      result = described_class.new(raw: [1, 2, 3])

      expect(result.to_h).to eq({ value: [1, 2, 3] })
    end

    it "wraps string in value key" do
      result = described_class.new(raw: "hello")

      expect(result.to_h).to eq({ value: "hello" })
    end
  end

  describe "#to_json" do
    it "returns JSON string for hash data" do
      result = described_class.new(raw: { name: "test" })

      json = result.to_json
      parsed = JSON.parse(json)

      expect(parsed["name"]).to eq("test")
    end

    it "returns JSON string for non-hash data" do
      result = described_class.new(raw: 42)

      json = result.to_json
      parsed = JSON.parse(json)

      expect(parsed["value"]).to eq(42)
    end
  end

  describe "#[]" do
    it "accesses raw data by symbol key" do
      result = described_class.new(raw: { custom: "value", other: 123 })

      expect(result[:custom]).to eq("value")
    end

    it "accesses raw data by string key" do
      result = described_class.new(raw: { "string_key" => "value" })

      expect(result["string_key"]).to eq("value")
    end

    it "tries both symbol and string keys" do
      result = described_class.new(raw: { name: "symbol" })

      expect(result["name"]).to eq("symbol")
    end

    it "returns nil for missing keys" do
      result = described_class.new(raw: { foo: "bar" })

      expect(result[:missing]).to be_nil
    end

    it "correctly returns false values" do
      result = described_class.new(raw: { valid: false, enabled: false })

      expect(result[:valid]).to eq(false)
      expect(result[:enabled]).to eq(false)
    end

    it "correctly returns nil values" do
      result = described_class.new(raw: { value: nil })

      expect(result[:value]).to be_nil
    end

    it "returns nil for non-hash raw data" do
      result = described_class.new(raw: "not a hash")

      expect(result[:anything]).to be_nil
    end

    it "returns nil for array raw data" do
      result = described_class.new(raw: [1, 2, 3])

      expect(result[:anything]).to be_nil
    end
  end
end
