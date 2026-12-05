{
  lib,
  documented,
}: let
  # NaN and the infinities have no plist <real> form; both fail x - x == 0.
  finite = v: v - v == 0.0;
  isData = v: builtins.isAttrs v && (v._type or null) == "plist-data";

  # Encode raw bytes (a Nix string) to standard Base64 without IFD.
  base64Chars = lib.stringToCharacters "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  hexDigits = lib.stringToCharacters "0123456789abcdef";
  byteValues = lib.listToAttrs (lib.genList (k: let
      i = k + 1;
    in {
      name = builtins.fromJSON ''"\u00${builtins.elemAt hexDigits (i / 16)}${builtins.elemAt hexDigits (lib.mod i 16)}"'';
      value = i;
    })
    127);
  # Map raw UTF-8 bytes (0x01..0xff) to their numeric value. Nix strings cannot
  # hold NUL (0x00), so every non-ASCII byte is decoded from its UTF-8 codepoint.
  toBase64 = s: let
    len = builtins.stringLength s;
    byteAt = i: let
      ch = builtins.substring i 1 s;
    in
      byteValues.${ch} or (throw "plist.data: byte outside ASCII at offset ${toString i}; pass UTF-8 via ASCII escapes or pure ASCII");
    encodeGroup = i: let
      b0 = byteAt i;
      has1 = i + 1 < len;
      has2 = i + 2 < len;
      b1 =
        if has1
        then byteAt (i + 1)
        else 0;
      b2 =
        if has2
        then byteAt (i + 2)
        else 0;
      n = b0 * 65536 + b1 * 256 + b2;
      c0 = builtins.elemAt base64Chars (n / 262144);
      c1 = builtins.elemAt base64Chars (lib.mod (n / 4096) 64);
      c2 =
        if has1
        then builtins.elemAt base64Chars (lib.mod (n / 64) 64)
        else "=";
      c3 =
        if has2
        then builtins.elemAt base64Chars (lib.mod n 64)
        else "=";
    in "${c0}${c1}${c2}${c3}";
    groups = (len + 2) / 3;
  in
    lib.concatStrings (lib.genList (g: encodeGroup (g * 3)) groups);

  validValue = v:
    builtins.isString v
    || builtins.isBool v
    || builtins.isInt v
    || (builtins.isFloat v && finite v)
    || (isData v && builtins.isString (v.value or null))
    || (builtins.isList v && lib.all validValue v)
    || (builtins.isAttrs v && !isData v && lib.all validValue (builtins.attrValues v));
  # Nix strings cannot contain NUL; XML also excludes these remaining C0
  # controls.
  xmlControls = builtins.fromJSON ''"\u0001-\u0008\u000b\u000c\u000e-\u001f"'';
  xmlString = s: builtins.match "[^${xmlControls}]*" s != null;
  validXml = v:
    if isData v
    then true
    else if builtins.isString v
    then xmlString v
    else if builtins.isList v
    then lib.all validXml v
    else if builtins.isAttrs v
    then lib.all xmlString (builtins.attrNames v) && lib.all validXml (builtins.attrValues v)
    else true;
  # lib.generators.toPlist prints floats with six decimals, so it cannot be
  # used.
  element = v:
    if isData v
    then "<data>${toBase64 v.value}</data>"
    else if builtins.isBool v
    then
      (
        if v
        then "<true/>"
        else "<false/>"
      )
    else if builtins.isInt v
    then "<integer>${toString v}</integer>"
    # builtins.toJSON prints the shortest form that round-trips.
    else if builtins.isFloat v
    then "<real>${builtins.toJSON v}</real>"
    else if builtins.isList v
    then "<array>${lib.concatMapStrings element v}</array>"
    else if builtins.isAttrs v
    then "<dict>${lib.concatStrings (lib.mapAttrsToList (key: value: "<key>${lib.escapeXML key}</key>${element value}") v)}</dict>"
    else "<string>${lib.escapeXML v}</string>";
in {
  data =
    documented {
      description = "Wrap an ASCII string as a plist `<data>` value, serialized as Base64.";
      arguments.value = "String whose bytes become the `<data>` payload.";
    } (value: {
      _type = "plist-data";
      inherit value;
    });
  isData =
    documented {
      description = "Whether a value was constructed with `plist.data`.";
      arguments.value = "Any Nix value.";
    }
    isData;
  validValue =
    documented {
      description = "Whether a value is a plist value: a string, boolean, integer, finite float, `plist.data`, or a list or dictionary of plist values.";
      arguments.value = "Any Nix value.";
    }
    validValue;
  validXml =
    documented {
      description = "Whether every string and dictionary key in a value is free of XML control characters.";
      arguments.value = "A plist value.";
    }
    validXml;
  xmlString =
    documented {
      description = "Whether a string is free of XML control characters.";
      arguments.string = "A string.";
    }
    xmlString;
  toPlist =
    documented {
      description = "A plist value as an XML plist document; a float is written in its shortest decimal form that parses back to the same value.";
      arguments.value = "A value that `validValue` and `validXml` accept.";
    } (v: ''
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">${element v}</plist>
    '');
}
