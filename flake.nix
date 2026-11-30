{
  description = "Development shell for pg_net";

  inputs = {
    # 2025-11-13
    nixpkgs.url = "github:NixOS/nixpkgs/91c9a64ce2a84e648d0cf9671274bb9c2fb9ba60";
    # 2026-11-29, only for a rustc new enough to build postgres-language-server head
    nixpkgs-rust.url = "github:NixOS/nixpkgs/e713fda5ec9fad59317d86214b1ee646a11896ea";
    xpg = {
      url = "github:supabase/xpg/v2.7.1";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-rust,
      xpg,
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f system);
    in
    {
      devShells = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          rustPkgs = import nixpkgs-rust { inherit system; };
          xpgPkgs = xpg.packages.${system};
        in
        {
          default = import ./shell.nix {
            inherit pkgs rustPkgs xpgPkgs;
          };
        }
      );
    };
}
