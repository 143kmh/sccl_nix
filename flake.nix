{
  description = "sacculos NixOS configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05"; # stable packages frfr

    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable"; # fresh packages, might break tho

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix.url = "github:danth/stylix/release-26.05";
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    forgesync.url = "github:lukaswrz/forgesync";
    forgesync.inputs.nixpkgs.follows = "nixpkgs";
  };

outputs = { self, nixpkgs, nixpkgs-unstable, disko, home-manager, stylix, chaotic, forgesync, ... }@inputs:
let
  system = "x86_64-linux";

  pkgs = import nixpkgs {
    inherit system;
  };

  pkgs-unstable = import nixpkgs-unstable {
    inherit system;
  };

  # host builder go brrr
  mkHost = hostName: nixpkgs.lib.nixosSystem {
    inherit system;

    specialArgs = {
      inherit inputs pkgs-unstable;
      scclKbLayout = if hostName == "aero15laptop"
        then "colemak_dh,rulemak"
        else "us,rulemak_vial";
      scclKbOptions = if hostName == "aero15laptop"
        then "caps:backspace,grp:win_space_toggle,lv3:ralt_alt"
        else "caps:backspace,grp:win_space_toggle,lv3:ralt_alt";
      scclKbVariant = if hostName == "aero15laptop" then "colemak" else "vial";
      scclKbExtraRules = "";
    };

    modules = [
      ./nixos/modules/core.nix
      ./hosts/${hostName}/configuration.nix
      (if builtins.pathExists ./hosts/${hostName}/disko.nix
       then ./hosts/${hostName}/disko.nix
       else {})
      disko.nixosModules.disko
    ];
  };

  # validate
  isValidHost = name: type:
    type == "directory" &&
    builtins.pathExists (./hosts + "/${name}/configuration.nix");

  # auto-discover hosts from the hosts/ directory
  hostEntries = builtins.readDir ./hosts;
  validHosts = builtins.filter
    (name: isValidHost name hostEntries.${name})
    (builtins.attrNames hostEntries);

  # convert list of host names to attribute set
  hostsAttrSet = builtins.listToAttrs (
    map (name: {
      name = name;
      value = mkHost name;
    }) validHosts
  );
  # auto-discover shells from shells/ directory
  shellEntries = builtins.readDir ./shells;
  validShells = builtins.filter
    (name: shellEntries.${name} == "regular" && builtins.match ".*\\.nix" name != null)
    (builtins.attrNames shellEntries);

  shellAttrSet = builtins.listToAttrs (
    map (name: {
      name = builtins.elemAt (builtins.match "(.*)\\.nix" name) 0;
      value = import (./shells + "/${name}") { inherit pkgs; };
    }) validShells
  );
in {
  nixosConfigurations = hostsAttrSet;

  packages.${system} = {
    prompp = pkgs.callPackage ./nixos/modules/server/monitoring/prompp.nix {};
    monitoring-dashboards = pkgs.callPackage ./nixos/modules/server/monitoring/dashboards {
      security = true;
      hardware = true;
    };
  };

  checks.${system} = import ./nixos/modules/server/monitoring/checks.nix {
    inherit pkgs;
    prompp = self.packages.${system}.prompp;
  };

  devShells.${system} = shellAttrSet;
};
}
