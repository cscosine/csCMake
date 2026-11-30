# Build configurations

A csCMake project lists the build configurations it supports in `cs_initialize_project`: those of CMake, those
csCMake defines (the same in every project), and custom ones.

```cmake
cs_initialize_project(
  NAMESPACE myApp
  CXX_STANDARD 20
  DEFAULT_CONFIG Debug Release Paranoid Coverage Sanitize
  DEFAULT_CONFIG_MAPPED RelWithDebInfo
  MAPPED_TO "RelWithDebInfo,Release,")
```

| Configuration | Argument | What it is | Output name postfix |
|---|---|---|---|
| `Debug` | `DEFAULT_CONFIG Debug` | CMake's | `d` |
| `Release` | `DEFAULT_CONFIG Release` | CMake's | none |
| `RelWithDebInfo` | `DEFAULT_CONFIG RelWithDebInfo`, or `DEFAULT_CONFIG_MAPPED` (below) | CMake's | `rd` |
| `Paranoid` | `DEFAULT_CONFIG Paranoid` | Debug with every check: the standard library checks (`cscmake_hardening_debug`), the project's asserts | `dp` |
| `Coverage` | `DEFAULT_CONFIG Coverage` | Paranoid with Clang's coverage instrumentation (`cscmake_coverage`), for the coverage report | `dc` |
| `Sanitize` | `DEFAULT_CONFIG Sanitize` | Paranoid with AddressSanitizer and UndefinedBehaviorSanitizer, to run the tests under them | `ds` |
| a custom one | `CUSTOM_CONFIG <name> BASED_ON <config> POSTFIX "<postfix>"` | a copy of a configuration, with rules of the project | `<postfix>` |

- **`DEFAULT_CONFIG`** takes the configurations of CMake (`Debug`, `Release`, `RelWithDebInfo`) and those of csCMake
  (`Paranoid`, `Coverage`, `Sanitize`), in any combination: none of them needs another.
- **`DEFAULT_CONFIG_MAPPED <config> MAPPED_TO "<config>,<fallback>,..."`**: a configuration of CMake, with the
  configurations of the *imported* targets (the installed packages it uses) to link, in order of preference. Here a
  RelWithDebInfo build links the RelWithDebInfo build of a dependency, or its Release build when there is none
  (`CMAKE_MAP_IMPORTED_CONFIG_RELWITHDEBINFO`).
- **`CUSTOM_CONFIG <name> BASED_ON "<config>,<fallback>,..." POSTFIX "<postfix>"`**: a new configuration, a copy of
  the first one listed (its compiler and linker flags, of the languages enabled before `cs_initialize_project`; its
  MSVC runtime), which must be a configuration defined before it, with its own postfix (`""` for none). The
  list also maps the imported targets: `BASED_ON "Debug,Release,"` links the Debug build of a dependency, or its
  Release build. `BASED_ON Debug` alone is enough when no fallback is needed.

`DEFAULT_CONFIG_MAPPED` and `CUSTOM_CONFIG` can be repeated.

The mapping chooses both the libraries and the headers of a csCMake package (see
[Installed packages](install.md#using-an-installed-package)).

## The configurations of csCMake

`Paranoid`, `Coverage` and `Sanitize` are defined by csCMake, the same way in every project, so that a project's
Paranoid build links its dependencies' Paranoid builds, and a nested project's configurations match its parent's. A
project lists them in `DEFAULT_CONFIG`; defining one of these names with `CUSTOM_CONFIG` fails.

- **All three are copies of Debug** (flags, MSVC runtime). Coverage and Sanitize are based on Paranoid
  (`cs_get_configuration_bases(Coverage bases)` gives `Paranoid;Debug`), also in a project that does not list
  Paranoid: a rule of the project with `CONFIGS Paranoid` (e.g. its asserts) applies to them too.
- **Imported targets**: a dependency's Paranoid build, else its Debug build, else its Release build.
- **One purpose each**: `Paranoid` is the configuration with every check, released with the others; `Coverage` and
  `Sanitize` are for measuring, built on request (in CI: the quality job), never released. `Coverage` gives the target
  `coverage` ([Quality targets](quality.md#coverage)). Coverage and the sanitizers
  are never in the same build: the coverage numbers do not depend on the sanitizers, and a sanitizer report does not
  hide in the coverage run.
- **Their rules**: the profile `cscmake_configurations`, which every target of csCMake gets when the build has one of
  them ([Compile profiles](compile-profiles.md#profiles-shipped-with-cscmake)). Coverage instruments with Clang and
  AppleClang only; Sanitize with GCC, Clang and AppleClang on Linux and macOS (not the MSVC command line yet). With
  another compiler the configuration is a Paranoid build with its own postfix.

## A configuration based on a custom one

A custom configuration can be based on a configuration defined before it, of csCMake or custom: it gets all of it,
and adds its own compile profile rules. A `Traced` configuration with everything of `Paranoid` plus a tracing macro
of the project:

```cmake
cs_add_compile_profile_rule(PROFILE myApp_checks CONFIGS Traced COMPILE_DEFINITIONS MYAPP_TRACE=1)

cs_initialize_project(
  ...
  DEFAULT_CONFIG Debug Release Paranoid
  CUSTOM_CONFIG Traced
  BASED_ON Paranoid
  POSTFIX "dt"
  DEFAULT_COMPILE_PROFILES cscmake_checks_basic myApp_checks)
```

- **Flags and MSVC runtime**: copied from `Paranoid`, as for any base.
- **Compile profile rules**: a rule with `CONFIGS Paranoid` applies to `Traced` too; a rule with `CONFIGS Traced`
  applies to `Traced` only. Only a base that is itself based on another configuration (of csCMake or custom) passes
  its rules on: `Paranoid`, based on `Debug`, does not get the `CONFIGS Debug` rules.
- **Imported configurations**: the ones listed, then those of the base (`BASED_ON Paranoid` alone maps the imported
  targets as `Paranoid` does).
- **Settings of the project per configuration**: `cs_get_configuration_bases(Traced bases)` gives `Paranoid;Debug`,
  nearest first, for a value the project keeps per configuration (a configuration without its own takes the one of
  its nearest base).

## Postfixes

The output files of a target get the postfix of the configuration (`libcored.a`, `libcore.a`, `libcorerd.a`,
`libcoredp.a`), so the files of every configuration can sit in the same folder and be installed in the same prefix.
The postfixes of the configurations of CMake and csCMake are cache variables: `CSCMAKE_DEBUG_POSTFIX`,
`CSCMAKE_RELEASE_POSTFIX`, `CSCMAKE_RELWITHDEBINFO_POSTFIX`, `CSCMAKE_PARANOID_POSTFIX`, `CSCMAKE_COVERAGE_POSTFIX`,
`CSCMAKE_SANITIZE_POSTFIX`.

## Output folders

Executables and DLLs go to `<build>/bin`, libraries to `<build>/lib`; with a multi-config generator (Visual Studio,
Xcode, Ninja Multi-Config) in a sub-folder per configuration, `<build>/bin/<CONFIG>`. A project setting
`CMAKE_RUNTIME_OUTPUT_DIRECTORY` & co. before `cs_initialize_project` keeps its own folders.

## Choosing the configuration to build

- Multi-config generators: csCMake sets `CMAKE_CONFIGURATION_TYPES` to the configurations of the project; the build
  preset (or `cmake --build --config <config>`) chooses one.
- Single-config generators (Ninja, Makefiles): the configure preset sets `CMAKE_BUILD_TYPE`; an empty one, or a
  configuration the project does not list, fails the configure.

The csCMake presets have a build, install, test and workflow preset for Debug, Release, RelWithDebInfo and Paranoid:
use the ones of the configurations of the project.

## MSVC runtime library

The MSVC runtime of each configuration is the cache variable
`CSCMAKE_MSVC_RUNTIME_LIBRARY_<CONFIG>` (a value of CMake's `MSVC_RUNTIME_LIBRARY`):
`MultiThreadedDebugDLL` for Debug, `MultiThreadedDLL` for Release and RelWithDebInfo; a custom configuration copies the
one of the configuration it is based on. For the static runtime, for example:

```bash
cmake --preset <preset> -DCSCMAKE_MSVC_RUNTIME_LIBRARY_DEBUG=MultiThreadedDebug \
      -DCSCMAKE_MSVC_RUNTIME_LIBRARY_RELEASE=MultiThreaded -DCSCMAKE_MSVC_RUNTIME_LIBRARY_RELWITHDEBINFO=MultiThreaded
```

or the same values in the `cacheVariables` of a preset of the project. Every library linked into one executable (the
packages of the workspace and the third-party ones) must use the same runtime: build them all with the same values.

## Several projects in one build

When csCMake projects are nested (`add_subdirectory`, see [Dependencies](dependencies.md)), the configurations belong to
the build: the first project defines them. A nested project lists some of them, each defined the same way (same
mapping, same base and postfix); a configuration the build does not have, or defines differently, fails the configure.
