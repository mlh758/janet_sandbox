# frozen_string_literal: true

require "bundler/gem_tasks"
require "rspec/core/rake_task"

RSpec::Core::RakeTask.new(:spec)

task default: :spec

namespace :janet_sandbox do
  desc "Build janet.wasm from source (requires emscripten)"
  task :build_wasm do
    build_script = File.expand_path("wasm/build.sh", __dir__)
    unless File.exist?(build_script)
      abort "Build script not found at #{build_script}"
    end
    system("bash", build_script) || abort("WASM build failed")
  end

  desc "Show registered DSLs"
  task :list_dsls do
    require_relative "lib/janet_sandbox"

    puts "Registered DSLs:"
    JanetSandbox.dsl_names.each do |name|
      info = JanetSandbox.configuration.dsl_info(name)
      puts "  - #{name}"
      puts "    #{info[:description]}" if info[:description]
    end

    if JanetSandbox.dsl_names.empty?
      puts "  (none)"
    end
  end
end
