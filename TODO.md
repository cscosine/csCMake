# TODO

The open work of csCMake: one line per item, by area. Done items are removed (the commit says what changed,
`CHANGELOG.md` what changed for the projects). The reasons behind the design: the documentation, "Design decisions".

## 1.0

- [ ] Validate the API on real projects: they use the rc1 release package (unpacked in the workspace, the sibling
  layout); a change of the API they need is a new release candidate.
- [ ] Delete the tags `v0.1.0` to `v0.4.0` (local and GitHub) and their GitHub Releases, once nothing uses them.
- [ ] Release `v1.0.0` when the release candidates need no change of the API.

## API

- [ ] Version header: a generated `<namespace>/version.h` from `project(VERSION)` (and the git hash), installed.
- [ ] Export header and symbol visibility: `generate_export_header`, hidden visibility by default for shared
  libraries, instead of `WINDOWS_EXPORT_ALL_SYMBOLS`.
- [ ] Test executables: GoogleTest / Catch2 with `gtest_discover_tests` / `catch_discover_tests` (IDEs list each test
  case); a helper (e.g. `cs_add_test_executable`) with labels, timeouts and, on Windows, the DLL `PATH` of the tests
  (`ENVIRONMENT_MODIFICATION` from `$<TARGET_RUNTIME_DLL_DIRS>`), so `ctest` and the test explorers run them outside
  Visual Studio.
- [ ] Documentation of the C++ projects: Doxygen (or Sphinx + Breathe) with a `cs_add_documentation` helper / `docs`
  target, a docs preset, published per release by CI.

## Runtime

- [ ] Deployments, plugins of the project itself (`cs_add_library(MODULE)`): installed in their `DESTINATION` with an
  install RPATH reaching `lib/` from there; today `PLUGINS` takes imported targets only.
- [ ] Qt image formats in deployments: `cs_deployment_qt_gui` ships the platforms, styles and OpenGL plugins only.
  An application that reads or shows JPEG or SVG through Qt (`QImage`, `QIcon`) needs the `imageformats` plugins
  (`qjpeg`, `qsvg`) and, for SVG icons, `iconengines/qsvgicon`: `cs_deployment_qt_jpg(<name>)` /
  `cs_deployment_qt_svg(<name>)` (or an `IMAGE_FORMATS` option of `cs_deployment_qt_gui`), in the same folders per
  system. Not needed yet (the applications use PNG icons and OpenCV images).
- [ ] Deployments in cross builds: the libraries of the sysroot are the system ones (today a warning, the binaries of
  the project only).
- [ ] Deployments on Windows, notes for the projects: OpenCV loads `opencv_videoio_ffmpeg*.dll` at run time and Qt
  its software OpenGL `opengl32sw.dll` (machines without GPU): shipped with `FILES` (or `PLUGINS` of their imported
  targets).
- [ ] Deployments on macOS: the `.app` bundles (`MACOSX_BUNDLE`), and checked on a project with Qt frameworks.
- [ ] Deployments, a user-guide page (and `docs/advanced/runtime-dependencies.md`).
- [ ] Windows build folder in ctest and VS Code: the tests and `launch.json` need the `PATH` of `cs-env.bat` (e.g.
  `ENVIRONMENT_MODIFICATION` on the tests, an `envFile` generated next to the scripts).
- [ ] MSVC ASan: the ASan runtime DLLs on the debugger `PATH` and in `cs-env.bat`.

## Compile profiles

Guiding constraint: a core library is stricter than an application, a sample or a tool; the tests and samples of a
project may be looser than its library.

- [ ] Per-target exceptions: `cs_target_exclude_compile_profiles(<target> <profile>...)` (vendored or generated code;
  a CUDA target kept out of the `Sanitize` configuration while the C++ targets of the project are instrumented: its
  `.cu` files already are not, the sanitizer options apply to C / C++ sources only); generated sources (Qt `moc` /
  `uic`) marked `SKIP_LINTING`. When a project needs it.
- [ ] Sanitizer options of a project's tests, documented in the guide with an example: `ASAN_OPTIONS` /
  `LSAN_OPTIONS` (a suppressions file, e.g. Qt's leaks at exit) and `protect_shadow_gap=0` for tests running CUDA
  kernels, set by the project on its tests (`set_tests_properties(... ENVIRONMENT ...)`). When a project needs it.
- [ ] More profiles: `cscmake_conformance` (MSVC `/Zc:preprocessor /utf-8 /permissive-`), `cscmake_hardening_release`
  (`-D_FORTIFY_SOURCE=3 -fstack-protector-strong -fcf-protection`, MSVC `/sdl /guard:cf`), `cscmake_sanitize_thread`,
  `cscmake_sanitize_undefined_fatal` (`-fno-sanitize-recover=all`); GCC coverage (`--coverage`, gcovr) in
  `cscmake_coverage`.
- [ ] Other analyzers, run like clang-tidy (a target over the compile database): cppcheck, IWYU; MSVC `/analyze`.
- [ ] Warnings from a nested csCMake project: its targets are not `SYSTEM` for the outer project, its headers trigger
  the outer project's warnings: mark them `SYSTEM` for the consumers.

## IDE

- [ ] IntelliSense: clangd on `compile_commands.json` (Ninja presets) or Microsoft C/C++ with CMake Tools as
  configuration provider (every generator): choose a default, document both; check Ninja Multi-Config.
- [ ] Compile a single file (CMake Tools "Compile Active File": Ninja and Makefiles only): document.
- [ ] Visual Studio "Open Folder" with `CMakePresets.json`: check the debugger environment (`launch.vs.json`), document.
- [ ] Build speed: a compiler cache (ccache / sccache as `CMAKE_CXX_COMPILER_LAUNCHER`, opt-in from a user preset or
  the environment), precompiled headers and unity builds documented.

## Presets and CI

- [ ] `src` the default layout, `sibling` / `sibling-short` removed (user, 2026-12-07): once every project builds
  its checkouts in `<workspace>/src/` (csorchestrator 1.0, each inner repository switching with its outer project);
  the docs, the tutorials, the smoke projects and the usage skill then show `src` (a breaking change: a major
  version).
- [ ] The workflow presets removed (user, 2026-12-09), in the same major version: csorchestrator 1.0 runs the
  configure / build / install / test presets one command each and never `cmake --workflow`; only 0.1.x uses them
  (`workflow-<variant>-<configs>`, the `-ALL` files, the quality checks' `workflow-<variant>-<check>`). The
  generator, the generated files, the tests and the docs lose them; the quality checks keep their configure / build /
  test presets.
- [ ] A CI generator following the registry (`presets/csv1/variants.json`): a selection of variants per project.
- [ ] Packaging of applications: CPack (archives, installers), with the deployment above. DEB: the `Depends` from
  `CPACK_DEBIAN_PACKAGE_SHLIBDEPS` (`dpkg-shlibdeps`), the shipped libraries private
  (`CPACK_DEBIAN_PACKAGE_SHLIBDEPS_PRIVATE_DIRS`).

## Smoke

- [ ] `cs_target_use_openmp` is not covered (it needs OpenMP on every runner).

## Documentation

- [ ] Presentation and adoption by small organisations (homepage, adoption and migration guides, comparison, slides,
  consumption without the workspace): the plan PLAN-cscmake-adoption in `cscosine/.github/plans/`.
- [ ] The docs zip opened offline shows the Mermaid diagrams as text (Mermaid is loaded from a CDN): ship Mermaid in
  the docs (and its licence on the Licences page) if offline diagrams are wanted.

## Project template

- [ ] A project template (copier): `CMakePresets.json`, `csCMakeProjectSetup.json`, the top `CMakeLists.txt`,
  pre-commit, `.clang-format`, `.clang-tidy` tiers, gersemi configuration (the `cs_*` signatures: cs-pre-commit-hooks), `.vscode` (extensions, settings, `launch.json` per platform), licence and its check, a
  CI stub; it pins a compatible csCMake version.
