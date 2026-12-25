{
  lib,
  pkgs,
  ...
}:

{
  system.build.proot.package =
    if
      builtins.exec [
        "id"
        "-u"
      ] != 2147400000
    then
      pkgs.proot-termux
    else if pkgs.stdenv.hostPlatform.isAarch64 then
      pkgs.arm64emu
    else if pkgs.stdenv.hostPlatform.isx86_64 then
      pkgs.tawcroot
    else
      pkgs.proot-termux; # only for testing

  environment = {
    systemPackages = with pkgs; [ helix ];
    sessionVariables.EDITOR = "hx";
  };

  users.users.nix-on-droid.shell = lib.getExe pkgs.bash;

  home-manager = {
    useGlobalPkgs = true;

    users.nix-on-droid =
      { lib, ... }:
      {
        home = {
          enableNixpkgsReleaseCheck = false;
          stateVersion = lib.trivial.release;
        };
        systemd.user.enable = false;
        programs.man = {
          enable = false;
          generateCaches = false;
        };
        manual = {
          html.enable = false;
          json.enable = false;
          manpages.enable = false;
        };
      };
  };
}
