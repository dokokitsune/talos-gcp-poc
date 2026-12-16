{
  description = "OpenTofu development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems =
        function:
        nixpkgs.lib.genAttrs supportedSystems (
          system: function nixpkgs.legacyPackages.${system}
        );
    in
    {
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = with pkgs; [
            just
            opentofu
            tofu-ls
            tflint
            terraform-docs
            google-cloud-sdk
            talosctl
            fluxcd
            kubectl
            kubernetes-helm
            cilium-cli
            sops
            age
          ];

          shellHook = ''
            if [ -f .env ]; then
              set -a
              source .env
              set +a
            fi
            if [ -n "''${PROJECT_ID:-}" ]; then
              export CLOUDSDK_CORE_PROJECT="''${CLOUDSDK_CORE_PROJECT:-$PROJECT_ID}"
              export TF_VAR_project_id="''${TF_VAR_project_id:-$PROJECT_ID}"
              export TF_VAR_region="''${TF_VAR_region:-''${REGION:-us-central1}}"
            fi
          '';
        };
      });
    };
}
