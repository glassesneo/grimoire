# Module Authoring

## Interface

Declare a module option only when another module, a host, or a rice reads or overrides the value, or when the value controls Nix-side composition (packages, services, files, or conditional wiring). Do not declare speculative options for values that only the owning module consumes.

- Pure data configurations (JSON, TOML, INI, KDL, keyValue, plist) may be written as Nix expressions; when nothing outside the module overrides them, keep them as local `let` bindings or inline in the output section rather than declaring options.
- Keep programmable language files (Lua, TypeScript, Zsh, etc.) and their internal tuning parameters in native source files beside the module, passing only the minimal cross-module boundary values (such as colors, font families, store paths, or enabled components) from Nix.

Among values that a higher source replaces, one whose parts only make sense together, such as the two ends of a Neovim bar segment, is declared with `mylib.atomicOption`, so that no part is inherited from a lower source.

### Roles

The candidate of a [role](architecture.md#roles) that the repository uses by default defines the role's `holder` in `myconfig.always`, where it does not depend on its own enable. What an application does only with a seat's value, such as taking its colors from the held scheme, is a dotted module of the application that follows the role, so that it can be turned off alone. A role is `seatedOnly` when nothing outside it keeps a second candidate from acting: when the environment reads a single entrance, as for a login shell, an installed candidate that does not hold the seat is harmless, while two launchers would contend for the same shortcuts and windows.

### Translations

An application-specific translation belongs to the application's module, and more generally a translation into a format belongs to the module that owns that format. An application module maps shared data into its own configuration; a capability module lowers the declarations it receives into each platform's form. Other modules write only in the vocabulary of the options that the owner declares.

### nix-darwin programs

A module does not enable nix-darwin's `programs.<name>`, because enabling one implicitly adds configuration beyond the package, as `programs.zsh` adds history settings to `/etc/zshrc`. The module that owns a program declares its package and configuration itself, and disables a `programs.<name>` that nix-darwin enables by default.

## Validation

A module's options are a contract between whoever writes declarations and the module's author. Each kind of validation covers one part of it:

| Kind | Covers | Addresses |
|---|---|---|
| Option type | a single value | whoever writes the declaration |
| Constraint | a precondition that types cannot express | whoever writes the declarations |
| Package `checkPhase` / `doInstallCheck` | minimal build-time verification (type-check, lint, unit/contract tests) of code this repository writes or patches | whoever builds or updates the artifact |
| Module test (`tests.cases`) | non-happy-path evaluation invariants of shared capability modules that published hosts do not exercise | the module's author |

A condition a type can express is not a constraint. A condition that no declaration can break, only a defect in the module, is verified in `checkPhase` or a test rather than a constraint.

### Constraints

A constraint states a precondition that the module's own choices create: a configuration that cannot be realized as declared. What an option type, an upstream option, or the configured program already rejects is not constrained again. Such configurations include combinations of the module's options that cannot be used together, choices that require another module, values that a type cannot check, conflicting definitions from several definers, and values a platform cannot represent. Whether a choice that would have no effect is rejected is the module's decision, as part of its contract.

A message names the precondition that was broken in the terms of whoever wrote the declarations: the option paths and values involved, the condition they must meet, and a choice that resolves it when one exists. For example: `example.mode = "compact" requires example.window.enable = true`.

A precondition whose condition reads `myconfig` values is a constraint, declared in `constraints.always` or `constraints.ifEnabled`. A precondition about the values of one module system is an assertion in that system's section.

### Package `checkPhase`

When a module packages code this repository writes or patches—TypeScript, Go, Crystal, Lua, Objective-C tools, Nushell reconcilers/helpers, or patched binaries—place its type-check, lint, and unit/contract tests in that derivation's `checkPhase` or `doInstallCheck`, not in `tests.cases`. For TypeScript sources, build a shared `node_modules` derivation with `mylib.typescript.nodeModules` and check the source tree with `mylib.typescript.checkedSource` so editing source files does not reinstall `node_modules`. Keep `checkPhase` minimal so a broken artifact fails its own Nix build before activation without slowing unrelated checks.

### Tests

Module `tests.cases` follow [the validation boundary](architecture.md#validation-boundary) and are limited to shared capability modules whose non-happy-path evaluation invariants (such as conflicting definers, lowering rejections, or cross-platform guards) are not exercised by published hosts. Do not write `tests.cases` for:

- individual application modules, thin shell wrappers, or configuration outputs visible in published hosts;
- launching editors or external CLIs (such as headless Neovim or CLI wrappers) in build derivations;
- upstream program or compiler behavior, or simple `enable` comparison constraints already covered by the constraints and module-dependencies mechanism tests.

Prefer pure-evaluation cases (`expected` / `fails`) over `build` derivations. Group related rejection inputs into one case or test pure predicate functions directly rather than spawning a separate `genSystem` evaluation per input string.

A case is written from the contract, not from the defect that revealed it. Observe only behavior that a user or another component relies on, such as evaluated values and failures, never priorities, internal names, or incidental wording. Name a case after the statement it shows, such as `host-list-replaces-rice`, not after the defect. A module that only some cases read enters through those cases' `uses` rather than `tests.fixture`.
