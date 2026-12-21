# Quality targets

csCMake adds targets that check a project beyond its build, the same way in every project, locally and in CI:
`tidy` (static analysis) and `coverage` (the coverage of the tests); with the `Sanitize` configuration, the tests run
under AddressSanitizer and UndefinedBehaviorSanitizer. On Linux with Clang each has a workflow preset
([Presets](presets.md#quality-checks)): `workflow-<variant>-tidy`, `-coverage`, `-sanitize`.

## In CI

At configure, csCMake writes `<build>/cscmake-checks.json`: the checks the build runs, from the project's own
declaration, each with its configuration. The CI quality job reads it and runs the workflow preset of each; a check
not listed is shown as not enabled.

```json
{
  "version": 1,
  "checks": {
    "tidy": {"configuration": "Paranoid"},
    "coverage": {"configuration": "Coverage"},
    "sanitize": {"configuration": "Sanitize"}
  }
}
```

`tidy` is there whenever the build has a compile database; `coverage` with the `Coverage` configuration and Clang;
`sanitize` with the `Sanitize` configuration and GCC or Clang.

## Tidy

Every build with a compile database (the Ninja generators: csCMake turns `CMAKE_EXPORT_COMPILE_COMMANDS` on; Makefiles
when the project does) has the target `tidy`:

```bash
cmake --build <build> --target tidy
```

It runs clang-tidy, with the checks of the project's `.clang-tidy`, on every C and C++ source of the csCMake targets,
in one configuration: `Paranoid` when the build has it (the most asserts compiled, so clang-tidy sees the code inside
them), else `Debug`; with a single-config generator the configuration of the build. One command per file: the build
tool runs them in parallel, and reruns only the files that changed, or whose headers, compile command or `.clang-tidy`
changed. Nothing needs to be built first.

**Errors and warnings follow the level of checks** ([Compile profiles](compile-profiles.md#levels-of-checks)), as the
compiler warnings do: one list of checks, the level decides which findings are errors.

| Level of the target | Errors | Warnings |
|---|---|---|
| `cscmake_checks_none` | not analysed | |
| `cscmake_checks_basic` | T1: the bugs (`clang-analyzer-core.*`, `bugprone-use-after-move`, ...) | the other checks |
| `cscmake_checks_standard` | T1, T2: likely bugs, costs, ownership, naming (`bugprone-*`, `performance-*`, `readability-identifier-naming`, ...) | the other checks |
| `cscmake_checks_strict` | every check | |

The sets are those of the cscosine C++ rules (cs-cpp-rules, `references/levels.md`); a project never writes
`WarningsAsErrors` in its `.clang-tidy`.

**A header takes the level of the target that owns it**: the target listing it (`cs_target_sources`), else the target
of the deepest folder holding it. A finding in a header of a `strict` library is an error also when clang-tidy sees it
from the files of the library's `standard` tests. Each finding is reported once, however many files include it.

**The report**: the findings printed as compiler messages (`file:line:column: error: ... [check] (target: level)`,
clickable in an IDE), in `<build>/tidy/findings.txt` and `summary.md`; the target fails on an error. Left out: files in
the build folder, files no target owns, targets at level `none`, and the compiler's own warnings
(`clang-diagnostic-*`: the build reports them); a file clang-tidy cannot compile is an error.

**Which clang-tidy**: the one of the project's `.venv` (the cs-project-template pins one version: the same findings
locally and in CI), else the one of the system; 17 or newer. Its path is the cache variable `CSCMAKE_CLANG_TIDY`
(delete the entry after creating the `.venv`). Without one the target fails with a message. The OpenMP header of the
compiler is given to clang-tidy (the PyPI clang-tidy has none).

**Not available** with the Visual Studio and Xcode generators (no compile database). In the editor, clangd shows the
same findings while typing.

## Coverage

With the `Coverage` configuration in the build ([Build configurations](build-configurations.md#the-configurations-of-cscmake))
the build has the target `coverage`, built in that configuration:

```bash
cmake --build <build> --config Coverage --target coverage            # Ninja Multi-Config
cmake --build <build> --target coverage                              # single-config, CMAKE_BUILD_TYPE=Coverage
```

`coverage`:

1. builds the targets of the build in Coverage (instrumented with Clang's source-based coverage);
2. runs the tests (ctest), each test process writing its profile in `<build>/coverage/profiles`; a failing test fails
   the target;
3. merges the profiles (`llvm-profdata`) and writes the report of `llvm-cov` in `<build>/coverage`:
   `html/index.html`, `coverage.lcov` (for other tools), `summary.json` and `summary.md` (lines and branches, the
   minimum); prints the table per file;
4. compares the line and branch coverage with the minimum of the project, and fails when one is lower.

**What is reported**: the files in the folders of the csCMake projects of the build, but the build folder and the
tests: the sources of the executables the tests run (ctest), and their folder when no library is defined in it (a
`tests/` folder with its own `CMakeLists.txt` is left out whole). Dependencies are outside the project and never
reported. An application's own sources are reported when its tests are separate executables.

**The minimum** is part of the project declaration, in percent; default 0, the report only:

```cmake
cs_initialize_project(
  NAMESPACE myLib
  ...
  DEFAULT_CONFIG Debug Release Paranoid Coverage
  COVERAGE_MINIMUM_LINES 95
  COVERAGE_MINIMUM_BRANCHES 90)
```

The coverage is rounded down to 0.01 % before the comparison. A project raises its minimum when its tests cover more
(the report shows the values reached); those of the first csCMake project of the build apply.

**Compiler**: Clang or AppleClang with the GNU command line (Linux, macOS), with the `llvm-cov` and `llvm-profdata` of
the same version: next to the compiler (its real path), else `llvm-cov-<major>`; AppleClang: `xcrun`. Their paths are
the cache variables `CSCMAKE_LLVM_COV`, `CSCMAKE_LLVM_PROFDATA`. With another compiler, or in another configuration,
the target fails with a message.

**Templates**: coverage counts each template instantiation, so a template no test instantiates is not in the report
(rather than 0 %). Code inside the asserts' macros counts as the line of the macro: `llvm-cov show -show-expansions`
shows it.

## Sanitize

The `Sanitize` configuration builds the tests with AddressSanitizer and UndefinedBehaviorSanitizer; `ctest` runs them.

**Random crashes on a local Linux machine**: with an old Clang on a recent kernel (seen with Clang 14 of Ubuntu 22.04 on
kernel 6.8), the programs end at random with a `SegFault` at their start, different tests each time, with no report of
the sanitizer. It is not a bug of the code: the kernel randomises the addresses more (`vm.mmap_rnd_bits` 32) than the
AddressSanitizer of that compiler supports. Run the tests without the randomisation:

```bash
setarch -R ctest --preset test-<variant>-sanitize
```

With `ctest` from a snap this has no effect (`readlink -f "$(which ctest)"` says `snapd`): use another one, e.g. of
`pip install cmake` in a virtual environment, or run each program of `<build>/bin/Sanitize` with `setarch -R`. A test
that still fails, or a failure with a report (`ERROR: AddressSanitizer`, `runtime error`), is a bug of the code.
