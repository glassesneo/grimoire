# Repository Agent Guidance

This file owns the agent rules no other document covers and summarizes the concepts of `docs/architecture.md` that conversations assume.

## Concepts

- The configuration is built with Denix. Modules (`delib.module`) are features under `abstractions/modules/`; hosts (`delib.host`) are machines under `abstractions/hosts/`. The repository discovers them automatically; they do not import each other.
- A module declares options under `myconfig.<name>`, and its name is that interface path. A dotted module such as `zsh.interactive` is enabled only when its parent is.
- Modules and hosts write configuration in sections per module system: `always`, `ifEnabled`, and `ifDisabled`. The module systems are `darwin` (nix-darwin), `hjem` (user files, through `adapters/hjem/default.nix`), `bundles` (published packages, through `adapters/bundles.nix`), and `myconfig`.
- Adapters evaluate module systems and own the common contract of their results and application; extensions extend Denix's module and host declarations and evaluation rules; modules abstract capabilities, including those other modules use, such as user services, user defaults and single-definer files.
- `lib/` is passed to abstractions as `mylib`: pure helpers such as option kinds for the source order, fragments, plist values, color schemes and rices. `just reference` lists them; each is documented where it is defined.
- `myconfig` is the input layer, merged into every module system's evaluation: it carries choices, data, and values derived from inputs alone, which each module system lowers into its own form. Values that depend on one system's evaluation stay in that system's sections.
- A rice (`mylib.rice`, under `abstractions/rices/`) is a named set of `myconfig` choices that a host selects with `rice`. `myconfig` definitions are ordered option default < module < rice < host along the declared types, without `mkDefault`; a higher source replaces a list whole, and a host extends its rice's value through `riceConfig`. Options declared with `mylib.accumulatingOption`, such as assertions and warnings, collect every source's contributions outside this order.
- A role (`delib.role`, under `abstractions/modules/roles/`) is a seat on the host: the module `roles.<name>` with `enable` and `holder`, held by one of the modules declaring `meta.role`. In a `seatedOnly` role, the seat decides its candidates' enable. A module reading a seat, such as an application's `<name>.colorscheme`, declares `meta.follows` and is enabled only while the seat is.
- A value is declared when its behavior was chosen, even if it equals the default. User preferences go through Hjem; settings applied with root privileges are limited to what the user's domain cannot achieve.
- A feature keeps all of its module-system outputs together, and every shared output has one owner. Files several features contribute to are owned by one module and receive the others' contributions as ordered fragments. Declare a module option only for cross-module, rice, host, or Nix-wiring boundaries; keep module-private pure data inline as Nix expressions and keep programmable language files and their internal tuning in native files beside the module.
- Option types reject an invalid single value; constraints, declared as `constraints.always` and `constraints.ifEnabled`, state preconditions that types cannot express. Code this repository writes or patches inside a module verifies itself in its derivation's `checkPhase` or `doInstallCheck` (using `mylib.typescript` for TypeScript), failing its own Nix build before activation. Module `tests.cases` is limited to pure-evaluation invariants of shared capability modules that published hosts do not exercise, stating what they protect in `protects`; do not add `tests.cases` for individual app settings, thin wrappers, or editor/CLI runtime launches. `tests/` holds tests of repository mechanisms and `checks/` the repository-wide integrity checks.
- A revision only has to work as itself. Nothing keeps compatibility with what an earlier revision declared, stored or deployed: breaking changes need no migration code, compatibility layers or transition notes.
- External dependencies are pinned in `.tack/pins.toml` and `.tack/pins.lock.json` with `tack` and passed as `inputs`: shared composition dependencies sit in `core`, while a dependency that one module uses belongs to that module's group (or ungrouped under the module's name when pin and module share a name), and another module needing it receives it through the owner's options.
- A module owns files inside its directory. Modules do not import each other's `default.nix`; a module reads helper files of its own directory or an ancestor module's (naming that ancestor in `tests.fixture` when it has tests), and no other feature's files or pins.

## Reading Path

1. Run `just modules` and `just reference` before writing a module or host declaration: `just modules` lists every module's source file and responsibility, `just reference` lists declaration and adapter options and the `mylib` and `delib` library functions, and `just options <module>` shows every option of a module.
2. Read `docs/module-authoring.md` before writing or changing a module's options, constraints, or tests.
3. Read `docs/architecture.md` before adding a module or host, changing how modules relate, or changing `flake.nix`, `.tack/`, `adapters/`, `extensions/`, `lib/`, `tests/`, or `checks/`. Follow its links to the contract of the mechanism being changed. Changing a value inside an existing module needs only the concepts above.
4. Read `docs/documentation-policy.md` before changing documentation, descriptions, or comments, and before completing a change to a repository mechanism or operation.
5. Use `just --list --list-submodules` and `just --usage <recipe>` to inspect repository commands before using or changing them.

## Validation

For repository changes:

1. Work inside the development shell of `shell.nix`, loaded by direnv or `nix develop -f shell.nix`, which also installs the Git hooks. Stage new files before flake evaluation; flakes read Git-tracked files.
2. Run `nix fmt`, then the narrowest relevant check: `nix build .#checks.<system>.<name>` for `tests/<name>` or `checks/<name>`, the `module-<name>` check for a module's tests, or the `host-<name>-hjem` and `host-<name>-darwin` checks for a host.
3. When adding or changing a test case, confirm that it fails against an implementation that violates the statement it covers, such as the code before a fix or a deliberate breakage restored afterwards, and report the result.
4. Before completion, run `just check-full`, the full gate that `pre-push` runs on outgoing tip trees (`pre-commit` formats staged files only). When changing repository-written code covered by a package `checkPhase`, also build the affected package or host (`just hjem build` / `just darwin build`). The hooks are local gates: do not bypass them with `--no-verify`.

Local operations that do not require root privileges—such as `just hjem switch` for the current host—may be run without asking when a change affects the local environment or needs live verification; leave privileged (`sudo`) or remote switches (`just darwin switch`, `just all switch`, `--target`) to the user unless requested.

For read-only work, report what was inspected and which behavior remains unverified; do not run a formatter as part of the inspection.

Report any required check or live behavior that was not exercised, with the reason.
