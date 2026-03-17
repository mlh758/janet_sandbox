# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Code Inspector DSL", :wasm do
  let(:wasm_available?) do
    File.exist?(JanetSandbox.configuration.wasm_path)
  end

  before do
    skip "janet.wasm not available" unless wasm_available?

    JanetSandbox.configure do |config|
      config.register_dsl(:code_inspector, JanetSandbox::BuiltinDsls::CODE_INSPECTOR)
    end
  end

  let(:engine) { JanetSandbox::Engine.new }

  def evaluate(source)
    engine.evaluate(source: source, context: {}, dsls: [:code_inspector])
  end

  describe "parse-to-tree" do
    it "parses a simple function call" do
      result = evaluate('(parse-to-tree "(+ 1 2)")')

      expect(result.raw).to eq({
        type: "call",
        op: "+",
        args: [
          { type: "number", value: 1 },
          { type: "number", value: 2 }
        ]
      })
    end

    it "parses an if expression" do
      result = evaluate('(parse-to-tree "(if (> x 3) (foo) (bar))")')

      expect(result[:type]).to eq("call")
      expect(result[:op]).to eq("if")
      expect(result[:args].length).to eq(3)

      # Condition: (> x 3)
      condition = result[:args][0]
      expect(condition[:type]).to eq("call")
      expect(condition[:op]).to eq(">")
      expect(condition[:args]).to eq([
        { type: "symbol", name: "x" },
        { type: "number", value: 3 }
      ])

      # Then branch: (foo)
      then_branch = result[:args][1]
      expect(then_branch[:type]).to eq("call")
      expect(then_branch[:op]).to eq("foo")
      expect(then_branch[:args]).to eq([])

      # Else branch: (bar)
      else_branch = result[:args][2]
      expect(else_branch[:type]).to eq("call")
      expect(else_branch[:op]).to eq("bar")
      expect(else_branch[:args]).to eq([])
    end

    it "parses nested expressions" do
      result = evaluate('(parse-to-tree "(defn add [a b] (+ a b))")')

      expect(result[:type]).to eq("call")
      expect(result[:op]).to eq("defn")
      expect(result[:args][0]).to eq({ type: "symbol", name: "add" })

      # Parameters [a b] - bracket tuple becomes array type
      params = result[:args][1]
      expect(params[:type]).to eq("array")
      expect(params[:items]).to eq([
        { type: "symbol", name: "a" },
        { type: "symbol", name: "b" }
      ])
    end

    it "parses string literals" do
      result = evaluate('(parse-to-tree "\"hello world\"")')

      expect(result.raw).to eq({ type: "string", value: "hello world" })
    end

    it "parses keywords" do
      result = evaluate('(parse-to-tree ":my-keyword")')

      # Note: Janet's (string :keyword) returns "keyword" without the colon
      expect(result.raw).to eq({ type: "keyword", name: "my-keyword" })
    end

    it "parses boolean values" do
      result = evaluate('(parse-to-tree "true")')
      expect(result.raw).to eq({ type: "boolean", value: true })

      result = evaluate('(parse-to-tree "false")')
      expect(result.raw).to eq({ type: "boolean", value: false })
    end

    it "parses nil" do
      result = evaluate('(parse-to-tree "nil")')

      expect(result.raw).to eq({ type: "nil" })
    end

    it "parses struct literals" do
      result = evaluate('(parse-to-tree "{:a 1 :b 2}")')

      expect(result[:type]).to eq("struct")
      expect(result[:pairs]).to be_an(Array)
      expect(result[:pairs].length).to eq(2)

      # Note: struct key order may vary, so check for presence
      # Janet's (string :keyword) returns "keyword" without the colon
      keys = result[:pairs].map { |p| p[:key][:name] }
      expect(keys).to contain_exactly("a", "b")
    end
  end

  describe "parse-all-to-tree" do
    it "parses multiple expressions" do
      result = evaluate('(parse-all-to-tree "(def x 1) (def y 2) (+ x y)")')

      expect(result.raw).to be_an(Array)
      expect(result.raw.length).to eq(3)

      expect(result.raw[0][:op]).to eq("def")
      expect(result.raw[1][:op]).to eq("def")
      expect(result.raw[2][:op]).to eq("+")
    end
  end

  describe "extract-symbols" do
    it "extracts all unique symbols from an expression" do
      result = evaluate('(extract-symbols (parse "(if (> x y) (foo x) (bar y))"))')

      expect(result.raw).to be_an(Array)
      expect(result.raw).to contain_exactly("if", ">", "x", "y", "foo", "bar")
    end

    it "returns each symbol only once" do
      result = evaluate('(extract-symbols (parse "(+ x x x)"))')

      expect(result.raw).to contain_exactly("+", "x")
    end
  end

  describe "extract-calls" do
    it "extracts all function/macro call names" do
      result = evaluate('(extract-calls (parse "(if (> x 3) (foo) (bar))"))')

      expect(result.raw).to be_an(Array)
      expect(result.raw).to contain_exactly("if", ">", "foo", "bar")
    end

    it "handles nested calls" do
      result = evaluate('(extract-calls (parse "(map (fn [x] (inc x)) items)"))')

      expect(result.raw).to contain_exactly("map", "fn", "inc")
    end
  end

  describe "validate-syntax" do
    it "returns valid true for valid code" do
      result = evaluate('(validate-syntax "(+ 1 2)")')

      expect(result.raw).to eq({ valid: true })
    end

    it "returns valid false with error for invalid code" do
      result = evaluate('(validate-syntax "(+ 1 2")')

      expect(result[:valid]).to eq(false)
      expect(result[:error]).to be_a(String)
      expect(result[:error]).not_to be_empty
    end

    it "validates complex valid expressions" do
      code = <<~'JANET'.gsub("\n", " ")
        (defn calculate [x y]
          (if (> x 0)
            (* x y)
            (- y x)))
      JANET

      result = evaluate("(validate-syntax #{code.inspect})")

      expect(result[:valid]).to eq(true)
    end
  end

  describe "to-tree" do
    it "can be used directly with already parsed values" do
      result = evaluate('(to-tree (quote (+ 1 2)))')

      expect(result.raw).to eq({
        type: "call",
        op: "+",
        args: [
          { type: "number", value: 1 },
          { type: "number", value: 2 }
        ]
      })
    end
  end

  describe "tree-to-source" do
    it "converts a simple call back to source" do
      result = evaluate('(tree-to-source {:type "call" :op "+" :args [{:type "number" :value 1} {:type "number" :value 2}]})')

      expect(result.raw).to eq("(+ 1 2)")
    end

    it "converts nested calls back to source" do
      result = evaluate('(tree-to-source (parse-to-tree "(if (> x 3) (foo) (bar))"))')

      expect(result.raw).to eq("(if (> x 3) (foo) (bar))")
    end

    it "converts arrays back to source" do
      result = evaluate('(tree-to-source {:type "array" :items [{:type "symbol" :name "a"} {:type "symbol" :name "b"}]})')

      expect(result.raw).to eq("[a b]")
    end

    it "converts empty arrays" do
      result = evaluate('(tree-to-source {:type "array" :items []})')

      expect(result.raw).to eq("[]")
    end

    it "converts structs back to source" do
      result = evaluate('(tree-to-source {:type "struct" :pairs [{:key {:type "keyword" :name "a"} :value {:type "number" :value 1}}]})')

      expect(result.raw).to eq("{:a 1}")
    end

    it "converts tables back to source" do
      result = evaluate('(tree-to-source {:type "table" :pairs [{:key {:type "keyword" :name "x"} :value {:type "number" :value 42}}]})')

      expect(result.raw).to eq("@{:x 42}")
    end

    it "converts symbols" do
      result = evaluate('(tree-to-source {:type "symbol" :name "my-var"})')

      expect(result.raw).to eq("my-var")
    end

    it "converts keywords" do
      result = evaluate('(tree-to-source {:type "keyword" :name "my-key"})')

      expect(result.raw).to eq(":my-key")
    end

    it "converts numbers" do
      result = evaluate('(tree-to-source {:type "number" :value 42})')
      expect(result.raw).to eq("42")

      result = evaluate('(tree-to-source {:type "number" :value 3.14})')
      expect(result.raw).to eq("3.14")
    end

    it "converts strings with proper escaping" do
      result = evaluate('(tree-to-source {:type "string" :value "hello"})')
      expect(result.raw).to eq('"hello"')

      result = evaluate('(tree-to-source {:type "string" :value "say \\"hi\\""})')
      expect(result.raw).to eq('"say \\"hi\\""')
    end

    it "converts booleans" do
      result = evaluate('(tree-to-source {:type "boolean" :value true})')
      expect(result.raw).to eq("true")

      result = evaluate('(tree-to-source {:type "boolean" :value false})')
      expect(result.raw).to eq("false")
    end

    it "converts nil" do
      result = evaluate('(tree-to-source {:type "nil"})')

      expect(result.raw).to eq("nil")
    end

    it "round-trips complex expressions" do
      original = "(defn greet [name] (string \"Hello, \" name \"!\"))"
      result = evaluate("(tree-to-source (parse-to-tree #{original.inspect}))")

      expect(result.raw).to eq(original)
    end

    it "converts empty calls" do
      result = evaluate('(tree-to-source {:type "call" :op "noop" :args []})')

      expect(result.raw).to eq("(noop)")
    end
  end

  describe "JanetSandbox::BuiltinDsls::CODE_INSPECTOR" do
    it "is a non-empty frozen string" do
      expect(JanetSandbox::BuiltinDsls::CODE_INSPECTOR).to be_a(String)
      expect(JanetSandbox::BuiltinDsls::CODE_INSPECTOR).not_to be_empty
      expect(JanetSandbox::BuiltinDsls::CODE_INSPECTOR).to be_frozen
    end

    it "contains the expected function definitions" do
      source = JanetSandbox::BuiltinDsls::CODE_INSPECTOR

      expect(source).to include("defn to-tree")
      expect(source).to include("defn tree-to-source")
      expect(source).to include("defn parse-to-tree")
      expect(source).to include("defn parse-all-to-tree")
      expect(source).to include("defn extract-symbols")
      expect(source).to include("defn extract-calls")
      expect(source).to include("defn validate-syntax")
    end
  end
end
