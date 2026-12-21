# The sample of a library

A sample is a small application in the repository of a library: it shows how the library is used, and built alone,
against the installed package, it checks that the package can be used from outside (its headers, its targets, its
dependencies). One folder does both: the library adds it, for development, and it is a csCMake project of its own.

```text
myLib/
  CMakeLists.txt                 the library; its last line: add_subdirectory(sample)
  myLib/                         its sources
  sample/
    CMakeLists.txt               below
    CMakePresets.json            the presets of csCMake, for the sample built alone
    csCMakeProjectSetup.json     the layout: standalone
    main.cpp
```

## Its CMakeLists.txt

```cmake
cmake_minimum_required(VERSION 3.31)
include(csCMakeSetup)
cs_macos_deployment_target(14.4)
project(myLibSample VERSION 1.0.0 LANGUAGES CXX)

if(PROJECT_IS_TOP_LEVEL)
  include(csCMake)
  cs_initialize_project(NAMESPACE myLibSample CXX_STANDARD 17 DEFAULT_CONFIG Release)
endif()

cs_add_executable(myLibSample)
if(NOT TARGET myLib::myLib)
  cs_find_package(myLibSample PRIVATE myLib REQUIRED CONFIG)
endif()
cs_target_sources(myLibSample PRIVATE main.cpp)
cs_target_link_libraries(myLibSample PRIVATE myLib::myLib)

cs_deployment(sample TARGETS myLibSample)
```

- **`PROJECT_IS_TOP_LEVEL`** is CMake's, set by `project()`: true when the sample is built alone. Added by the library,
  the sample belongs to the library's project: with a `cs_initialize_project` of its own, its package would be installed
  with the library's.
- **`NOT TARGET myLib::myLib`**: in the library, the target is there; alone, it comes from the package. The library
  creates it with the name its package gives it: `cs_add_library(myLib::myLib ALIAS myLib)`.
- **`cs_macos_deployment_target`**: at least the value of the library; added by the library, checked against it.
- **`cs_deployment`** makes the [folder that runs on another machine](getting-started.md#ship-the-application).

## Built alone

The sample has the [layout](presets.md#layouts) `standalone`: its workspace is its `_csw` folder.

`CMakePresets.json`:

```json
{ "version": 10, "include": ["${sourceDir}/_csw/src/csCMake/presets/csv1/cs-presets-all.json"] }
```

`csCMakeProjectSetup.json`:

```json
{ "version": 10, "include": ["${sourceDir}/_csw/src/csCMake/presets/layout/standalone.json"] }
```

Copy the folder out of the library, so that nothing of the library is found by chance, and fill its workspace:

```text
sample/_csw/
  src/csCMake/                   csCMake
  libs/<variant>/myLib/          the installed package of the library, and one folder for each of its dependencies
```

Then configure and install it as any project:

```bash
cmake --preset csv1-linux-ubuntu24.04-x64-generic-gcc-default-ninja-release
cmake --build --preset install-csv1-linux-ubuntu24.04-x64-generic-gcc-default-ninja-release
```

Its deployment is in `_csw/deploy/<variant>/sample/sample-Release/`.

A sample that needs more than its library does (e.g. Qt for its windows) is built alone only: added by the library, it
would make the library need it.
