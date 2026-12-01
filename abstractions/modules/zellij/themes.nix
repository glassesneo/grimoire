{
  mylib,
  rosePine,
}:
mylib.schemeThemes {
  name = "zellij";
  themes.rose-pine = {
    name = "rose-pine";
    source = _: "${rosePine}/dist/rose-pine.kdl";
  };
}
