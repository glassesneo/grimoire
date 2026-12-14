{
  delib,
  lib,
  ...
}:
delib.role ({myconfig, ...}: {
  name = "launcher";
  seatedOnly = true;
  enable = delib.boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
  tests.fixture = ["host"];
  meta.description = "Seat the one application launcher a graphical host runs.";
})
