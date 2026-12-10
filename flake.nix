{
  description = "Dynamic Island: Hyprland-Rice mit eigener Quickshell-Oberflaeche";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      # CLI + Rust-Helfer
      packages.x86_64-linux.default = pkgs.callPackage ./nix/package.nix { };

      # alles, was ./install.sh unter Arch per --install-deps holt, samt Diensten
      nixosModules.default = import ./nix/module.nix self;

      # VM: frisches System, Rebuild, fertig
      checks.x86_64-linux.default = pkgs.callPackage ./nix/test.nix { inherit self; };
    };
}
