# Changelog

The changes of each csCMake release that matter to the projects using it. Releases and their assets (the csCMake
package, the documentation): GitHub Releases of this repository. How a release is made:
[Releasing](docs/contributing/releasing.md). What a project can rely on between releases:
[Compatibility](docs/user/compatibility.md).

## v2.0.0 (unreleased)

- **Changed, breaking: a deployment says what to install with `README.md` and, on Linux,
  `install-system-packages.sh`**, instead of `system-requirements.txt`, which is gone. The script installs the Debian
  packages of the libraries of the system the deployment needs, without those another one of them brings
  (`apt-get install --no-install-recommends`, with `sudo` when not root; its arguments go to `apt-get`, e.g. `--yes`),
  and warns on another system release. `README.md`, on every system: the programs, what the machine needs (Linux: the
  command by hand and the libraries; Windows with `MSVC_RUNTIME OFF`: the Visual C++ Redistributable; macOS: its oldest
  version). What to change in a project: what reads `system-requirements.txt` runs the script; a `README.md` of the
  project at the top of a deployment fails, it goes in a folder or has another name.
- **New: the page [The sample of a library](docs/user/samples.md)**: one folder added by the library and built alone
  against its package.

## v1.4.0 (2026-12-16)

- **New: the `orin` variants**: NVIDIA Jetson Orin (AGX, NX, Nano) on Ubuntu 22.04 (JetPack 6) and 24.04 (JetPack
  7.2), arm64, gcc and clang, Ninja and Ninja Multi-Config, e.g. `csv1-linux-ubuntu22.04-arm64-orin-gcc-default-ninja`:
  C and C++ with `-mcpu=cortex-a78`, CUDA `sm_87` (`presets/common/config-architecture-variants.json`). The smoke
  workflow builds and tests them on GitHub's arm64 runners ([Presets: names](docs/user/presets.md#preset-names)).
- **New: the layouts `src` and `src-short`**: a project and csCMake side by side in `<workspace>/src/`
  (`<workspace>/src/<project>`, `<workspace>/src/csCMake`: the includes of the project are `${sourceParentDir}/csCMake/...`),
  the build and install folders in the workspace beside `src/` (`CSCMAKE_WORKSPACE_ROOT` is `${sourceParentDir}/..`).
  The workspace of csorchestrator 1.0, whose checkouts go in `<workspace>/src/<name>`, csCMake's too
  ([Presets: layouts](docs/user/presets.md#layouts)).
- **Removed, breaking: the layouts `sibling` and `sibling-short`**: `src` replaces them. A project on `sibling` moves
  into the workspace's `src/` folder with csCMake, and includes `presets/layout/src.json` (or `src-short.json`) instead:
  the include paths of its two preset files stay `${sourceParentDir}/csCMake/...`. The layouts are `src`,
  `standalone` and `env`, each with its `-short` form.
- **Changed, breaking: the `standalone` layouts find csCMake in `<project>/_csw/src/csCMake`** (was
  `<project>/_csw/csCMake`): csCMake is in the `src/` folder of every workspace, so a csorchestrator workspace that
  builds the project itself (`standalone`) and its checkouts (`src`) has one csCMake. A standalone project moves its
  csCMake copy and includes `${sourceDir}/_csw/src/csCMake/...` in its two preset files.
- **New: an icon**, in the README and the documentation (`assets/`).

## v1.3.0 (2026-12-01)

- **New, breaking for the projects defining `Paranoid`: the configurations `Paranoid`, `Coverage` and `Sanitize` are
  defined by csCMake**, the same in every project, listed in `DEFAULT_CONFIG` in any combination
  ([Build configurations](docs/user/build-configurations.md#the-configurations-of-cscmake)). All three are copies of
  Debug; `Paranoid` (postfix `dp`) has every standard library check (`cscmake_hardening_debug`); `Coverage` (`dc`) is
  Paranoid with Clang's source-based coverage (the new profile `cscmake_coverage`); `Sanitize` (`ds`) is Paranoid with
  AddressSanitizer and UndefinedBehaviorSanitizer (GCC, Clang, AppleClang on Linux and macOS). Coverage and Sanitize
  are based on Paranoid: a project's `CONFIGS Paranoid` rules apply to them. Their imported targets use a dependency's
  Paranoid build first, then Debug, then Release: a Paranoid build now links the Paranoid builds of its dependencies
  (with `BASED_ON "Debug,Release,"` it linked their Debug builds). Their rules come from the new profile
  `cscmake_configurations`, which every target of csCMake gets when the build has one of them. What to change in a
  project:
  - replace `CUSTOM_CONFIG Paranoid BASED_ON "Debug,Release," POSTFIX "dp"` by `Paranoid` in `DEFAULT_CONFIG` (a
    `CUSTOM_CONFIG` named `Paranoid`, `Coverage` or `Sanitize` fails, so does `DEFAULT_CONFIG_MAPPED` with one);
  - drop `Paranoid` from the `CONFIGS` of a rule giving `cscmake_hardening_debug` (Paranoid has it);
  - move a sanitizer rule with `CONFIGS Paranoid` to the `Sanitize` configuration (list it): the released Paranoid
    packages need no sanitizer runtime.

- **Changed, can break a `strict` project: `-Wdocumentation` in every level, with Clang** (AppleClang, clang-cl too):
  a Doxygen comment that does not match the code (a `@param` naming no parameter, `@param x, y` for two parameters,
  ...) is a warning, an error in `cscmake_checks_strict`. GCC has no such check. What to change in a project: fix the
  comments it reports (one name per `@param` / `@tparam`).

- **Removed, breaking: clang-tidy at compile time.** The `CLANG_TIDY` keyword of `cs_add_compile_profile_rule`, the
  profile `cscmake_clang_tidy` and the cache variable `CSCMAKE_CLANG_TIDY_EXE` are gone: clang-tidy at every compile
  made each build several times slower. A minor version, not a major: no cscosine project used it. What to change in
  a project: drop the rules naming `cscmake_clang_tidy` or `CLANG_TIDY`.

- **New: the target `tidy`**, in every build with a compile database (Ninja, Makefiles): clang-tidy with the project's
  `.clang-tidy` on the C / C++ sources of the csCMake targets, in Paranoid (else Debug), one command per file (parallel,
  rerun only for what changed). Each finding is an error or a warning by the level of checks of the target owning its
  file (`basic`: the bugs, T1; `standard`: also T2; `strict`: every check; `none`: not analysed); a header takes the
  level of its library. Fails on an error. clang-tidy 17 or newer, from the project's `.venv` first
  ([Quality targets](docs/user/quality.md#tidy)).

- **New: the target `coverage`**, in a build with the `Coverage` configuration, built in it (Clang, AppleClang): the
  tests run instrumented, `llvm-cov` writes the report in `<build>/coverage` (HTML, lcov, a summary of line and branch
  coverage), and the target fails when a test fails or when the coverage is below the minimum of the project,
  `COVERAGE_MINIMUM_LINES` / `COVERAGE_MINIMUM_BRANCHES` of `cs_initialize_project` (percent, default 0: the report
  only). The report has the project's files, without the tests, the build folder and the dependencies
  ([Quality targets](docs/user/quality.md#coverage)).

- **New: presets and a file for the quality checks.** The Linux Clang variants have the workflow presets
  `workflow-<variant>-tidy`, `-coverage`, `-sanitize` (with their build presets and `test-<variant>-sanitize`), in a
  new `<variant>-quality.json` included by `cs-presets-all.json`; `variants.json` lists them per variant
  (`quality_checks`). At configure csCMake writes `<build>/cscmake-checks.json`, the checks the build runs (`tidy`,
  `coverage`, `sanitize`) with their configuration, for the CI quality job
  ([Quality targets](docs/user/quality.md#in-ci)).

- **New: a custom configuration based on a custom one.** `CUSTOM_CONFIG <name> BASED_ON` takes any configuration
  defined before it, e.g. `CUSTOM_CONFIG Coverage BASED_ON "Paranoid,Debug,Release," POSTFIX "dc"`. It gets everything
  of its base: the flags and the MSVC runtime (copied, as from a default base), the compile profile rules (a rule with
  `CONFIGS Paranoid` applies to `Coverage` too; a default base, as `Debug` for `Paranoid`, passes no rules on, as
  before), the imported configurations (the ones listed, then those of the base). `cs_get_configuration_bases(<config>
  <out-var>)` gives the chain (`Paranoid;Debug`), for the settings a project keeps per configuration
  ([Build configurations](docs/user/build-configurations.md#a-configuration-based-on-a-custom-one)).

Release candidate 2 (since `v1.3.0-rc1`): fixed, an installed package of a project listing `Coverage` or `Sanitize`
named their include folders, which are never installed: a consumer building in `Coverage` or `Sanitize` failed to
configure ("includes non-existent path .../include/Coverage"). The package has no include folder for them: the
consumer gets the one of the configuration selected for it (Paranoid). Changed: the target `coverage` of a build
without tests fails with "no tests in Coverage" (it reported "the tests failed"). No change in the projects.

Release candidate 3 (since `v1.3.0-rc2`): fixed, the target `tidy` of a project whose sources are reached through a
symbolic link (a workspace of links) reported no finding in the headers: clang-tidy did not apply the
`HeaderFilterRegex` of `.clang-tidy` there. It runs with `--header-filter=.*`; the report keeps the files of the
targets, as before. No change in the projects.

## v1.2.0 (2026-11-30)

- **Changed, breaking: levels of checks replace the warning profiles and `cscmake_default`.** A project names one
  level; every level has the MSVC basics of `cscmake_default` (`/MP`, `/Zc:__cplusplus`). `cscmake_checks_none`: nothing
  else (code not to be changed); `cscmake_checks_basic`, `cscmake_checks_standard`, `cscmake_checks_strict` turn on the same warnings (the former `cscmake_warnings` set plus
  `-Wcast-qual -Wundef -Wredundant-decls -Wmissing-declarations -Wsuggest-override -Wextra-semi`, Clang `-Wcomma
  -Wunreachable-code -Wextra-semi-stmt`, more MSVC ones) and make more of them errors at each level: `basic` the bugs
  and time sinks (a missing `return`, initialization order, shadowed names, a missing `override`, ...), `standard`
  also the likely bugs (uninitialized reads, implicit fallthrough, ...), `strict` every warning but GCC's
  optimizer-dependent ones (`-Warray-bounds`, `-Wstringop-overflow`, `-Wmaybe-uninitialized`). The default of
  `cs_initialize_project` is now `cscmake_checks_basic`: every project gets the `basic` errors
  ([Compile profiles](docs/user/compile-profiles.md#levels-of-checks)). A minor version, not a major: the removed
  profiles are used by cscosine projects only, which move with this release. What to change in a project:
  - `cscmake_default` is removed: drop it where it comes with a level, and replace it by a level where it is alone
    (`cscmake_checks_none` for code that is not to be changed, e.g. a third-party library built with csCMake);
  - `cscmake_strict_warnings` → `cscmake_checks_strict`; `cscmake_warnings` → `cscmake_checks_standard` (its warnings
    are now partly errors) or `cscmake_checks_basic`; `cscmake_warnings_as_errors` → `cscmake_checks_strict`;
  - fix the new errors in the code: `override` on overriding functions (clang-tidy `modernize-use-override --fix`),
    a shadowing name renamed (GCC: also a constructor parameter named as a data member), ...
- **New**: position independent code by default. `cs_add_library` / `cs_add_executable` set `POSITION_INDEPENDENT_CODE`
  `ON` on the static and object libraries and the executables (`-fPIC`, PIE: `-fPIE` and `-pie` on Linux), so a static
  library of a project can be linked into a shared library. Off with the cache variable
  `CSCMAKE_POSITION_INDEPENDENT_CODE` (default `ON`), a folder variable of the same name, or the target property; a
  project setting `CMAKE_POSITION_INDEPENDENT_CODE` keeps its value ([Targets](docs/user/targets.md)). Nothing to
  change in a project.
- **Changed**: `-Wnull-dereference` is not among the warnings any more (in 1.1.0: `cscmake_warnings`), on any
  compiler. GCC 13 reports it as a false positive in optimized code inlined from Eigen (e.g. a `float` 4x4 product
  inside `isZero()`), an error with warnings as errors. Null dereferences: `cscmake_sanitize_undefined` and
  `cscmake_clang_tidy`. A project that wants the warning adds it with a rule of its own profile.

## v1.1.0 (2026-11-23)

- **Changed, breaking for the `standalone` layouts**: the workspace inside the project is `<project>/_csw` (was
  `<project>/workspace`), a short name for the Windows path length that does not clash with the folder holding the
  clones. The name is fixed by csCMake; a workspace anywhere else: the `env` layout. A minor version, not a major: every
  project using these layouts is cscosine's and moves with this release (cscosine/.github, `PLAN-vscode.md` C4). What
  to change in a project: the includes of `CMakePresets.json` and `csCMakeProjectSetup.json`,
  `${sourceDir}/workspace/csCMake/...` to `${sourceDir}/_csw/csCMake/...`; the folder of the csorchestrator recipe
  (`base_target_dir`), the git and tool ignores; locally, move `workspace/` to `_csw/` (or build again).
- csCMake itself on cs-project-template v1.1.0 (the pre-commit checks in CI, `.github/workflows/checks.yml`).

- New: the Claude Code plugin `cscmake` (`agent-plugin/`, skill `cscmake-usage`: how to use csCMake in a project),
  installed from the `cscosine` marketplace (`/plugin install cscmake@cscosine`).

## v1.0.0 (2026-11-22)

The first release: from here on the API follows semantic versioning ([Compatibility](docs/user/compatibility.md)).
Below, what changed from one release candidate (`v1.0.0-rc<n>`) to the next, with what to change in a project.

The release (since `v1.0.0-rc10`): no change for the projects; csCMake itself on cs-project-template v1.0.0 and
cs-pre-commit-hooks v1.0.0.

Release candidate 10 (since `v1.0.0-rc9`):

- **The CMake hooks moved to [cs-pre-commit-hooks](https://github.com/cscosine/cs-pre-commit-hooks)**: the `cs_*`
  signatures for gersemi (the `gersemi/` folder, package `gersemi-cscmake`) and `cscmake-lint` are no longer in
  csCMake nor in its release archive. A project uses the hooks `gersemi-cscmake` and `cscmake-lint` of that repository
  instead of the gersemi hook with `gersemi-cscmake @ git+https://github.com/cscosine/csCMake@<tag>#subdirectory=gersemi`
  ([Formatting](docs/user/formatting.md)); `.gersemirc` keeps `extensions: [cscmake]`. The projects on the cscosine
  template get it with the template.

Release candidate 9 (since `v1.0.0-rc8`):

- **The gersemi extension is a package**: `gersemi/` is the Python package `gersemi-cscmake` (module
  `gersemi_cscmake`, the file renamed from `gersemi/cscmake.py`), installed from a csCMake tag
  (`gersemi-cscmake @ git+https://github.com/cscosine/csCMake@<tag>#subdirectory=gersemi`, e.g. as an
  `additional_dependencies` of the gersemi pre-commit hook) and loaded with `extensions: [cscmake]`: no path to a
  csCMake checkout. A project that referenced `<csCMake>/gersemi/cscmake.py` uses `[cscmake]` instead
  ([Formatting](docs/user/formatting.md)).

Release candidate 8 (since `v1.0.0-rc7`):

- **clang-cl with Ninja on Windows**: the `msvcclang-msvc_2022_17` and `msvcclang-msvc_2026_18` presets use the clang-cl
  of their Visual Studio (`$env{VCINSTALLDIR}Tools/Llvm/x64/bin/clang-cl.exe`), no longer the first `clang-cl` on
  `PATH`: a standalone LLVM older than the standard library of the toolset failed every compile (MSVC 14.52 of
  Visual Studio 2026 needs Clang 22: `error STL1000`). Nothing to change in a project; configure from the developer
  environment of that Visual Studio, as before.
- **The error of a package built for a newer macOS** names both ways to raise the deployment target:
  `cs_macos_deployment_target(<version>)` (a csCMake project) or the `cscmake-project-setup-macos` preset (a project
  without csCMake).

Release candidate 7 (since `v1.0.0-rc6`):

- **The recorded macOS deployment target of a csCMake project** is named as its package:
  `share/cscmake/<namespace>.macos-deployment-target` (rc6: the project name, e.g. `csCoreSol` for the package
  `csCore`, which its consumers did not find, so they did not check it); a project added with `add_subdirectory`
  records its own too. Nothing to change in a project.

Release candidate 6 (since `v1.0.0-rc5`):

- **macOS deployment target: declared by each project, checked by csCMake** (breaking for macOS builds): the macOS
  presets set no `CMAKE_OSX_DEPLOYMENT_TARGET` (rc5: `13.3`). To change in a project built on macOS:
  - a csCMake project: `include(csCMakeSetup)` and `cs_macos_deployment_target(<version>)` (new) before `project()` in
    its top-level `CMakeLists.txt`; at least the value of the packages it uses (`14.4` with Qt 6.12; `13.3` with a
    compiled library that needs the floating-point `std::to_chars`, e.g. cpptrace). The build may raise it
    (`-DCMAKE_OSX_DEPLOYMENT_TARGET`, a preset), never lower it;
  - a project without csCMake built with the presets (a fork): `CMAKE_OSX_DEPLOYMENT_TARGET` and
    `CMAKE_PROJECT_INCLUDE=modules/scripts/csRecordMacosDeploymentTarget` in the `cscmake-project-setup-macos` preset
    of its `csCMakeProjectSetup.json`.

  Without a value, the binaries are built for the macOS of the build machine (a warning). The value is recorded in the
  installed package (`share/cscmake/<project>.macos-deployment-target`); a package found built for a newer macOS than
  the project fails the configure, with the value to raise to. `cs_require_macos_deployment_target(<version>
  [REASON <text>])` (new): the same check for a need of the project.
- **Checks on the packages found, hooks** (new): `cs_find_package` and the installed `<namespace>Config.cmake` (after
  each `find_dependency`) run `cs_after_find_dependency(<package>)`: the deployment target check, then the hooks
  registered for that package with `cs_add_after_find_hook(<package> <function>)`, the place for the checks of one
  library (guide: [Dependencies](docs/user/dependencies.md#hooks-checks-for-one-library)).
- **Qt** (`csQt`): the hook for `Qt6` checks that the project builds for `QT_SUPPORTED_MIN_MACOS_VERSION` of Qt or
  newer. Qt loaded without it (a plain `find_package(Qt6)`) fails at the end of the project: find it with
  `cs_find_package(<target> PUBLIC|PRIVATE Qt6 ...)`, or `-DCSCMAKE_QT_ALLOW_FIND_PACKAGE=ON` (a warning, the check
  done anyway).

Release candidate 5 (since `v1.0.0-rc4`):

- **macOS deployment target**: the macOS presets set `CMAKE_OSX_DEPLOYMENT_TARGET` to `13.3` (the floating-point
  `std::to_chars` of `std::format` in the libc++ of Apple; Qt 6.11 needs 13.0); before, the binaries ran only from
  the macOS of the build machine (macOS 15 or 26 on the CI runners). A project with its own value: in
  `cscmake-project-setup-macos`, which wins.
- **`cs_target_use_openmp` with Apple Clang**: nothing (a message), the target is built without OpenMP (Apple Clang has
  no OpenMP runtime); before: `find_package(OpenMP)` failed.
- **`cs_deployment_qt_gui(<name> [OFFSCREEN] [NO_WAYLAND])`** (new, `modules/integrations/csQt.cmake`): the Qt
  plugins of a GUI application in a deployment, per system (Linux: xcb with its OpenGL integrations, Wayland, in
  `plugins/<type>/`; Windows: `windows`, the native style, `opengl32sw.dll`, in `bin/`; macOS: `cocoa`, the native
  style, in `bin/<type>/`), instead of the list of plugins in every project.

Release candidate 4 (since `v1.0.0-rc3`):

- **Deployments on Windows and macOS**: the shared libraries of other packages are shipped there too (native builds;
  a warning in cross builds). Windows: the DLLs, found in the folders of the DLLs of the targets
  (`TARGET_RUNTIME_DLL_DIRS`) and `cs_deployment(... DIRECTORIES <folder>...)`, next to the executables, with the C++
  runtime of MSVC (`MSVC_RUNTIME ON`, default; `OFF`: the machine needs the Visual C++ Redistributable); a deployment
  using the debug C runtime of MSVC (e.g. Debug) fails, it is not redistributable. macOS: the dylibs and frameworks
  (without their headers) in `lib/`. `system-requirements.txt`: Linux only.

Release candidate 3:

- **Deployments** (new, `csDeployment`): `cs_deployment(<name> TARGETS ... [FILES|DIRECTORY ... DESTINATION ...]
  [CONFIGS ...])` declares a folder that runs without the build: the targets with the shared libraries of the project
  they need, and files (data, configuration, licences), run time only, independent of the installed package (e.g.
  samples). The normal install makes it too, in its own folder `<CSCMAKE_DEPLOY_DIR>/<name>-<config>` (default
  `<build>/deploy`, not in the install prefix), in its configurations only (default `Release`; skipped in the others);
  a failing deployment fails the install; `-DCSCMAKE_DEPLOY_ON_INSTALL=OFF` turns it off. The build target
  `cs_deploy_<name>` makes it alone (fails in a configuration it does not list). `cs-deployments.json` in the top build
  folder lists the deployments of the build. Nothing changes for a project without `cs_deployment`.
- **Deployments, the shared libraries of other packages** (Linux, native builds): a deployment also ships the shared
  libraries of other packages its binaries need (e.g. OpenCV, Qt), found from the build tree, copied unchanged to
  `lib/` with their symlinks; the libraries of the system (`/lib`, `/usr/lib`, ...) are not shipped, nor what they
  need. Then the deployment is checked: every library its binaries need resolves in it or in the system, and every
  library it ships resolves to its own copy, never to a library of the system of the same name. A library not found
  or found twice fails. `system-requirements.txt` in the deployment lists the libraries of the system it needs, with
  their Debian packages and the `apt install` line. `cs_deployment(... EXCLUDE_REGEXES <regex>...)` never ships (nor
  checks) the matching libraries. On Windows, macOS and in cross builds: a warning, the deployment has the binaries of
  the project only.
- **Deployments in the workspace**: the project setup presets set `CSCMAKE_DEPLOY_DIR` to
  `<workspace>/deploy/<variant>/<project folder>`, next to `install/<variant>/<project folder>`: the deployments go
  there, the same folder for every generator, instead of the build folder.
- **Deployments, plugins**: `cs_deployment(... PLUGINS <plugin target>... DESTINATION <folder>)` ships plugins
  (imported module libraries, loaded at run time) in a folder of the deployment, as they are, with the shared libraries
  they need (Linux); e.g. the Qt platform plugins: `PLUGINS Qt6::QXcbIntegrationPlugin DESTINATION plugins/platforms`.
  `DESTINATION` now goes with `PLUGINS`, `FILES` or `DIRECTORY`.

Release candidate 2:

- **Presets**: the configure preset of a variant inherits `cscmake-project-setup-<os>` (`linux`, `windows`,
  `macos`) before `cscmake-project-setup`. `presets/csCMakeProjectSetup.json` defines them empty and includes the
  new `presets/csCMakeProjectSetup-common.json` (`cscmake-common-project-setup` and the presets of the variants). A
  project with a layout, or with its own setup on `csCMakeProjectSetup.json`: nothing to change. A project that sets
  values per operating system includes `csCMakeProjectSetup-common.json` instead and defines the three OS presets
  ([Presets](docs/user/presets.md#choosing-the-project-setup)).
- **Presets**: the generated `cscmake-project-setup-<os>` and `cscmake-project-setup-<variant>` presets are hidden: the
  list of the presets of a project (`cmake --list-presets`, IDEs) shows only the `csv1-*` presets of the host.

Release candidate 1:

- **Projects**: `cs_initialize_project` after `project(<name> VERSION ...)`: namespace, C++ standard, build
  configurations (Debug, Release, RelWithDebInfo, mapped and custom ones with their postfixes); the project is
  finalized at the end of the same `CMakeLists.txt`.
- **Targets**: `cs_add_library`, `cs_add_executable`, `cs_target_sources` (sources installed with the target),
  `cs_target_link_libraries`, `cs_find_package` (`PUBLIC`: found again by the consumers of the package).
- **Installed packages with components**: `cs_install_target(<target> COMPONENT <component> [DEFAULT])`; the generated
  `<namespace>Config.cmake` loads the requested components, the ones they depend on and their packages;
  `VERSION_COMPATIBILITY`; relocatable (relative paths, relative install RPATH).
- **Compile profiles**: warnings, sanitizers, standard library hardening, clang-tidy, by configuration, compiler,
  platform and language, per project or per target (`cs_add_compile_profile_rule`, `cs_target_use_compile_profiles`).
- **Run-time environment**: the DLLs of each target per configuration, in the Visual Studio debugger and, on Windows,
  in `cs-env.bat` / `cs-env.ps1` for the whole build; `cs_target_runtime_environment` for what CMake cannot know.
- **Checks and troubleshooting**: `cs_target_check_installed_headers`; `cs_print_target`, `cs_print_project`; the
  messages of CMake's log levels (`--log-level=VERBOSE|DEBUG`, `--log-context`).
- **Presets** (`csv1`): Linux (Ubuntu 22.04 to 26.04, x64 and arm64, GCC and Clang), Windows (MSVC and clang-cl, Visual
  Studio and Ninja), macOS (Apple Clang, Ninja and Xcode); configure, build, test and workflow presets; workspace
  layouts `sibling`, `standalone`, `env`.
- **Formatting**: the gersemi configuration and the signatures of the `cs_*` commands for the projects.
