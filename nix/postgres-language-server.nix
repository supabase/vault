{
  lib,
  postgres-language-server,
  fetchgit,
  rustPlatform,
}:

# nixpkgs ships a tagged release; build the current development head instead.
postgres-language-server.overrideAttrs (
  finalAttrs: _old: {
    version = "0.28.2-devel";

    src = fetchgit {
      url = "https://github.com/supabase-community/postgres-language-server";
      rev = "6061511d1c60cc3af70bb110e0e3fe0aa62a1887";
      hash = "sha256-EKj4Fdkoco/Tozxu33BkQxCRagQVBfQnKhV4oE4MyGQ=";
      fetchSubmodules = true;
    };

    cargoDeps = rustPlatform.fetchCargoVendor {
      inherit (finalAttrs) src;
      hash = "sha256-3XPZqqBP2SwXdYf8QtunvkINUB3bJMml5o3FpGazB1U=";
    };
  }
)
