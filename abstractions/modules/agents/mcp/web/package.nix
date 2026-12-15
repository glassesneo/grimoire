{
  buildGoModule,
  lib,
}:
buildGoModule {
  pname = "web-retrieval";
  version = "1";
  src = lib.fileset.toSource {
    root = ./src;
    fileset = lib.fileset.fileFilter (file: file.hasExt "go" || file.name == "go.mod") ./src;
  };
  vendorHash = null;
  doCheck = true;
  preCheck = ''
    go vet ./...
  '';
  meta.mainProgram = "web-retrieval";
}
