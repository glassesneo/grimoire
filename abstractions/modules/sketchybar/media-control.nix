{
  apple-sdk_15,
  cmake,
  lib,
  llvmPackages,
  mediaremoteAdapter,
  perl,
  source,
  stdenv,
  version,
}:
stdenv.mkDerivation {
  pname = "media-control";
  inherit version;

  src = source;

  postUnpack = ''
    rmdir "$sourceRoot/mediaremote-adapter"
    cp -r ${mediaremoteAdapter} "$sourceRoot/mediaremote-adapter"
    chmod -R u+w "$sourceRoot/mediaremote-adapter"
  '';

  nativeBuildInputs = [
    cmake
    llvmPackages.lld
    perl
  ];

  buildInputs = [
    apple-sdk_15
  ];

  postPatch = ''
    substituteInPlace mediaremote-adapter/CMakeLists.txt \
      --replace-fail 'set(CMAKE_OSX_ARCHITECTURES "x86_64;arm64")' \
                     'set(CMAKE_OSX_ARCHITECTURES "${stdenv.hostPlatform.darwinArch}")'
    substituteInPlace mediaremote-adapter/CMakeLists.txt \
      --replace-fail 'codesign --force --deep --sign -' \
                     'true #'
  '';

  cmakeFlags = [
    "-DCMAKE_INSTALL_PREFIX=${placeholder "out"}"
  ];

  # Work around nixpkgs#536365 until the ld64 hardening fix reaches nixpkgs.
  env.NIX_CFLAGS_LINK = "-fuse-ld=lld";

  meta = {
    description = "Control and observe media playback from the command line";
    homepage = "https://github.com/ungive/media-control";
    mainProgram = "media-control";
    platforms = lib.platforms.darwin;
  };
}
