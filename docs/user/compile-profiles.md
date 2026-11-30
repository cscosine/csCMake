# Compile profiles

A compile profile is a named set of compile options, definitions and link options, each under conditions on the
build. A project chooses which profiles every target gets, and adds more for some targets.

## Rules

A profile is made of rules, added with `cs_add_compile_profile_rule`; the first rule creates it:

```cmake
cs_add_compile_profile_rule(
  PROFILE myApp_checks
  CONFIGS Debug                     # build configurations
  COMPILERS GNU Clang               # CMAKE_CXX_COMPILER_ID
  FRONTENDS GNU                     # command-line style: GNU, or MSVC (cl, clang-cl)
  PLATFORMS Linux                   # CMAKE_SYSTEM_NAME
  LANGUAGES C CXX                   # source languages of the compile options and definitions (default: CXX)
  COMPILE_OPTIONS -fno-inline
  COMPILE_DEFINITIONS MY_CHECKS=1
  LINK_OPTIONS ...
  PROFILES cscmake_sanitize_undefined)   # other profiles, under the same conditions
```

Every condition is optional: a rule without conditions always applies. The conditions of a rule also apply to the
profiles it includes with `PROFILES`. A profile can have any number of rules, e.g. one per compiler.

The compile options and definitions of a rule go to the C++ sources of the target; `LANGUAGES C CXX` also to its C
sources, for options valid in C (a C++-only option such as `-Wold-style-cast` makes the C compiler warn). The shipped
profiles do that: their C-compatible options apply to C sources too. Visual Studio and Xcode cannot give the files of
one target different options per language: they apply the C++ ones to every file of a target with C++ sources.

## Which targets get which profiles

When the project is finalized, csCMake applies to each target:

1. `cscmake_configurations`, the rules of csCMake's `Paranoid`, `Coverage` and `Sanitize`, when the build has one of
   them (also with `NONE`: they define the configuration);
2. the default profiles of the project: `DEFAULT_COMPILE_PROFILES` of `cs_initialize_project` (`cscmake_checks_basic`
   when not given, `NONE` for none);
3. the profiles given to `cs_target_use_compile_profiles`:

```cmake
cs_initialize_project(... DEFAULT_COMPILE_PROFILES cscmake_checks_strict)
cs_target_use_compile_profiles(core myApp_checks)
```

The default profiles are the directory variable `CSCMAKE_DEFAULT_COMPILE_PROFILES`: a sub-folder (tests,
samples) can set its own before creating its targets.

- Compile options and definitions are private to the target: the consumers of the target never get them.
- The link options of static and object libraries are also part of their interface (e.g. the sanitizer runtime: the
  executable linking the library must link it too).
- INTERFACE libraries get nothing: they compile nothing.

## Profiles shipped with csCMake

| Profile | Contents |
|---|---|
| `cscmake_checks_none` | the basic options of the compiler only (MSVC: `/MP` parallel compilation, `/Zc:__cplusplus`): the level of code that is not to be changed |
| `cscmake_checks_basic` | the basic options; the warnings below; errors: the bugs and time sinks (E1). The default of every project |
| `cscmake_checks_standard` | the basic options; the warnings below; errors: E1 and the likely bugs (E2) |
| `cscmake_checks_strict` | the basic options; the warnings below; errors: every warning (`-Werror` / `/WX`), but those depending on the optimizer |
| `cscmake_sanitize_undefined` | UndefinedBehaviorSanitizer (GCC, Clang, AppleClang on Linux and macOS) |
| `cscmake_sanitize_address` | AddressSanitizer (GCC, Clang, AppleClang on Linux and macOS; MSVC `/fsanitize=address`) |
| `cscmake_hardening_fast` | cheap standard library checks, usable in release builds |
| `cscmake_hardening_debug` | every standard library check, expensive, for test configurations |
| `cscmake_coverage` | Clang source-based coverage (`-fprofile-instr-generate -fcoverage-mapping`; Clang, AppleClang) |
| `cscmake_configurations` | the rules of the configurations of csCMake: Paranoid every standard library check, Coverage `cscmake_coverage`, Sanitize the two sanitizers (Coverage and Sanitize also get Paranoid's); every target of csCMake gets it when the build has one of them |

## Levels of checks

The `cscmake_checks_*` profiles are levels: from `basic` up, each one turns on **the same warnings**, and makes more of
them **errors**. The warnings left at a level are what the next one asks, so a project sees how far it is from it.

| Level | For | Errors | Warnings |
|---|---|---|---|
| `cscmake_checks_none` | code that is not to be changed (a third-party library built with csCMake) | | |
| `cscmake_checks_basic` | everything, experiments and quick tools included: the default | E1 | E2, E3 |
| `cscmake_checks_standard` | applications, the tests of a library | E1, E2 | E3 |
| `cscmake_checks_strict` | libraries with a stable API | E1, E2, E3 | the optimizer-dependent ones |

A project chooses its level with `DEFAULT_COMPILE_PROFILES`; a folder (tests, samples) chooses its own with
`CSCMAKE_DEFAULT_COMPILE_PROFILES`; `cs_target_use_compile_profiles` raises one target. A target with two levels gets
the stricter one. A project of code it does not want to change (e.g. a third-party library built with csCMake) declares
`DEFAULT_COMPILE_PROFILES cscmake_checks_none`: the basic options of the compiler, no checks, the level written down
(for the people and the agents reviewing the code). `NONE` gives a target no profile at all.

**E1, errors from `basic`**: bugs and time sinks that never get in the way of quick coding. Unused and uninitialized
variables are not among them: code commented out while trying something still builds.

| Check | GCC / Clang / AppleClang | MSVC (`cl`) |
|---|---|---|
| every path of a non-void function returns | `-Werror=return-type` | `/we4715` |
| data members initialized in declaration order | `-Werror=reorder` | `/we5038` |
| `delete` through a base class without a virtual destructor | `-Werror=delete-non-virtual-dtor` | |
| address of a local variable returned | GCC `-Werror=return-local-addr`, Clang `-Werror=return-stack-address` | `/we4172` |
| non-literal `printf` format | `-Werror=format-security` | |
| an overriding function says `override` (or `final`) | `-Werror=suggest-override` | |
| shadowed names (GCC: also a constructor parameter named as a data member) | `-Werror=shadow` | `/we4456 /we4457 /we4458 /we4459` |
| unsequenced modification (`i = i++`) | GCC `-Werror=sequence-point`, Clang `-Werror=unsequenced` | |

**E2, errors from `standard`**: likely bugs.

| Check | GCC / Clang / AppleClang | MSVC (`cl`) |
|---|---|---|
| read of an uninitialized variable | `-Werror=uninitialized` (GCC `-Wmaybe-uninitialized`: a warning) | `/we4700 /we4701` |
| implicit fallthrough in a switch | `-Werror=implicit-fallthrough` | |
| virtual functions without a virtual destructor, function hiding a virtual one | `-Werror=non-virtual-dtor -Werror=overloaded-virtual` | `/we4265 /we4263 /we4264` |
| format strings | `-Werror=format -Werror=format-nonliteral` | |
| undefined macro in `#if` | `-Werror=undef` | |
| suspicious code | `-Werror=cast-align`; GCC `-Werror=logical-op -Werror=duplicated-cond -Werror=duplicated-branches`; Clang `-Werror=comma` | `/we4062 /we4296 /we4905 /we4906 /we4928 /we4640 /we4287 /we4289 /we4545 /we4546 /we4547 /we4549 /we4555 /we4619` |

**E3, errors in `strict`**: every other warning, that is:

| Check | GCC / Clang / AppleClang | MSVC (`cl`) |
|---|---|---|
| warning level, standard C++ only | `-Wall -Wextra -Wpedantic` | `/W4 /permissive-` (also clang-cl) |
| narrowing and sign conversions, `float` promoted to `double` | `-Wconversion -Wsign-conversion -Wdouble-promotion` | `/w14242 /w14254 /w14826` |
| old-style casts, `0` / `NULL` as pointer, a cast dropping `const` | `-Wold-style-cast -Wzero-as-null-pointer-constant -Wcast-qual` | |
| exact `==` on floating point | `-Wfloat-equal` | |
| unused names | `-Wunused` | (`/W4`) |
| stray `;`, redundant or missing declarations | `-Wextra-semi -Wredundant-decls -Wmissing-declarations`; Clang `-Wextra-semi-stmt` | |
| other | `-Winit-self`; GCC `-Wmisleading-indentation -Wstrict-null-sentinel`; Clang `-Wunreachable-code` | |
| Doxygen comments that do not match the code (a `@param` naming no parameter, one `@param` for two names, ...) | Clang, AppleClang, clang-cl: `-Wdocumentation` (GCC has no such check) | |
| C++98 compatibility (off) | Clang, AppleClang, clang-cl: `-Wno-c++98-compat -Wno-c++98-compat-pedantic` | |
| C++20 extensions (off) | | clang-cl: `-Wno-c++20-extensions` |

Never errors: GCC's warnings that depend on the optimizer, `-Warray-bounds`, `-Wstringop-overflow` and
`-Wmaybe-uninitialized`, which report false positives in header code inlined at `-O2` (e.g. Eigen). clang-cl gets the
MSVC warning level and `/WX` in `strict`, no E1 / E2 errors.

Null pointer dereferences are not a warning: GCC's `-Wnull-dereference` reports false positives in optimized code
inlined from header libraries (e.g. Eigen). They are found at run time by `cscmake_sanitize_undefined` and statically by
clang-tidy (the `clang-analyzer-core.NullDereference` check).

To see every warning of a level at once, without stopping at the first file that fails, build with keep-going:
`cmake --build --preset <preset> -- -k 0` (Ninja).

A project adds its own checks with more rules on its own profile, and silences one with a rule adding `-Wno-...` /
`/wd....`.

## Standard library checks (hardening)

The standard library can check many of its preconditions at run time: `v[i]` out of range, `front()` of an empty
container, an empty `optional` dereferenced, ... Without the checks these are undefined behaviour; with them, the
program stops at the faulty call.

| Profile | libstdc++ (GCC; Clang on Linux) | libc++ (Clang on macOS) |
|---|---|---|
| `cscmake_hardening_fast` | `_GLIBCXX_ASSERTIONS` | `_LIBCPP_HARDENING_MODE_FAST`: the cheap checks, usable in production |
| `cscmake_hardening_debug` | `_GLIBCXX_ASSERTIONS` | `_LIBCPP_HARDENING_MODE_DEBUG`: every check, expensive |

The MSVC standard library has them in its Debug runtime. They change the behaviour of a program with such a bug, so no
level has them; csCMake's `Paranoid`, `Coverage` and `Sanitize` configurations have every check
([Build configurations](build-configurations.md#the-configurations-of-cscmake)). For the others a project chooses, e.g.
every check while developing and the cheap ones in what it ships, Release and RelWithDebInfo alike (so that
RelWithDebInfo profiles and debugs the code of Release):

```cmake
cs_add_compile_profile_rule(PROFILE myApp_checks CONFIGS Debug PROFILES cscmake_hardening_debug)
cs_add_compile_profile_rule(PROFILE myApp_checks CONFIGS Release RelWithDebInfo PROFILES cscmake_hardening_fast)
cs_initialize_project(... DEFAULT_COMPILE_PROFILES cscmake_checks_basic myApp_checks)
```

With Xcode, its setting `CLANG_CXX_STANDARD_LIBRARY_HARDENING` defines `_LIBCPP_HARDENING_MODE` too: in the targets
with a hardening profile, the definition of the profile wins; the other targets keep the Xcode setting.

## Recipe: a policy per kind of project

Besides its level of checks, a project chooses its runtime checks: a core library used by everything is checked hard,
an application less. A project defines its own profile and makes it the default:

```cmake
# core library: strict checks, every standard library check while developing, the cheap ones when shipped (the
# configurations Paranoid and Sanitize of csCMake add every check and the sanitizers)
cs_add_compile_profile_rule(PROFILE myCore_policy PROFILES cscmake_checks_strict)
cs_add_compile_profile_rule(PROFILE myCore_policy CONFIGS Debug PROFILES cscmake_hardening_debug)
cs_add_compile_profile_rule(PROFILE myCore_policy CONFIGS Release RelWithDebInfo PROFILES cscmake_hardening_fast)

# application: standard checks, standard library checks in Debug
cs_add_compile_profile_rule(PROFILE myApp_policy PROFILES cscmake_checks_standard)
cs_add_compile_profile_rule(PROFILE myApp_policy CONFIGS Debug PROFILES cscmake_hardening_debug)

cs_initialize_project(... DEFAULT_CONFIG Debug Release RelWithDebInfo Paranoid Sanitize
                      DEFAULT_COMPILE_PROFILES myCore_policy)
```

Inside one project, tests and samples can be looser than the library: their folder sets
`CSCMAKE_DEFAULT_COMPILE_PROFILES` before creating its targets:

```cmake
# tests/CMakeLists.txt
set(CSCMAKE_DEFAULT_COMPILE_PROFILES cscmake_checks_standard)
```

The policies depend on the kind of project, so these are recipes to copy and adapt rather than profiles shipped with
csCMake.
