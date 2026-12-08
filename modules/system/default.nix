{ lib, ... }:

let
  allFiles = lib.filesystem.listFilesRecursive ./.;

  nixFiles = builtins.filter
  (file:
    lib.hasSuffix ".nix" (toString file)
    && file != ./default.nix
  ) allFiles;
in

{
  imports = nixFiles;
}
