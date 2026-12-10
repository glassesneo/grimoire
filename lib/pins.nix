{lib}: {
  pinsToml,
  moduleNames,
}: let
  rawInputs = pinsToml.inputs or {};

  isPinGroup = entry:
    builtins.isAttrs entry
    && !(entry ? url)
    && !(entry ? follows)
    && lib.all builtins.isAttrs (builtins.attrValues entry)
    && lib.any (pin: pin ? url) (builtins.attrValues entry);

  entries = lib.concatLists (lib.mapAttrsToList (key: entry:
    if isPinGroup entry
    then
      lib.mapAttrsToList (name: pin: {
        inherit name pin;
        owner = pin.group or key;
      })
      entry
    else [
      {
        name = key;
        pin = entry;
        owner = entry.group or key;
      }
    ])
  rawInputs);

  declared = lib.filter (entry: !(builtins.isString (entry.pin.follows or null))) entries;

  invalidOwners =
    lib.filter (entry: entry.owner != "core" && !(lib.elem entry.owner moduleNames)) declared;
in
  if invalidOwners != []
  then let
    bad = builtins.head invalidOwners;
  in
    throw "pins.toml: pin '${bad.name}' belongs to '${bad.owner}', which is neither 'core' nor a declared module"
  else true
