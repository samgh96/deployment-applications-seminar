{
  description = "Leaderboard: tooling to deploy to Azure (azure-cli, terraform, kubectl)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f (import nixpkgs {
        inherit system;
        # Terraform is BSL-licensed, which nixpkgs treats as unfree.
        config.allowUnfreePredicate = pkg: nixpkgs.lib.getName pkg == "terraform";
      }));
    in
    {
      # `nix develop`: everything scripts/deploy_azure.sh needs.
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [
            pkgs.azure-cli
            pkgs.terraform
            pkgs.kubectl
          ];
        };
      });
    };
}
