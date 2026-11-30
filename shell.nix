let
  flakeLock = builtins.fromJSON (builtins.readFile ./flake.lock);
  nixpkgsLock = flakeLock.nodes.nixpkgs.locked;
  rustLock = flakeLock.nodes.nixpkgs-rust.locked;
  xpgLock = flakeLock.nodes.xpg.locked;
in
{
  pkgs ? import (builtins.fetchTarball {
    name = nixpkgsLock.rev;
    url = "https://github.com/${nixpkgsLock.owner}/${nixpkgsLock.repo}/archive/${nixpkgsLock.rev}.tar.gz";
    sha256 = nixpkgsLock.narHash;
  }) { },
  rustPkgs ? import (builtins.fetchTarball {
    name = rustLock.rev;
    url = "https://github.com/${rustLock.owner}/${rustLock.repo}/archive/${rustLock.rev}.tar.gz";
    sha256 = rustLock.narHash;
  }) { },
  xpgPkgs ? import (
    pkgs.fetchFromGitHub {
      inherit (xpgLock) owner repo rev;
      sha256 = xpgLock.narHash;
    }
  ),
  pgVersion ? null,
  cassert ? true,
}:
let
  plpgsqlcheck14 = pkgs.callPackage ./nix/plpgsql-check.nix {
    postgresql = xpgPkgs.postgresql_14;
  };
  plpgsqlcheck15 = pkgs.callPackage ./nix/plpgsql-check.nix {
    postgresql = xpgPkgs.postgresql_15;
  };
  plpgsqlcheck16 = pkgs.callPackage ./nix/plpgsql-check.nix {
    postgresql = xpgPkgs.postgresql_16;
  };
  plpgsqlcheck17 = pkgs.callPackage ./nix/plpgsql-check.nix {
    postgresql = xpgPkgs.postgresql_17;
  };
  plpgsqlcheck18 = pkgs.callPackage ./nix/plpgsql-check.nix {
    postgresql = xpgPkgs.postgresql_18;
  };
  plpgsqlcheck19 = pkgs.callPackage ./nix/plpgsql-check.nix {
    postgresql = xpgPkgs.postgresql_19;
  };

  postgres-language-server = rustPkgs.callPackage ./nix/postgres-language-server.nix { };

  style = pkgs.writeShellScriptBin "vault-style" ''
    ${pkgs.clang-tools}/bin/clang-format -i src/*
    ${pkgs.findutils}/bin/find . -name '*.nix' -exec ${pkgs.nixfmt}/bin/nixfmt {} \+
  '';
  styleCheck = pkgs.writeShellScriptBin "vault-style-check" ''
    ${pkgs.clang-tools}/bin/clang-format -i src/*
    ${pkgs.git}/bin/git diff-index --exit-code HEAD -- '*.c'
    ${pkgs.findutils}/bin/find . -name '*.nix' -exec ${pkgs.nixfmt}/bin/nixfmt --check {} \+

    ignore_regex='supabase_vault--0.2.8--0.3.0.sql\|supabase_vault--0.3.0--0.3.1.sql\|supabase_vault--0.3.0.sql\|supabase_vault--0.3.1--0.3.2.sql'
    files_to_check=`${pkgs.findutils}/bin/find ./sql -type f | ${pkgs.gnugrep}/bin/grep -v $ignore_regex`
    ${postgres-language-server}/bin/postgres-language-server check $files_to_check
  '';
in
pkgs.mkShell {
  buildInputs = [
    (xpgPkgs.xpg.withExtensions {
      extensions = {
        "14" = [
          plpgsqlcheck14
        ];
        "15" = [
          plpgsqlcheck15
        ];
        "16" = [
          plpgsqlcheck16
        ];
        "17" = [
          plpgsqlcheck17
        ];
        "18" = [
          plpgsqlcheck18
        ];
        "19" = [
          plpgsqlcheck19
        ];
      };
    })
    pkgs.libsodium
    pkgs.python313Packages.pglast
    postgres-language-server
    style
    styleCheck
  ];
}
