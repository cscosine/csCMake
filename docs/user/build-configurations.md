# Build configurations

A csCMake project lists the build configurations it supports in `cs_initialize_project`: the CMake ones, and custom
ones based on them.

```cmake
cs_initialize_project(
  NAMESPACE myApp
  CXX_STANDARD 20
  DEFAULT_CONFIG Debug Release
  DEFAULT_CONFIG_MAPPED RelWithDebInfo
  MAPPED_TO "RelWithDebInfo,Release,"
  CUSTOM_CONFIG Paranoid
  BASED_ON "Debug,Release,"
  POSTFIX "dp")
```

| Configuration | Argument | Output name postfix |
|---|---|---|
| `Debug` | `DEFAULT_CONFIG Debug` | `d` |
| `Release` | `DEFAULT_CONFIG Release` | none |
| `RelWithDebInfo` | `DEFAULT_CONFIG RelWithDebInfo`, or `DEFAULT_CONFIG_MAPPED` (below) | `rd` |
| a custom one | `CUSTOM_CONFIG <name> BASED_ON <config> POSTFIX "<postfix>"` | `<postfix>` |

`DEFAULT_CONFIG` takes the CMake configurations among `Debug`, `Release` and `RelWithDebInfo`.

- **`DEFAULT_CONFIG_MAPPED <config> MAPPED_TO "<config>,<fallback>,..."`**: one of them, with the configurations of
  the *imported* targets (the installed packages it uses) to link, in order of preference. Here a RelWithDebInfo build
  links the RelWithDebInfo build of a dependency, or its Release build when there is none
  (`CMAKE_MAP_IMPORTED_CONFIG_RELWITHDEBINFO`).
- **`CUSTOM_CONFIG <name> BASED_ON "<config>,<fallback>,..." POSTFIX "<postfix>"`**: a new configuration, a copy of
  the first one listed (its compiler and linker flags, of the languages enabled before `cs_initialize_project`; its
  MSVC runtime), which must be a configuration defined before it, with its own postfix (`""` for none). The
  list also maps the imported targets: a Paranoid build links the Debug build of a dependency, or its Release build.
  `BASED_ON Debug` alone is enough when no fallback is needed.

`DEFAULT_CONFIG_MAPPED` and `CUSTOM_CONFIG` can be repeated.

## A configuration based on a custom one

A custom configuration can be based on another custom one, listed before it: it gets all of it, and adds its own
compile profile rules. A `Coverage` configuration with everything of `Paranoid` (its flags, its rules, its imported
configurations) plus the coverage instrumentation:

```cmake
cs_add_compile_profile_rule(PROFILE myApp_checks CONFIGS Paranoid PROFILES cscmake_sanitize_undefined)

cs_initialize_project(
  ...
  CUSTOM_CONFIG Paranoid
  BASED_ON "Debug,Release,"
  POSTFIX "dp"
  CUSTOM_CONFIG Coverage
  BASED_ON "Paranoid,Debug,Release,"
  POSTFIX "dc")
```

- **Flags and MSVC runtime**: copied from `Paranoid`, as for any base.
- **Compile profile rules**: a rule with `CONFIGS Paranoid` applies to `Coverage` too (here the undefined behavior
  sanitizer); a rule with `CONFIGS Coverage` applies to `Coverage` only. Only a custom base passes its rules on:
  `Paranoid`, based on `Debug`, does not get the `CONFIGS Debug` rules.
- **Imported configurations**: the ones listed, then those of the base (`BASED_ON Paranoid` alone maps the imported
  targets as `Paranoid` does, after `Paranoid` itself).
- **Settings of the project per configuration**: `cs_get_configuration_bases(Coverage bases)` gives `Paranoid;Debug`,
  nearest first, for a value the project keeps per configuration (a configuration without its own takes the one of
  its nearest base).

The mapping chooses both the libraries and the headers of a csCMake package (see
[Installed packages](install.md#using-an-installed-package)).

## Postfixes

The output files of a target get the postfix of the configuration (`libcored.a`, `libcore.a`, `libcorerd.a`,
`libcoredp.a`), so the files of every configuration can sit in the same folder and be installed in the same prefix.
The postfixes of the CMake configurations are cache variables: `CSCMAKE_DEBUG_POSTFIX`,
`CSCMAKE_RELEASE_POSTFIX`, `CSCMAKE_RELWITHDEBINFO_POSTFIX`.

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
