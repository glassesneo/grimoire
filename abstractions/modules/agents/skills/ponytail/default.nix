{
  delib,
  inputs,
  ...
}: let
  source = inputs.ponytail;
in
  delib.module {
    name = "skills.ponytail";
    meta.description = "Deploy the Ponytail skill.";

    options.enable = delib.boolOption false;

    hjem.ifEnabled.skills.ponytail = source + "/skills/ponytail";
  }
