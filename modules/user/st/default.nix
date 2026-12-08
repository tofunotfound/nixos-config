{ config, osConfig, lib, pkgs, ... }:

let
  cfg = config.userSettings.st;
  stPatch = path: "https://" + "st.suckless.org/patches/" + path;
in

{
  options.userSettings.st.enable = lib.mkEnableOption "enable st";

  config = lib.mkIf cfg.enable
  {
    home.packages = with pkgs;
    [
      (st.overrideAttrs (oldAttrs:
      {
        buildInputs = oldAttrs.buildInputs ++ [ harfbuzz ];

        patches = (oldAttrs.patches or []) ++
        [
          (fetchpatch
          {
            url = stPatch "xresources/st-xresources-20260524-688f70a.diff";
            hash = "sha256-sAXugRLc7h8kEGB3FZsCQF1ygt9YQLtAQjh4VtHfQ7o=";
          })
          (fetchpatch
          {
            url = stPatch "clipboard/st-clipboard-0.8.3.diff";
            hash = "sha256-y7N2dem0mGg2wZqtrMYWoAbfgcm/OU6eNXPhZPoYZ88=";
          })
          (fetchpatch
          {
            url = stPatch "anysize/st-anysize-20220718-baa9357.diff";
            hash = "sha256-yx9VSwmPACx3EN3CAdQkxeoJKJxQ6ziC9tpBcoWuWHc=";
          })
        ];
      }))
    ];

    xresources.properties =
    {
      "st.font" = lib.mkForce "${config.stylix.fonts.monospace.name}:pixelsize=${toString osConfig.systemSettings.stylix.fonts.term}:antialias=true:autohint=true";
    };
  };
}

