{
  # Useful tool to find specific nix revisions if you need old packages:
  # https://lazamar.co.uk/nix-versions/
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = (import nixpkgs {
          inherit system;
          config = {
            permittedInsecurePackages = [
            ];
          };
        });

      in {
        devShells.default = with pkgs;
          mkShell {
            buildInputs = [
              pkgs.ruby_3_4
              pkgs.curl         # For downloading Janet source
            ];

            # Use wasi-sdk installed at ~/wasi-sdk-31.0-x86_64-linux
            WASI_SDK_PATH = builtins.getEnv "HOME" + "/wasi-sdk-31.0-x86_64-linux";

            shellHook = ''
              export WASI_SDK_PATH="$HOME/wasi-sdk-31.0-x86_64-linux"
              echo "Janet WASM development environment"
              echo "Build: cd janet_sandbox/wasm && ./build.sh"
              echo ""
              echo "WASI SDK: $WASI_SDK_PATH"
            '';
          };
      });
}
