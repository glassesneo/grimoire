{
  crystal,
  installShellFiles,
  lib,
  libevent,
  openssl,
  zlib,
}:
crystal.buildCrystalPackage {
  pname = "iniad";
  version = "1";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.difference ./. ./package.nix;
  };
  format = "crystal";
  crystalBinaries.iniad.src = "main.cr";
  nativeBuildInputs = [installShellFiles];
  buildInputs = [libevent openssl zlib];
  postInstall = ''
    installShellCompletion --zsh completions/_iniad
  '';
  doCheck = true;
  doInstallCheck = true;
  meta.mainProgram = "iniad";
}
