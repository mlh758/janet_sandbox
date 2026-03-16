# frozen_string_literal: true

module JanetSandbox
  module Rails
    class Railtie < ::Rails::Railtie
      initializer "janet_sandbox.configure" do |app|
        # Allow config via Rails credentials or environment
        JanetSandbox.configure do |config|
          if app.credentials.respond_to?(:janet_sandbox)
            creds = app.credentials.janet_sandbox
            config.fuel_limit   = creds[:fuel_limit]   if creds[:fuel_limit]
            config.memory_limit = creds[:memory_limit] if creds[:memory_limit]
          end

          # Override WASM path if vendored in the Rails app
          vendor_path = ::Rails.root.join("vendor", "wasm", "janet.wasm")
          config.wasm_path = vendor_path.to_s if File.exist?(vendor_path)
        end
      end

      # Provide a rake task to build/update the WASM binary
      rake_tasks do
        namespace :janet_sandbox do
          desc "Build janet.wasm from source (requires emscripten)"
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
