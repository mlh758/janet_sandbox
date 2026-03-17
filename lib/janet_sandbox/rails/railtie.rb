# frozen_string_literal: true

module JanetSandbox
  module Rails
    class Railtie < ::Rails::Railtie
      initializer "janet_sandbox.configure" do |app|
        JanetSandbox.configure do |config|
          # Allow config via Rails application configuration
          # config.janet_sandbox.fuel_limit = 100_000_000
          # config.janet_sandbox.memory_limit = 4 * 1024 * 1024
          if app.config.respond_to?(:janet_sandbox)
            app_config = app.config.janet_sandbox
            config.fuel_limit   = app_config.fuel_limit   if app_config.respond_to?(:fuel_limit)
            config.memory_limit = app_config.memory_limit if app_config.respond_to?(:memory_limit)
          end

          # Override WASM path if vendored in the Rails app
          vendor_path = ::Rails.root.join("vendor", "wasm", "janet.wasm")
          config.wasm_path = vendor_path.to_s if File.exist?(vendor_path)
        end
      end

      # Provide a rake task to build/update the WASM binary
      rake_tasks do
        namespace :janet_sandbox do
          desc "Build janet.wasm from source (requires wasi-sdk)"
          task :build_wasm do
            build_script = File.expand_path(
              "../../../wasm/build.sh", __dir__
            )
            system("bash", build_script) || abort("WASM build failed")
          end
        end
      end
    end
  end
end
