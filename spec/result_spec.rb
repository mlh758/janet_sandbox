# frozen_string_literal: true

require "spec_helper"

RSpec.describe JanetSandbox::Result do
  describe "#initialize" do
    it "normalizes keys to strings" do
      result = described_class.new(
        visibility: { foo: true },
        validation: { bar: "error" },
        computed: { baz: 42 },
        raw: {}
      )

      expect(result.visibility).to eq({ "foo" => true })
      expect(result.validation).to eq({ "bar" => "error" })
      expect(result.computed).to eq({ "baz" => 42 })
    end
  end

  describe "#visible?" do
    subject(:result) do
      described_class.new(
        visibility: { shown: true, hidden: false },
        validation: {},
        computed: {},
        raw: {}
      )
    end

    it "returns true for visible fields" do
      expect(result.visible?(:shown)).to be true
      expect(result.visible?("shown")).to be true
    end

    it "returns false for hidden fields" do
      expect(result.visible?(:hidden)).to be false
    end

    it "returns true by default for unknown fields" do
      expect(result.visible?(:unknown)).to be true
    end
  end

  describe "#error_for" do
    subject(:result) do
      described_class.new(
        visibility: {},
        validation: { name: "Name is required" },
        computed: {},
        raw: {}
      )
    end

    it "returns error message for invalid fields" do
      expect(result.error_for(:name)).to eq("Name is required")
    end

    it "returns nil for valid fields" do
      expect(result.error_for(:email)).to be_nil
    end
  end

  describe "#value_for" do
    subject(:result) do
      described_class.new(
        visibility: {},
        validation: {},
        computed: { total: 100, tax: 8 },
        raw: {}
      )
    end

    it "returns computed values" do
      expect(result.value_for(:total)).to eq(100)
      expect(result.value_for("tax")).to eq(8)
    end

    it "returns nil for missing values" do
      expect(result.value_for(:missing)).to be_nil
    end
  end

  describe "#valid?" do
    it "returns true when no validation errors" do
      result = described_class.new(
        visibility: {},
        validation: {},
        computed: {},
        raw: {}
      )

      expect(result.valid?).to be true
    end

    it "returns true when all validation values are nil" do
      result = described_class.new(
        visibility: {},
        validation: { name: nil, email: nil },
        computed: {},
        raw: {}
      )

      expect(result.valid?).to be true
    end

    it "returns false when there are validation errors" do
      result = described_class.new(
        visibility: {},
        validation: { name: "Required" },
        computed: {},
        raw: {}
      )

      expect(result.valid?).to be false
    end
  end

  describe "#errors" do
    it "returns only non-nil validation entries" do
      result = described_class.new(
        visibility: {},
        validation: { name: "Required", email: nil, phone: "Invalid" },
        computed: {},
        raw: {}
      )

      expect(result.errors).to eq({ "name" => "Required", "phone" => "Invalid" })
    end
  end

  describe "#hidden_fields" do
    it "returns fields marked as not visible" do
      result = described_class.new(
        visibility: { a: true, b: false, c: false },
        validation: {},
        computed: {},
        raw: {}
      )

      expect(result.hidden_fields).to contain_exactly("b", "c")
    end
  end

  describe "#visible_fields" do
    it "returns fields marked as visible" do
      result = described_class.new(
        visibility: { a: true, b: false, c: true },
        validation: {},
        computed: {},
        raw: {}
      )

      expect(result.visible_fields).to contain_exactly("a", "c")
    end
  end

  describe "#merge" do
    let(:r1) do
      described_class.new(
        visibility: { a: true },
        validation: { x: "error1" },
        computed: { n: 1 },
        raw: { visibility: { a: true } }
      )
    end

    let(:r2) do
      described_class.new(
        visibility: { b: false },
        validation: { x: "error2", y: "new" },
        computed: { n: 2, m: 3 },
        raw: { visibility: { b: false } }
      )
    end

    it "combines visibility from both results" do
      merged = r1.merge(r2)

      expect(merged.visible?(:a)).to be true
      expect(merged.visible?(:b)).to be false
    end

    it "later result wins for conflicts" do
      merged = r1.merge(r2)

      expect(merged.error_for(:x)).to eq("error2")
      expect(merged.value_for(:n)).to eq(2)
    end

    it "includes all values" do
      merged = r1.merge(r2)

      expect(merged.error_for(:y)).to eq("new")
      expect(merged.value_for(:m)).to eq(3)
    end
  end

  describe "#to_h" do
    it "returns hash representation" do
      result = described_class.new(
        visibility: { a: true },
        validation: { b: "error" },
        computed: { c: 42 },
        raw: {}
      )

      expect(result.to_h).to eq({
        visibility: { "a" => true },
        validation: { "b" => "error" },
        computed: { "c" => 42 }
      })
    end
  end

  describe "#to_json" do
    it "returns JSON string" do
      result = described_class.new(
        visibility: { a: true },
        validation: {},
        computed: {},
        raw: {}
      )

      json = result.to_json
      parsed = JSON.parse(json)

      expect(parsed["visibility"]["a"]).to eq(true)
    end
  end

  describe "#[]" do
    it "accesses raw data by key" do
      result = described_class.new(
        visibility: {},
        validation: {},
        computed: {},
        raw: { custom: "value", other: 123 }
      )

      expect(result[:custom]).to eq("value")
      expect(result["other"]).to eq(123)
    end

    it "returns nil for non-hash raw data" do
      result = described_class.new(
        visibility: {},
        validation: {},
        computed: {},
        raw: "not a hash"
      )

      expect(result[:anything]).to be_nil
    end
  end
end
