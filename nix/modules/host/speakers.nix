{
  _class,
  myUtils,
  lib,
  pkgs,
  primaryUser,
  pins,
  ...
}:
let
  inherit (pkgs)
    replaceVars
    linkFarm
    runCommand
    writeShellApplication
    ;
  inherit (lib) getExe pipe;

  speakersRoot = myUtils.programConfigRoot + /speakers;

  speakerctl = getExe (writeShellApplication rec {
    name = "speakerctl";
    meta.mainProgram = name;
    runtimeInputs = with pkgs; [
      bash
      python3Packages.python-kasa
      coreutils
    ];
    text = ''
      # shellcheck disable=2016
      timeout "''${2:-2}s" bash -c '
        until kasa --alias plug "$1"; do
          true
        done
      ' -- "$1"
    '';
  });
in
{
  "" =
    let
      speakersLinuxRoot = speakersRoot + /linux;
    in
    {
      systemd = {
        packages = [
          (linkFarm "speaker-units" {
            "lib/systemd/system/start-wake-target.service" = speakersLinuxRoot + /start-wake-target.service;
            "lib/systemd/system/wake.target" = speakersLinuxRoot + /wake.target;
            "lib/systemd/system/speakers.service" = replaceVars (speakersLinuxRoot + /speakers.service) {
              inherit speakerctl;
            };
          })
        ];

        services = {
          # SYNC: start-wake-target-wanted-by
          start-wake-target.wantedBy = [ "sleep.target" ];
          # SYNC: speakers-wanted-by
          speakers.wantedBy = [
            "multi-user.target"
            "wake.target"
          ];
        };
      };

      environment.etc."NetworkManager/dispatcher.d/pre-down.d/turn-off-speakers".source =
        pipe (speakersLinuxRoot + /turn-off-speakers.nu)
          [
            (
              script:
              let
                name = "turn-off-speakers";
              in
              runCommand name
                {
                  buildInputs = [ pkgs.nushell ];
                  meta.mainProgram = name;
                }
                ''
                  mkdir --parents $out/bin
                  cp ${script} $out/bin/${name}
                  chmod +x $out/bin/${name}
                  patchShebangs $out/bin/${name}
                ''
            )
            getExe
          ];
    };

  darwin = {
    homebrew.casks = [ "hammerspoon" ];

    home-manager.users.${primaryUser}.home.file = {
      ".hammerspoon/init.lua".source = replaceVars (speakersRoot + /mac-os/init.lua) {
        inherit speakerctl;
      };
      ".hammerspoon/Spoons/EmmyLua.spoon/init.lua" = pins.emmylua;
    };
  };
}
.${toString _class}
