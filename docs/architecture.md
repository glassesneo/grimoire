# Architecture

Grimoire uses Denix's rewrite branch as its foundation. The notation and behavior described here are those used by this repository, including its adapters and extensions; this is not a general reference for upstream Denix.

## Composition

`flake.nix` is the composition root. It loads inputs from `.tack`, loads adapters and extensions, discovers Denix abstractions, passes `lib/` to them as `mylib`, and publishes configurations, checks, and formatting.

`.tack/pins.toml` declares external dependencies and `.tack/pins.lock.json` locks them, managed with `tack` from the development shell and passed to abstractions as `inputs` (with pin metadata on `inputs._meta`). Dependencies of the composition and its mechanisms sit in the `core` group (or as top-level `follows` aliases); a dependency that one module uses sits in a group named after that module (or ungrouped under the module's own name when the pin and module share a name), and another module that needs it receives it through the owner's options, as `casks.packages` provides casks. Flake pins follow the repository's `nixpkgs` through `[all_follow]` unless a pin sets `exclude_follow` to keep upstream binary-cache substitutes usable.

Denix receives every `default.nix` below `abstractions/`. Files in that tree declare independent Denix abstractions; they do not import each other.

`flake.nix` publishes one nix-darwin configuration per Darwin host and one Hjem configuration per user of each host. Each configuration evaluates independently because each is activated separately.

The same composition publishes `packages.<system>`, merging feature-owned bundles selected for publication into the flake's own packages.

## Modules, hosts, and sections

A module (`delib.module`) abstracts a capability. It declares options under `myconfig.<name>` and in each module system, and the configuration that implements them. A host (`delib.host`) holds the facts and choices of one machine.

Both write configuration in sections per module system, such as `darwin.ifEnabled` or `hjem.always`:

- `always` applies unconditionally.
- `ifEnabled` applies when the module's `enable` is true, or, for a host, when that host is the one being built.
- `ifDisabled` applies when the module's `enable` is false, or, for a host, when another host is being built.

Option declarations go in `always`; a conditional section cannot declare options.

The module systems are `darwin` (nix-darwin), `hjem` (through `adapters/hjem/default.nix`), `bundles` (feature-owned packages selected for publication, through `adapters/bundles.nix`), and `myconfig`. `myconfig` is not evaluated on its own: Denix merges it into every other module system's evaluation under the `myconfig` prefix. A `myconfig` value is therefore seen by every module system and must mean the same in each.

`myconfig` is the input layer. A capability's choices and data are written there, and each module system reads them and lowers them into its own form. A `myconfig` value is determined by inputs alone: pinned inputs, host facts, and the sources' choices. A value derived from them, however indirectly, belongs there too, including a package built from the `pkgs` that each system instantiates from those inputs. A value that depends on one module system's evaluation, such as a location Hjem decides for a file or nix-darwin's `config`, belongs to that system's sections.

A module's name is its `myconfig` interface path, so choose it for the modules and hosts that reference it. Directory placement serves navigation and may differ from the name.

A module also declares its constraints at the top level: `constraints.always` is checked whatever its `enable`, `constraints.ifEnabled` while it is enabled. Each entry is an `{ assertion, message }` attribute set, or a function of the module's Denix arguments returning one, evaluated against the final `myconfig` and enforced by every module system through its own `assertions`.

## Rices and sources

A rice (`mylib.rice` under `abstractions/rices/`) is a named set of `myconfig` choices spanning modules, on the same level as a host. It has no options, sections or `enable`. A host selects at most one with `rice`; only that rice joins the evaluation. A host extends a value its rice defines through the `riceConfig` argument of declaration files, which holds the rice's declarations as written.

`myconfig` definitions are ordered by source: an option default < a module < the selected rice < the host. Authors write no `mkDefault` for this order. A higher source replaces only what it defines, following the declared types: below a submodule or an attribute set of values, each option or attribute keeps its own source, while a list or any other value is replaced whole. An option declared with `mylib.atomicOption` is replaced whole. A definition with an explicit priority keeps it. Sections of the other module systems keep their own merge rules.

The order applies to choices. An option that collects contributions, such as assertions or warnings, is declared with `mylib.accumulatingOption`: every source's definitions merge by its type, and a higher source cannot remove a lower one's.

## Roles

A role (`delib.role` under `abstractions/modules/roles/`) is a seat on the host that one module takes, such as the application launcher. It is the module `roles.<name>`: its `enable` states whether the host has the seat, and its `holder` selects the module that takes it among the candidates, the modules declaring `meta.role = "<name>"`. A candidate joins whatever its enable and may define the default holder; a rice or host replaces it, and turns the seat off with `enable`. A role owns what calling its holder takes, such as an entrance the environment reads; a candidate keeps its own configuration.

Most candidates keep their own enable: several may be installed while one holds the seat, which then requires its holder enabled. A candidate without `enable`, such as a color scheme, is data the seat selects among and can always hold it. In a role declared `seatedOnly`, a candidate's enable belongs to the seat instead: the role enables its holder, tags do not enable candidates, and an enabled candidate outside the seat fails.

A module that reads a seat, such as the part of an application that takes its colors from `roles.colorscheme`, declares `meta.follows`. It is enabled by default only while the seats it follows are, and turning it off leaves the rest of the application in place.

## Declaring choices

Whether a value is declared depends on whether its behavior was chosen, not on whether it differs from the default. A chosen behavior is declared even when its value equals the default.

A setting affects only the scope that needs it. User preferences are declared in the user's domain through Hjem; a setting applied with root privileges is limited to what the user's domain cannot achieve.

## Directory ownership

- `.tack/` owns external dependency declarations (`pins.toml`), locked revisions (`pins.lock.json`), and the `tack`-managed Nix resolver (`default.nix`).
- `abstractions/hosts/` owns machine-specific facts and choices.
- `abstractions/rices/` owns rices: choices that span modules and that hosts select.
- `abstractions/modules/` owns modules: application features, the capabilities other modules use, such as user services, user defaults and single-definer files, and roles under `roles/`. A module keeps its options and its Darwin, Hjem, and other module-system outputs together.
- `adapters/` owns module systems that Denix does not provide: their evaluation, the input schema that makes up the system, and the common contract of their results and application. A capability reaches the result through that contract, such as Hjem's apply steps, and stays in its module.
- `extensions/` owns extensions of Denix's module and host declarations and of their evaluation rules, such as host attributes and behavior applied to every module or host.
- `lib/` owns pure Nix helpers passed to abstractions as `mylib`. Helpers define types and transformations; they do not own configuration.
- `tests/` owns sandboxed tests of repository mechanisms, the composition, and properties spanning the published configurations. `checks/` owns the remaining flake checks, which verify the repository's state rather than a behavior, such as generated files being current. The contract of a single module is tested inside that module instead.
- `scripts/`, `justfile`, and `just/` own repository operations.

A concern has one owner. Shared outputs have one final writer, and adapters translate values without taking ownership of the feature that produced them.

A module owns its declaration's directory, independently of its dotted interface name. Other files there are helpers that declarations read, such as a package or a table. A module reads the helpers of its own directory and of an ancestor module's directory, naming that ancestor in its `tests.fixture` when it has tests, and no other feature's files; shared tools, inputs and common configuration enter through the mechanisms.

Nix owns evaluation and realization. Build recipes call Nix directly without activating the configuration. Repository mechanisms use the language of the layer they own:

- Operator procedures and external-command composition stay thin and use Nushell.
- Build-time generation is expressed in Nix.
- Activation-time execution logic that keeps a state machine of its own uses Crystal; logic that composes the commands of a program holding the state, such as dinit, uses Nushell.
- Checks use the language of the layer they observe: Nix for evaluated configuration, Crystal for runtime state machines, and Nushell for external-command integration.
- Logic that grows beyond command composition belongs in Nix transformations or the execution implementation, not in the orchestration layer.

These rules govern repository mechanisms, not feature applications or upstream implementations. Minimal generated shell glue remains where build tools or platform startup require it, such as waiting for the Nix store before launching a program.

## Repository mechanisms

The index below names each mechanism; its option descriptions, documented functions and tests state its behavior.

- `extensions/hosts.nix`: host attributes (`system`, `user`, and `gui`), exposed as read-only `myconfig.host` by the host module.
- `extensions/rices.nix`: rice registration, a host's `rice` selection, and `riceConfig`.
- `extensions/module-constraints.nix`: modules' constraints, enforced in every module system.
- `extensions/module-dependencies.nix`: a dotted module's `enable` depends on its immediate parent, and a module's on the roles it follows.
- `extensions/module-metadata.nix`: required responsibility descriptions and optional classification tags for modules.
- `extensions/module-tests.nix`: module-owned test cases and fixtures; `lib/module-tests.nix` evaluates them into `checks.<system>.module-<name>`.
- `lib/typescript.nix`: `mylib.typescript.nodeModules` builds a cached `node_modules` derivation from a Bun project's lockfile and `bun.nix`; `mylib.typescript.checkedSource` packages a TypeScript source tree whose `checkPhase` runs `tsc`, `oxlint`, and an optional check command against it.
- `lib/checks.nix` and `checks/default.nix`: discovery of each immediate `tests/<name>/default.nix` and `checks/<name>/default.nix` as `checks.<system>.<name>`, a name appearing in only one of them. Each returns either `cases`, run by `lib/cases.nix`, each with `protects` and one of `expected`, `fails` or `build`, or a `check` with `protects` for the whole, and may declare `platforms`, which are read without forcing check bodies. `checks/default.nix` also generates the checks that the published outputs and each host's configurations evaluate; `lib.checks.<system>.checkNames` lists the checks for the system.
- `extensions/provenance.nix`: every module and host section is labelled with its origin as the location of its definitions, and `myconfig` definitions receive their source's priority from `lib/sources.nix`.
- `lib/sources.nix`: source priorities, their descent along option types, and atomic and accumulating options.
- `lib/roles.nix` and `extensions/roles.nix`: `delib.role`, the seat it declares and its holder; the candidates' `meta.role` and the rejection of undeclared roles.
- `adapters/hjem/default.nix`: the Hjem module system and the apply steps the switch runs after Hjem activation.
- `adapters/bundles.nix`: the bundles module system.
- `abstractions/modules/services/`: user service declarations, their lowering to dinit descriptions and the LaunchAgent that starts dinit on Darwin, with the switch-time lifecycle in `reconcile.nu`, packaged with `test/reconcile.nu` in its `checkPhase`.
- `abstractions/modules/imprynt/`: real-file deployment declarations and their Hjem apply step, delegating file ownership, conflicts, and recovery to imprynt; `abstractions/modules/fonts/` lowers user font packages into those declarations.
- `abstractions/modules/defaults/`: user defaults declarations and Darwin lowering, with ownership, restoration and change actions in `reconciler/reconciler.cr`.
- `abstractions/modules/colorscheme/`: color schemes, each the module `colorscheme.<name>` declared with `mylib.colorschemes.scheme` (`lib/colorschemes.nix`), which `roles.colorscheme` holds. Each application maps the held palette, or a scheme-specific theme from `mylib.schemeThemes` (`lib/scheme-themes.nix`), in its `<application>.colorscheme` module.
- `abstractions/modules/exclusive/`: files that only one location may define, in Hjem's file sets and nix-darwin's `environment.etc`.
- `abstractions/modules/secrets/`: user secret declarations, per-host recipient derivation for the nix-secrets CLI, and verified RAM-disk Darwin activation, with the anchor check run in the patched `nix-secrets-activate` package build.
- `lib/plist.nix`: the plist values that defaults accept and their serialization, also used for the services module's LaunchAgent.
- `lib/fragments.nix`: named fragments ordered by dependency, for a file that several features contribute to.
- `lib/pins.nix`: validation that every declared pin in `.tack/pins.toml` belongs to `core` or a declared module.
- `lib/documented.nix`: `mylib.documented` and the listing of library functions, which rejects an undocumented one.
- `lib/authoring.nix`: live authoring queries (`just modules`, `just reference`, and `just options`), rendered from declarations without generating a host configuration.
- `abstractions/modules/bun/`, `lib/bun-pins.nix`, and `scripts/bun.nu`: npm dependencies of a Bun project pinned for Nix in a `bun.nix` generated from its `bun.lock`, with dependency versions derived from Nix values declared in `myconfig.bun.manifests`, aligned by `just bun align`, and verified by `checks/bun-lock`.
- `shell.nix`: the development shell, built from the `.tack` inputs without the composition, so its tools stay available while an abstraction fails to evaluate. `flake.nix` evaluates it in the `outputs` check.
- `treefmt.nix`: the formatter configuration shared by `nix fmt`, the `formatting` check, and the commit hook.
- `scripts/git-hooks.nix`: development-shell installation of commit and push gates. `scripts/commit.nu` formats staged files in an isolated snapshot using the built `treefmt` wrapper; `scripts/pre-push.nu` verifies outgoing tip trees with the full gate of `scripts/gate.nu` (`scripts/checks.nu`).

## Validation boundary

Nix builds are atomic: a build failure surfaces a defect before anything activates on a host. Validation therefore splits into two layers:

1. **Build-time package verification (`checkPhase` / `doInstallCheck`).** Code this repository writes or patches inside a feature module—TypeScript, Crystal, Lua, Objective-C tools, Nushell reconcilers/helpers, and patched binaries—verifies itself (type-checking, linting, unit or contract tests) inside the derivation that produces it, not as a separate `flake.checks` derivation. It runs when that artifact is built and is cached with the artifact.
2. **Flake checks (`checks.<system>`, run by `just check-full` and `pre-push`).** Reserved for what a single host's local build cannot safely catch:
   - evaluation and assertions of every published host configuration (`host-*-hjem`, `host-*-darwin`) and published outputs and the development shell (`outputs`), without building feature packages;
   - repository-wide integrity under `checks/` and `formatting` (formatting, `bun.nix` freshness, authoring reference rendering, pin ownership);
   - repository mechanisms under `tests/` (adapters, extensions, `lib/`, and operator scripts);
   - shared capability module invariants (`tests.cases`) that no published host trips, such as conflicting definers or lowering rejections, kept as lightweight pure-evaluation checks.

A test covers what this repository wrote or changed and trusts everything else. A program or module system that the repository configures behaves as its project publishes it, whether it comes from nixpkgs, an official flake, or a third-party flake. Do not add tests for:

- launching configured editors or external CLIs (such as headless Neovim or CLI wrappers) for runtime integration testing;
- thin shell wrappers that forward flags or arguments, or individual application settings visible in the evaluated configuration;
- upstream tool or compiler behavior, or single-comparison `enable` constraints already covered by the constraints and module-dependencies mechanism tests.

Cases under `tests/` are written by the same rules as [a module's](module-authoring.md#tests). Mechanism tests use the smallest input boundary they own, without importing unrelated feature modules or extensions. Tests of feature wiring receive the real Denix `configuration` from `flake.nix` instead of reconstructing its module list.

Live activation and platform behavior require an explicit operator command; evaluation and derivation builds do not exercise them.
