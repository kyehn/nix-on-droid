{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.system.build = {
    bootstrapBuild = lib.mkOption {
      type = lib.types.bool;
      default = false;
      internal = true;
      description = "Whether this is the build for the bootstrap zip ball.";
    };
    installationDir = lib.mkOption {
      type = lib.types.path;
      default = "/data/data/com.termux.nix/files/usr";
      description = "Base directory for Nix-on-Droid installation.";
    };
    proot = {
      package = lib.mkOption {
        type = lib.types.package;
        default =
          if pkgs.stdenv.targetPlatform.isAarch64 || pkgs.stdenv.targetPlatform.isx86_64 then
            pkgs.janux
          else
            pkgs.proot-termux;
      };
      bind = lib.mkOption {
        type = lib.types.listOf lib.types.attrs;
        default = [ ];
      };
      extraArgs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Arguments passed to the proot executable.";
      };
    };
    etc = lib.mkOption {
      type = lib.types.package;
      internal = true;
      description = "The derivation containing /etc files.";
    };
    setEnvironment = lib.mkOption {
      type = lib.types.path;
      internal = true;
    };
    nixos-rebuild = lib.mkOption {
      type = lib.types.package;
      default = pkgs.nixos-rebuild;
    };
    smfhManifest = lib.mkOption {
      type = lib.types.path;
      internal = true;
    };
    environmentVariables = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      internal = true;
    };
  };

  config = {
    environment =
      let
        session-login = pkgs.session-login.override { inherit config; };
        session-login-inner = pkgs.session-login-inner.override { inherit config; };
      in
      {
        files."bin/${pkgs.session-login.meta.mainProgram}" = {
          source = lib.getExe session-login;
          mode = "0755";
        };
        etc = {
          "${pkgs.session-login.meta.mainProgram}.toml" = {
            source =
              let
                proot_binary_path =
                  (lib.removeSuffix "/" config.system.build.installationDir)
                  + (lib.getExe config.system.build.proot.package);
              in
              (pkgs.formats.toml { }).generate "config.toml" {
                login_inner_binary_path = lib.getExe session-login-inner;
                installation_dir = config.system.build.installationDir;
                pending_artifacts = [ ];
                user = {
                  name = config.users.users.nix-on-droid.name;
                  home = config.users.users.nix-on-droid.home;
                };
                proot = {
                  bind = config.system.build.proot.bind;
                  extra_args = config.system.build.proot.extraArgs;
                  binary_path = proot_binary_path;
                };
              };
            mode = "0644";
          };
        }
        // (lib.optionalAttrs config.system.build.bootstrapBuild {
          "UNINTIALISED" = {
            text = "";
            mode = "0644";
          };
        });
      }
      // (lib.optionalAttrs config.system.build.bootstrapBuild {
        sessionVariables.NIX_CONFIG = "experimental-features = nix-command flakes";
      });
    system.build.proot = {
      bind =
        map
          (
            s:
            let
              parts = lib.splitString ":" (
                if
                  (
                    config.system.build.proot.package.meta.mainProgram == "arm64emu"
                    || config.system.build.proot.package.meta.mainProgram == "tawcroot"
                    || config.system.build.proot.package.meta.mainProgram == "janux"
                  )
                then
                  lib.removeSuffix "!" s
                else
                  s
              );
            in
            {
              host_path = builtins.elemAt parts 0;
              guest_location = lib.concatStringsSep ":" (lib.tail parts);
            }
          )
          (
            lib.optionals (config.system.build.proot.package.meta.mainProgram != "tawcroot") [
              "${config.system.build.installationDir}/nix:/nix"
              "${config.system.build.installationDir}/root:/root"
              "${config.system.build.installationDir}/run:/run"
              "${config.system.build.installationDir}/bin:/bin!"
              "${config.system.build.installationDir}/etc:/etc!"
              "${config.system.build.installationDir}/tmp:/tmp"
              "${config.system.build.installationDir}/usr:/usr"
              "${config.system.build.installationDir}/var:/var"
            ]
            ++ lib.optionals (config.system.build.proot.package.meta.mainProgram == "arm64emu") [
              "${config.system.build.installationDir}/.l2s:/.l2s"
            ]
            ++ lib.optionals (config.system.build.proot.package.meta.mainProgram == "tawcroot") [
              "/data:/data"
              "/dev:/dev"
              "/proc:/proc"
              "/sys:/sys"
              "/system:/system:ro"
            ]
            ++ lib.optionals (config.system.build.proot.package.meta.mainProgram == "proot") [
              "${config.system.build.installationDir}/dev/shm:/dev/shm"
              "/dev/pts:/dev/pts"
              "${config.system.build.installationDir}${pkgs.writeText "fakeProcStat" ''
                btime 0
              ''}:/proc/stat"
              "${config.system.build.installationDir}${pkgs.writeText "fakeProcUptime" ''
                0.00 0.00
              ''}:/proc/uptime"
            ]
            # janux puts its SysV/IPC state under the host side of an exact
            # /run/user/0 bind; without it, it probes the host /dev/shm and
            # /tmp, neither of which exists on Android.
            ++ lib.optionals (config.system.build.proot.package.meta.mainProgram == "janux") [
              "${config.system.build.installationDir}/dev/shm:/dev/shm"
              "/dev/pts:/dev/pts"
              "${config.system.build.installationDir}/run/user/0:/run/user/0"
            ]
          );
      extraArgs =
        if config.system.build.proot.package.meta.mainProgram == "arm64emu" then
          [
            "--share-abstract-sockets"
            "--shared-proc"
            "--link2symlink"
            "--work-dir"
            config.users.users.nix-on-droid.home
          ]
        else if config.system.build.proot.package.meta.mainProgram == "tawcroot" then
          [
            # -s: tawcroot setsids itself, as upstream's production
            # argv does; one session per invocation.
            "-s"
            "-r"
            config.system.build.installationDir
          ]
        else if config.system.build.proot.package.meta.mainProgram == "janux" then
          [ "--no-fake-root" ]
        else
          [
            "--link2symlink"
            "--sysvipc"
            "--ashmem-memfd"
            "--kernel-release=5.4.254"
          ];
    };
  };
}
