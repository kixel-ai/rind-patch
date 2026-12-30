{
  description = "rind-patch: thin crates.io shims for rind";

  nixConfig = {
    extra-substituters = [ "https://nix.kixel.quest" ];
    extra-trusted-public-keys = [ "nix.kixel.quest-2:VxG5pPqlpBKsAoH+pudaBvTehL5DRBbkMtblKZnK8qY=" ];
  };

  inputs = {
    nixpkgs.follows = "quest/nixpkgs";
    quest.url = "github:kixel-ai/quest";
  };

  outputs =
    {
      self,
      nixpkgs,
      quest,
    }:
    quest.lib.mkFlake {
      inherit self nixpkgs;
      rust = {
        extensions = [ ];
        tools = false;
      };
      # mkFlake already provides jq, just, shellcheck and actionlint.
      perSystem = { system, ... }: { shell.packages = [ quest.packages.${system}.default ]; };
    };
}
