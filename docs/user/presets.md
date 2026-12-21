# Presets

csCMake ships CMake presets for every supported platform, compiler and generator. A project includes them all and
chooses where its workspace and csCMake are (its *layout*); the presets then set the compiler, the generator, the build
and install folders and the search paths.

## Including the presets

`CMakePresets.json`, at the root of the project:

```json
{
    "version": 10,
    "include": ["${sourceParentDir}/csCMake/presets/csv1/cs-presets-all.json"]
}
```

The csCMake presets include `csCMakeProjectSetup.json` from the same folder: it chooses the layout (below). The path of
the first include depends on the layout too: `${sourceParentDir}/csCMake/...` for the `src` layouts (csCMake beside
the project), `${sourceDir}/_csw/src/csCMake/...` for the `standalone` ones, `$penv{CSCMAKE_ROOT}/...` for the `env`
ones.

## Preset names

```text
csv1-<os>-<os version>-<arch>-<machine>-<compiler>-<compiler version>-<generator>
```

| Part | Values |
|---|---|
| `<os>-<os version>` | `linux-ubuntu22.04`, `linux-ubuntu24.04`, `linux-ubuntu26.04`, `windows-v10`, `macos-macos15`, `macos-macos26` |
| `<arch>` | `x64`, `arm64` |
| `<machine>` | `generic` (the baseline: runs on every machine of the architecture); `orin` (`linux-ubuntu22.04` / `linux-ubuntu24.04`, `arm64`: NVIDIA Jetson Orin, JetPack 6 / 7.2) |
| `<compiler>` | `gcc`, `clang` (Linux); `msvc`, `msvcclang` (MSVC, MSVC + clang-cl); `appleclang` |
| `<compiler version>` | `default` (the one of the platform); with Ninja on Windows, the MSVC toolset: `msvc_2022_17`, `msvc_2026_18` |
| `<generator>` | `ninja`, `ninjamulticonfig`; `msvc2022`, `msvc2026` (Visual Studio); `xcode` |

The presets set no `CMAKE_OSX_DEPLOYMENT_TARGET` (the oldest macOS the binaries run on): a csCMake project declares
it in its `CMakeLists.txt`, `cs_macos_deployment_target(<version>)` before `project()`
([Dependencies](dependencies.md#macos-deployment-target)); a project without csCMake, in its setup
([below](#values-of-a-project-without-cscmake)).

A `generic` variant runs on every machine of its architecture ([The processors](#the-processors)).

An `orin` variant builds for the Jetson Orin (AGX, NX, Nano): `-mcpu=cortex-a78` for C and C++ (the Cortex-A78AE's
instruction set; gcc and clang of Ubuntu 22.04 do not know `cortex-a78ae`) and CUDA `sm_87`, as the initial values of
`CMAKE_<LANG>_FLAGS` and `CMAKE_CUDA_ARCHITECTURES` (the environment variables `CFLAGS`, `CXXFLAGS`, `CUDAARCHS` of the
preset). Its code runs on an Orin, or on an arm64 machine with the same instructions; the `generic` arm64 code runs on
an Orin too.

`cmake --list-presets` lists the ones of the current machine. From the name of a variant:

| Generator | Configure | Build, install, test (per configuration) | Workflow |
|---|---|---|---|
| multi-config (Ninja Multi-Config, Visual Studio, Xcode) | `<variant>` | `build-<variant>-<config>`, `install-<variant>-<config>`, `test-<variant>-<config>` | `workflow-<variant>-<config>`, and `-debug-release`, `-debug-release-relWithDebInfo-paranoid` |
| single-config (Ninja) | `<variant>-<config>` | `build-<variant>-<config>`, `install-...`, `test-...` | `workflow-<variant>-<config>` |

`<config>` is `debug`, `release`, `relWithDebInfo` or `paranoid`: use the ones of the configurations of the project
(see [Build configurations](build-configurations.md)). A workflow preset configures, then builds, installs and tests.

```bash
cmake --workflow --preset workflow-csv1-linux-ubuntu24.04-x64-generic-gcc-default-ninjamulticonfig-debug-release
```

### The processors

A `generic` x64 variant of Linux builds C and C++ with `-march=x86-64`, the baseline every x86-64 processor has. It is
explicit because a compiler may target newer processors by default: the gcc of Ubuntu 26.04 does when it comes from
the `amd64v3` packages (GitHub's runners have them), and its programs need AVX2. The other `generic` variants need no
flag: the default of their compilers is the baseline (Windows x64, arm64, macOS).

- **How**: the environment variables `CFLAGS` and `CXXFLAGS` of the preset, the initial values of
  `CMAKE_<LANG>_FLAGS`; the ones of your environment are kept, after `-march=x86-64`. CMake reads them at the first
  configure of a build folder only.
- **What it costs**: the compiler does not use AVX2 and FMA on its own, which matters in long vector computations (e.g.
  Eigen on large dense matrices). A library that chooses its code at run time (OpenCV, Qt) still uses them.
- **CUDA**: the host code of `.cu` files has the default of the host compiler. Where that is not the baseline, the
  project gives it to nvcc: `CMAKE_CUDA_FLAGS` with `-Xcompiler=-march=x86-64`.

**The whole program is built for the same processors.** The memory layout of Eigen's fixed-size types, and of the
classes that contain them, depends on these options: with AVX they are aligned to 32 bytes, without it to 16. An
application built with `-march=native` or `-mavx2` against libraries of a `generic` variant compiles and links, then
crashes or computes wrong values; so does the opposite.

`cs_initialize_project` checks it: with a `generic` x64 preset of Linux, the configure fails when the C++ compiler
targets more than the baseline with `CMAKE_CXX_FLAGS`:

```text
[csCMake] the preset is of a generic x64 machine (x86-64, every processor), the compiler targets newer ones
```

A build folder configured without the flag: delete it and configure again. An option of the environment or of the
project: remove it. To build for newer processors on purpose, rebuild **every** C++ library the program uses with the
same option, and turn the check off in the [project setup](#choosing-the-project-setup), whose values win over those of
csCMake (the check does not see the options of a single target, nor a project without csCMake):

```json
{
    "name": "cscmake-project-setup-linux",
    "hidden": true,
    "environment": {
        "CFLAGS": "-march=x86-64-v3",
        "CXXFLAGS": "-march=x86-64-v3",
        "CSCMAKE_INSTRUCTION_SET": ""
    }
}
```

### Quality checks

The Linux variants with Clang also have a workflow preset per quality check
([Quality targets](quality.md)), the same as the CI quality job runs:

| Workflow | Does | Needs in the project |
|---|---|---|
| `workflow-<variant>-tidy` | configure, build the target `tidy` (in Paranoid) | nothing (Paranoid, else Debug) |
| `workflow-<variant>-coverage` | configure, build the target `coverage` (builds, runs the tests, report) | `Coverage` in `DEFAULT_CONFIG` |
| `workflow-<variant>-sanitize` | configure, build Sanitize, run the tests | `Sanitize` in `DEFAULT_CONFIG` |

```bash
cmake --workflow --preset workflow-csv1-linux-ubuntu24.04-x64-generic-clang-default-ninjamulticonfig-tidy
```

Their build presets (`build-<variant>-tidy`, `build-<variant>-coverage`, `build-<variant>-sanitize`) and the test
preset `test-<variant>-sanitize` can be used alone, e.g. from the preset list of the editor. A configuration the
project does not list fails: with a single-config variant csCMake says so at configure; with Ninja Multi-Config CMake
does not know the configuration.

## Layouts

The layout says where the workspace (the folder of the build and install folders) and csCMake are, and how long the
build folder names are. A project includes one layout in its `csCMakeProjectSetup.json`:

```json
{
    "version": 10,
    "include": ["${sourceParentDir}/csCMake/presets/layout/src.json"]
}
```

| Layout | Workspace (`CSCMAKE_WORKSPACE_ROOT`) | csCMake (`CSCMAKE_ROOT`) | Build folder names |
|---|---|---|---|
| `src` | the parent of the project's parent folder (`<workspace>/src/<project>`) | beside the project, `<workspace>/src/csCMake` | long (variant id) |
| `src-short` | the parent of the project's parent folder (`<workspace>/src/<project>`) | beside the project, `<workspace>/src/csCMake` | short |
| `standalone` | `<project>/_csw` | `<workspace>/src/csCMake` | long |
| `standalone-short` | `<project>/_csw` | `<workspace>/src/csCMake` | short |
| `env` | environment variable `CSCMAKE_WORKSPACE_ROOT` | environment variable `CSCMAKE_ROOT` | long |
| `env-short` | environment variable `CSCMAKE_WORKSPACE_ROOT` | environment variable `CSCMAKE_ROOT` | short |

- `src`: the projects and csCMake side by side in the workspace's `src/` folder, the build and install folders in the
  workspace beside `src/`; the usual choice, and the workspace of csorchestrator 1.0, whose checkouts go in
  `<workspace>/src/<name>`.
- `standalone`: a self-contained project, with its own workspace inside it, in `<project>/_csw` (and its copy of
  csCMake in the workspace's `src/`, as in the `src` layout):
  the name is fixed by csCMake (the includes of the project's presets name it too); another place: `env`.
- `env`: the workspace and csCMake anywhere, e.g. set by a CI job or a shell profile.
- The short build folder names keep Visual Studio builds clear of the 260-character path limit of Windows.

## Choosing the project setup

`csCMakeProjectSetup.json`, next to `CMakePresets.json`, is the project setup: the csCMake presets include it by this
name and inherit the presets it defines. Choose the first level that covers what the project needs:

| Level | When | The setup of the project |
|---|---|---|
| 1. A layout | the usual case: say where the workspace and csCMake are | includes a layout |
| 2. Values for every variant | cache variables or environment values of the project, the same on every platform | includes `presets/csCMakeProjectSetup.json`, defines `cscmake-project-setup` |
| 3. Values per operating system | values that differ between Linux, Windows and macOS (e.g. the paths of a toolkit) | includes `presets/csCMakeProjectSetup-common.json`, defines `cscmake-project-setup` and the three OS presets |
| 4. Folders and search paths of the project | the build and install folders, `CMAKE_PREFIX_PATH`, elsewhere than in a csCMake workspace | as level 2 or 3, `cscmake-project-setup` without `cscmake-common-project-setup` |
| 5. No csCMake presets | the project chooses the generator, compiler and folders itself | no setup ([Without the presets](#without-the-presets)) |

Whatever the level, csCMake defines the presets of the variants (`cscmake-project-setup-<variant>`) and
`presets/csCMakeProjectSetup.json` the empty OS presets: a project defining one of them again next to them gets a
duplicate preset error. A preset can only inherit presets of its own file or of the files it includes, hence the
includes of each level.

### 1. A layout

The setup includes one of the layouts of the table above, and nothing else:

```json
{
    "version": 10,
    "include": ["${sourceParentDir}/csCMake/presets/layout/src.json"]
}
```

### 2. Values for every variant

The setup defines `cscmake-project-setup` itself, as a layout does: it inherits `cscmake-common-project-setup` (the
folders and search paths of the workspace), sets the environment values `CSCMAKE_WORKSPACE_ROOT`, `CSCMAKE_ROOT` and
`CSCMAKE_BUILD_SUB_DIR` (here those of the `src` layout; the files of `presets/layout/` have the others), and adds
the values of the project. They apply to every variant.

```json
{
    "version": 10,
    "include": ["${sourceParentDir}/csCMake/presets/csCMakeProjectSetup.json"],
    "configurePresets": [
        {
            "name": "cscmake-project-setup",
            "hidden": true,
            "inherits": "cscmake-common-project-setup",
            "environment": {
                "CSCMAKE_WORKSPACE_ROOT": "${sourceParentDir}/..",
                "CSCMAKE_ROOT": "${sourceParentDir}/csCMake",
                "CSCMAKE_BUILD_SUB_DIR": "$env{CSCMAKE_CSV1_SUB_DIR}"
            },
            "cacheVariables": {
                "BUILD_TESTS": "OFF",
                "BUILD_SHARED_LIBS": "ON"
            }
        }
    ]
}
```

### 3. Values per operating system

The configure preset of a variant also inherits the preset of its operating system, `cscmake-project-setup-linux`,
`cscmake-project-setup-windows` or `cscmake-project-setup-macos`, before `cscmake-project-setup`: its values win over
those of the setup, including `CMAKE_PREFIX_PATH` and the folders of `cscmake-common-project-setup`.
`presets/csCMakeProjectSetup.json` defines them empty. A project that sets values per operating system includes
`presets/csCMakeProjectSetup-common.json` instead, which has everything else, and defines the three of them, the empty
ones too:

```json
{
    "version": 10,
    "include": ["${sourceParentDir}/csCMake/presets/csCMakeProjectSetup-common.json"],
    "configurePresets": [
        {
            "name": "cscmake-project-setup",
            "hidden": true,
            "inherits": "cscmake-common-project-setup",
            "environment": {
                "CSCMAKE_WORKSPACE_ROOT": "${sourceParentDir}/..",
                "CSCMAKE_ROOT": "${sourceParentDir}/csCMake",
                "CSCMAKE_BUILD_SUB_DIR": "$env{CSCMAKE_CSV1_SUB_DIR}"
            }
        },
        {
            "name": "cscmake-project-setup-linux",
            "hidden": true,
            "cacheVariables": {"TOOLKIT_ROOT": "/opt/toolkit"}
        },
        {
            "name": "cscmake-project-setup-windows",
            "hidden": true,
            "cacheVariables": {"TOOLKIT_ROOT": "C:/Program Files/Toolkit"}
        },
        {
            "name": "cscmake-project-setup-macos",
            "hidden": true
        }
    ]
}
```

A value of the setup that only one operating system replaces goes in `cscmake-project-setup` and in that OS preset.

### Values of a project without csCMake

A project that does not use csCMake but is built with the presets (a fork of a third-party library) sets in its setup
what a csCMake project sets in its `CMakeLists.txt`. The macOS deployment target, at level 3: the value, and the
script of csCMake that records it in the installed package for the consumers (`CMAKE_PROJECT_INCLUDE`, a module found
in `CMAKE_MODULE_PATH`, run after every `project()`):

```json
{
    "name": "cscmake-project-setup-macos",
    "hidden": true,
    "cacheVariables": {
        "CMAKE_OSX_DEPLOYMENT_TARGET": "13.3",
        "CMAKE_PROJECT_INCLUDE": "modules/scripts/csRecordMacosDeploymentTarget"
    }
}
```

A csCMake project does not need it: `cs_macos_deployment_target` and `cs_initialize_project` do both.

### 4. Folders and search paths of the project

The presets of the variants still choose the host, generator and compiler, but `cscmake-project-setup` does not inherit
`cscmake-common-project-setup`: it sets the build and install folders and the search paths itself (and
`CSCMAKE_DEPLOY_DIR`, else the deployments go to the build folder). The variant presets
give their names in the environment: `CSCMAKE_CSV1_SUB_DIR` (the variant id), `CSCMAKE_CSV1_SUB_DIR_SHORT` (its short
form) and `CSCMAKE_CSV1_SINGLE_CONFIG_SUB_DIR` (the configuration of a single-config generator, empty otherwise: keep
it in `binaryDir`, or the configurations share one build folder). `CMAKE_MODULE_PATH` must contain csCMake for
`include(csCMake)`.

```json
{
    "version": 10,
    "include": ["${sourceParentDir}/csCMake/presets/csCMakeProjectSetup.json"],
    "configurePresets": [
        {
            "name": "cscmake-project-setup",
            "hidden": true,
            "binaryDir": "${sourceDir}/out/build/$env{CSCMAKE_CSV1_SUB_DIR}/$env{CSCMAKE_CSV1_SINGLE_CONFIG_SUB_DIR}",
            "installDir": "${sourceDir}/out/install/$env{CSCMAKE_CSV1_SUB_DIR}",
            "cacheVariables": {
                "CMAKE_MODULE_PATH": "${sourceParentDir}/csCMake",
                "CMAKE_PREFIX_PATH": "/opt/dependencies/$env{CSCMAKE_CSV1_SUB_DIR}"
            }
        }
    ]
}
```

The [folders](#folders) and [search paths](#search-paths) below are then those of the project: the other projects
of a csCMake workspace find its packages only if their search paths contain its install folder, and the
`CSCMAKE_{PREFIX,MODULE}_PATH_{HEAD,TAIL}` environment variables reach `cs_initialize_project` only if the setup passes
them as cache variables. With values per
operating system, include `presets/csCMakeProjectSetup-common.json` and define the OS presets as in level 3.

### 5. No csCMake presets

See [Without the presets](#without-the-presets).

## Folders

```text
$CSCMAKE_WORKSPACE_ROOT/build/<variant id or short form>/<project folder>/   build
$CSCMAKE_WORKSPACE_ROOT/install/<variant id>/<project folder>/               install prefix
$CSCMAKE_WORKSPACE_ROOT/deploy/<variant id>/<project folder>/                deployments (CSCMAKE_DEPLOY_DIR)
```

The deployments of a project (`cs_deployment`) go to `<name>-<config>` in its deploy folder, made by the install:
outside `CMAKE_PREFIX_PATH`, never found by `find_package`.

`CMAKE_PREFIX_PATH` contains `$CSCMAKE_WORKSPACE_ROOT/install/<variant id>` and
`$CSCMAKE_WORKSPACE_ROOT/libs/<variant id>` (third-party libraries built for the variant), so the projects of the
workspace find each other: `find_package(<name>)` looks in the folders whose name starts with `<name>`, hence **a
project folder is named like its package**.

## Search paths

| Variable | Meaning |
|---|---|
| `CSCMAKE_PREFIX_PATH_HEAD` / `CSCMAKE_PREFIX_PATH_TAIL` | paths added before / after `CMAKE_PREFIX_PATH` by `cs_initialize_project`: environment variables of the same name (passed by the presets), or `-D` |
| `CSCMAKE_MODULE_PATH_HEAD` / `CSCMAKE_MODULE_PATH_TAIL` | the same for `CMAKE_MODULE_PATH` |

`CMAKE_MODULE_PATH` contains csCMake: this is how `include(csCMake)` finds it.

## Without the presets

The presets are a convenience: a project configures without them by adding csCMake to `CMAKE_MODULE_PATH` and choosing
the generator, the compiler and `CMAKE_BUILD_TYPE` itself:

```bash
cmake -S myApp -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug -DCMAKE_MODULE_PATH=/path/to/csCMake
```
