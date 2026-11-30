# Quality targets

csCMake adds targets that check a project beyond its build, the same way in every project, locally and in CI.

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
