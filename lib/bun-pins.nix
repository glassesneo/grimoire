{lib}: let
  validPattern = pattern: let
    parts = lib.splitString "*" pattern;
  in
    builtins.length parts
    == 1
    || (builtins.length parts == 2 && lib.last parts == "" && lib.head parts != "");

  matches = pattern: pkg:
    if lib.hasSuffix "*" pattern
    then lib.hasPrefix (lib.removeSuffix "*" pattern) pkg
    else pkg == pattern;

  sections = ["dependencies" "devDependencies"];

  normalize = {
    root,
    manifests,
  }: let
    rootPrefix = "${toString root}/";
    entries = lib.mapAttrsToList (key: value: let
      fullPath = toString value.manifest;
    in
      if !(lib.hasPrefix rootPrefix fullPath) || baseNameOf fullPath != "package.json"
      then throw "bun.manifests.${key}: manifest '${fullPath}' must be a tracked package.json inside the repository"
      else {
        inherit key;
        inherit (value) manifest pins;
        relative = lib.removePrefix rootPrefix fullPath;
      })
    manifests;
    paths = map (entry: entry.relative) entries;
  in
    if builtins.length paths != builtins.length (lib.unique paths)
    then throw "bun.manifests: multiple declarations target the same package.json"
    else {
      inherit entries;
      byPath = lib.listToAttrs (map (entry: {
          name = entry.relative;
          value = entry.pins;
        })
        entries);
    };

  errorsFor = {
    relative,
    packageJson,
    bunNix ? null,
    pins,
  }: let
    patterns = builtins.attrNames pins;
    invalid = lib.filter (pattern: !(validPattern pattern)) patterns;
    deps = lib.concatLists (map (section:
      lib.mapAttrsToList (pkg: version: {
        inherit section pkg version;
      }) (packageJson.${section} or {}))
    sections);
    unmatched = lib.filter (pattern: !(lib.any (dep: matches pattern dep.pkg) deps)) patterns;
    depErrors = lib.concatMap (dep: let
      matched = lib.unique (lib.attrValues (lib.filterAttrs (pattern: _: matches pattern dep.pkg) pins));
    in
      if builtins.length matched > 1
      then ["${relative}: conflicting pin versions for ${dep.pkg}: ${lib.concatStringsSep ", " matched}"]
      else if builtins.length matched == 1
      then let
        expected = builtins.head matched;
      in
        if dep.version != expected
        then ["${relative}: ${dep.section}.${dep.pkg} is ${dep.version}, expected ${expected}; run just bun align"]
        else if bunNix != null && !(bunNix ? "${dep.pkg}@${expected}")
        then ["${relative}: bun.nix does not lock ${dep.pkg}@${expected}; run just bun align"]
        else []
      else [])
    deps;
  in
    if invalid != []
    then map (pattern: "${relative}: invalid pin pattern '${pattern}'; use an exact package name or '<prefix>*'") invalid
    else
      (map (pattern: "${relative}: pin pattern '${pattern}' matches no dependency in package.json") unmatched)
      ++ depErrors;

  errors = {
    root,
    manifests,
  }: let
    normalized = normalize {inherit root manifests;};
    readBunNix = manifest: let
      file = dirOf manifest + "/bun.nix";
    in
      if builtins.pathExists file
      then
        import file {
          copyPathToStore = null;
          fetchFromGitHub = null;
          fetchgit = null;
          fetchurl = _: null;
        }
      else {};
  in
    lib.concatMap (entry:
      errorsFor {
        inherit (entry) relative pins;
        packageJson = lib.importJSON entry.manifest;
        bunNix = readBunNix entry.manifest;
      })
    normalized.entries;
in {
  inherit normalize errorsFor errors;
}
