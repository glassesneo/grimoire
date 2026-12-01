{lib}: {
  pinsToml,
  moduleTestInfo,
  checkNames,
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

  follows = lib.concatMap (entry:
    if builtins.isString (entry.pin.follows or null)
    then [
      {
        follower = entry.name;
        rootTarget = builtins.head (lib.splitString "/" entry.pin.follows);
      }
    ]
    else [])
  entries;

  declared = lib.filter (entry: !(builtins.isString (entry.pin.follows or null))) entries;

  invalidOwners =
    lib.filter (entry: entry.owner != "core" && !(moduleTestInfo ? ${entry.owner})) declared;

  tsChecks =
    ["bun-lock"]
    ++ lib.mapAttrsToList (name: _: "module-${name}") (lib.filterAttrs (_: info: info.tsRoots != []) moduleTestInfo);

  available = names: lib.sort lib.lessThan (lib.unique (lib.filter (name: lib.elem name checkNames && name != "formatting") names));

  # A pin followed by a top-level alias other than `bun2nix` stays unmapped so
  # `select-checks` treats it as global.
  moduleOwned = lib.filter (entry:
    entry.owner
    != "core"
    && !(lib.any (follow: follow.rootTarget == entry.name && follow.follower != "bun2nix") follows))
  declared;

  checksFor = entry:
    available (
      moduleTestInfo.${entry.owner}.affectedChecks
      ++ lib.optionals (lib.any (follow: follow.rootTarget == entry.name && follow.follower == "bun2nix") follows) tsChecks
    );
in
  if invalidOwners != []
  then let
    bad = builtins.head invalidOwners;
  in
    throw "pins.toml: pin '${bad.name}' belongs to '${bad.owner}', which is neither 'core' nor a declared module"
  else
    lib.listToAttrs (map (entry: {
        inherit (entry) name;
        value = checksFor entry;
      })
      moduleOwned)
