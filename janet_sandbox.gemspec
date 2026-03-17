# frozen_string_literal: true

require_relative "lib/janet_sandbox/version"

Gem::Specification.new do |spec|
  spec.name          = "janet_sandbox"
  spec.version       = JanetSandbox::VERSION
  spec.authors       = ["Michael Harris"]
  spec.email         = ["osiris2918@gmail.com"]
  spec.summary       = "Sandboxed Janet scripting for Ruby applications"
  spec.description   = <<~DESC
    Embed the Janet programming language in Ruby apps via WebAssembly.
    Safely execute user-authored scripts with configurable
    resource limits, and pluggable DSL modules. Ideal for business logic,
    dynamic rules, and user-extensible workflows.
  DESC
  spec.homepage      = "https://github.com/mlh758/janet_sandbox"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 3.1.0"

  spec.metadata["homepage_uri"]    = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"]   = "#{spec.homepage}/blob/main/CHANGELOG.md"

  spec.files = Dir[
    "lib/**/*.rb",
    "wasm/*.wasm",
    "examples/**/*",
    "README.md",
    "LICENSE.txt",
    "CHANGELOG.md"
  ]

  spec.require_paths = ["lib"]

  spec.add_dependency "wasmtime", ">= 28.0", "< 43.0"

  spec.add_development_dependency "rspec", "~> 3.12"
  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rubocop", "~> 1.50"
end
