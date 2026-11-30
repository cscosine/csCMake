#.rst:
# csCompileProfilesShipped
# ------------------------
#
# The compile profiles shipped with csCMake, defined with :command:`cs_add_compile_profile_rule` when csCMake is
# included (:doc:`csCompileProfiles`). Their options apply to C++ sources, and to C sources where they are valid in C
# (warnings, warnings as errors, sanitizers, ``/MP``); the C++-only ones (``-Wold-style-cast``, ``/permissive-``,
# the standard library hardening, ...) not.
#
# ``cscmake_checks_none``, ``cscmake_checks_basic``, ``cscmake_checks_standard``, ``cscmake_checks_strict``
#   The levels of checks; a project names one in ``DEFAULT_COMPILE_PROFILES`` of :command:`cs_initialize_project`
#   (``cscmake_checks_basic`` by default). Every level has the basic options of the compiler, MSVC: ``/MP`` (parallel
#   compilation), ``/Zc:__cplusplus``. ``none`` has nothing else: the level of code that is not to be changed (e.g. a
#   third-party library built with csCMake). The other levels each turn on the same warnings, a high warning level
#   with the same essential checks on every compiler, and make some of them errors: ``basic`` the bugs and time sinks
#   that never get in the way of quick coding (a missing ``return``, initialization order, shadowed names, a missing
#   ``override``, ...), ``standard`` also the likely bugs (uninitialized variables, implicit fallthrough, ...),
#   ``strict`` every warning (``-Werror`` / ``/WX``) but those depending on the optimizer (GCC ``-Warray-bounds``,
#   ``-Wstringop-overflow``, ``-Wmaybe-uninitialized``). The warnings left at a level show what the next one asks.
#   clang-cl: the warnings, and ``/WX`` in ``strict``.
#   Clang, AppleClang (also clang-cl): ``-Wdocumentation`` (Doxygen comments that do not match the code: an error in
#   ``strict``); the C++98 compatibility warnings off; clang-cl: the C++20 extensions
#   warnings off.
#
# ``cscmake_sanitize_undefined``, ``cscmake_sanitize_address``
#   UndefinedBehaviorSanitizer, AddressSanitizer (GCC, Clang, AppleClang on Linux and macOS; AddressSanitizer also
#   MSVC).
#
# ``cscmake_hardening_fast``
#   The cheap standard library checks, usable in release builds: ``_GLIBCXX_ASSERTIONS`` (libstdc++),
#   ``_LIBCPP_HARDENING_MODE_FAST`` (libc++).
#
# ``cscmake_hardening_debug``
#   Every standard library check, expensive, for test configurations: ``_GLIBCXX_ASSERTIONS``,
#   ``_LIBCPP_HARDENING_MODE_DEBUG``.
#
# ``cscmake_coverage``
#   Clang source-based coverage (``-fprofile-instr-generate -fcoverage-mapping``, compile and link): Clang and
#   AppleClang with the GNU command line; nothing with other compilers.
#
# ``cscmake_configurations``
#   The rules of the configurations defined by csCMake, given to every target of csCMake (before its default profiles)
#   when the build has one of them: Paranoid ``cscmake_hardening_debug`` (Coverage and Sanitize too: they are based on
#   Paranoid), Coverage ``cscmake_coverage``, Sanitize ``cscmake_sanitize_address`` and ``cscmake_sanitize_undefined``
#   (GNU command line: GCC, Clang, AppleClang on Linux and macOS).

include_guard(GLOBAL)
include(modules/csCompileProfiles)

# The compile profiles shipped with csCMake (README: "Compile profiles").
function(_cs_add_cscmake_compile_profiles)
  _cs_add_cscmake_checks_profiles()

  # sanitizers (compile and link)
  cs_add_compile_profile_rule(
    PROFILE cscmake_sanitize_undefined
    FRONTENDS GNU
    PLATFORMS Linux Darwin LANGUAGES C CXX
    COMPILE_OPTIONS -fsanitize=undefined
    LINK_OPTIONS -fsanitize=undefined
  )
  cs_add_compile_profile_rule(
    PROFILE cscmake_sanitize_address
    FRONTENDS GNU
    PLATFORMS Linux Darwin LANGUAGES C CXX
    COMPILE_OPTIONS -fsanitize=address -fno-omit-frame-pointer
    LINK_OPTIONS -fsanitize=address
  )
  cs_add_compile_profile_rule(
    PROFILE cscmake_sanitize_address
    COMPILERS MSVC LANGUAGES C CXX
    COMPILE_OPTIONS /fsanitize=address
  )

  # Clang source-based coverage
  cs_add_compile_profile_rule(
    PROFILE cscmake_coverage
    COMPILERS Clang AppleClang
    FRONTENDS GNU LANGUAGES C CXX
    COMPILE_OPTIONS -fprofile-instr-generate -fcoverage-mapping
    LINK_OPTIONS -fprofile-instr-generate
  )

  # checks of the standard library, libstdc++ and libc++ (each one ignores the other definition): the cheap ones (usable
  # in release builds) and all of them (libc++ debug mode, expensive: for test configurations); MSVC STL: the Debug
  # runtime has them. Xcode defines _LIBCPP_HARDENING_MODE too (its setting CLANG_CXX_STANDARD_LIBRARY_HARDENING),
  # before the definitions of the target: the one of the profile wins, without the macro-redefined warning
  set(hardening_options "")
  if(CMAKE_GENERATOR STREQUAL "Xcode")
    set(hardening_options -Wno-macro-redefined)
  endif()
  cs_add_compile_profile_rule(
    PROFILE cscmake_hardening_fast
    FRONTENDS GNU
    COMPILE_OPTIONS ${hardening_options}
    COMPILE_DEFINITIONS _GLIBCXX_ASSERTIONS _LIBCPP_HARDENING_MODE=_LIBCPP_HARDENING_MODE_FAST
  )
  cs_add_compile_profile_rule(
    PROFILE cscmake_hardening_debug
    FRONTENDS GNU
    COMPILE_OPTIONS ${hardening_options}
    COMPILE_DEFINITIONS _GLIBCXX_ASSERTIONS _LIBCPP_HARDENING_MODE=_LIBCPP_HARDENING_MODE_DEBUG
  )

  # the configurations of csCMake (Coverage and Sanitize are based on Paranoid: they get its rules too); one purpose
  # each, never coverage and sanitizers together
  cs_add_compile_profile_rule(PROFILE cscmake_configurations CONFIGS Paranoid PROFILES cscmake_hardening_debug)
  cs_add_compile_profile_rule(PROFILE cscmake_configurations CONFIGS Coverage PROFILES cscmake_coverage)
  cs_add_compile_profile_rule(
    PROFILE cscmake_configurations
    CONFIGS Sanitize
    FRONTENDS GNU
    PROFILES cscmake_sanitize_address cscmake_sanitize_undefined
  )
endfunction()

# The levels of checks: cscmake_checks_none, cscmake_checks_basic, cscmake_checks_standard, cscmake_checks_strict. Each
# has the basic options of the compiler; none nothing else (the level of code not to be changed); the others turn on the
# same warnings (_cs_add_cscmake_warnings) and make some of them errors: basic E1, standard E1 and E2, strict every one
# but those depending on the optimizer. No level turns an error of another level back into a warning (no -Wno-error=),
# but for -Wmaybe-uninitialized, a warning in every level: a target with two levels gets the stricter.
function(_cs_add_cscmake_checks_profiles)
  foreach(profile cscmake_checks_none cscmake_checks_basic cscmake_checks_standard cscmake_checks_strict)
    # MSVC: parallel compilation, the true value of __cplusplus
    cs_add_compile_profile_rule(PROFILE ${profile} COMPILERS MSVC LANGUAGES C CXX COMPILE_OPTIONS /MP)
    cs_add_compile_profile_rule(PROFILE ${profile} COMPILERS MSVC COMPILE_OPTIONS /Zc:__cplusplus)
  endforeach()
  foreach(profile cscmake_checks_basic cscmake_checks_standard cscmake_checks_strict)
    _cs_add_cscmake_warnings(${profile})
  endforeach()
  foreach(profile cscmake_checks_basic cscmake_checks_standard)
    _cs_add_cscmake_errors_basic(${profile})
  endforeach()
  _cs_add_cscmake_errors_standard(cscmake_checks_standard)

  # strict: every warning is an error, but those depending on the optimizer (false positives in header code inlined at
  # -O2, e.g. Eigen)
  cs_add_compile_profile_rule(PROFILE cscmake_checks_strict FRONTENDS GNU LANGUAGES C CXX COMPILE_OPTIONS -Werror)
  cs_add_compile_profile_rule(
    PROFILE cscmake_checks_strict
    COMPILERS GNU LANGUAGES C CXX
    COMPILE_OPTIONS -Wno-error=array-bounds -Wno-error=stringop-overflow -Wno-error=maybe-uninitialized
  )
  cs_add_compile_profile_rule(PROFILE cscmake_checks_strict FRONTENDS MSVC LANGUAGES C CXX COMPILE_OPTIONS /WX)
endfunction()

# The warnings of every level of checks, added to profile: a high warning level, the same essential checks on every
# compiler.
function(_cs_add_cscmake_warnings profile)
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    FRONTENDS GNU LANGUAGES C CXX
    COMPILE_OPTIONS
      -Wall
      -Wextra
      -Wpedantic
      -Wconversion
      -Wsign-conversion
      -Wshadow
      -Wfloat-equal
      -Winit-self
      -Wuninitialized
      -Wunused
      -Wimplicit-fallthrough
      -Wcast-align
      -Wcast-qual
      -Wformat=2
      -Wundef
      -Wredundant-decls
      -Wmissing-declarations
      -Wdouble-promotion
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    FRONTENDS GNU
    COMPILE_OPTIONS
      -Wnon-virtual-dtor
      -Woverloaded-virtual
      -Wsuggest-override
      -Wold-style-cast
      -Wreorder
      -Wzero-as-null-pointer-constant
      -Wextra-semi
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS GNU LANGUAGES C CXX
    COMPILE_OPTIONS -Wlogical-op -Wduplicated-cond -Wduplicated-branches -Wmisleading-indentation
  )
  cs_add_compile_profile_rule(PROFILE ${profile} COMPILERS GNU COMPILE_OPTIONS -Wstrict-null-sentinel)
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS Clang AppleClang
    FRONTENDS GNU LANGUAGES C CXX
    COMPILE_OPTIONS -Wcomma -Wunreachable-code -Wextra-semi-stmt
  )
  # Clang (also clang-cl): Doxygen comments that do not match the code (a @param naming no parameter, ...)
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS Clang AppleClang LANGUAGES C CXX
    COMPILE_OPTIONS -Wdocumentation
  )
  # Clang: C++98 compatibility warnings, noise in a project at C++11 or later (on with -Weverything, and with -Wall on
  # clang-cl, where it means -Weverything)
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS Clang AppleClang
    COMPILE_OPTIONS -Wno-c++98-compat -Wno-c++98-compat-pedantic
  )
  # clang-cl: C++20 extensions used by headers written for MSVC (e.g. an empty variadic macro argument), not reported by
  # MSVC itself
  cs_add_compile_profile_rule(PROFILE ${profile} COMPILERS Clang FRONTENDS MSVC COMPILE_OPTIONS -Wno-c++20-extensions)
  # MSVC and clang-cl (MSVC command line)
  cs_add_compile_profile_rule(PROFILE ${profile} FRONTENDS MSVC LANGUAGES C CXX COMPILE_OPTIONS /W4)
  cs_add_compile_profile_rule(PROFILE ${profile} FRONTENDS MSVC COMPILE_OPTIONS /permissive-)
  # MSVC: warnings off by default even at /W4, the counterparts of the GCC/Clang ones above
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS MSVC
    COMPILE_OPTIONS
      # data member initialization order (-Wreorder)
      /w15038
      # virtual functions and a non-virtual destructor (-Wnon-virtual-dtor)
      /w14265
      # member function hiding a virtual one (-Woverloaded-virtual)
      /w14263
      /w14264
      # string literal casts
      /w14905
      /w14906
      # illegal copy-initialization
      /w14928
      # thread-unsafe construction of a static local
      /w14640
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS MSVC LANGUAGES C CXX
    COMPILE_OPTIONS
      # narrowing and sign-extending conversions (-Wconversion, -Wsign-conversion)
      /w14242
      /w14254
      /w14826
      # enumerator not handled in a switch (-Wswitch)
      /w14062
      # expression always false
      /w14296
      # signed / unsigned mismatch in a comparison, a loop control variable used outside its loop
      /w14287
      /w14289
      # expressions without effect, a misused comma
      /w14545
      /w14546
      /w14547
      /w14549
      /w14555
      # unknown warning number in a #pragma warning
      /w14619
  )
endfunction()

# The errors of cscmake_checks_basic (E1), added to profile: bugs and time sinks that never get in the way of quick
# coding (unused and uninitialized variables are not among them).
function(_cs_add_cscmake_errors_basic profile)
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    FRONTENDS GNU LANGUAGES C CXX
    COMPILE_OPTIONS -Werror=return-type -Werror=format-security -Werror=shadow
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    FRONTENDS GNU
    COMPILE_OPTIONS -Werror=reorder -Werror=delete-non-virtual-dtor -Werror=suggest-override
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS GNU LANGUAGES C CXX
    COMPILE_OPTIONS -Werror=return-local-addr -Werror=sequence-point
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS Clang AppleClang
    FRONTENDS GNU LANGUAGES C CXX
    COMPILE_OPTIONS -Werror=return-stack-address -Werror=unsequenced
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS MSVC LANGUAGES C CXX
    COMPILE_OPTIONS
      # not every path returns a value
      /we4715
      # address of a local returned
      /we4172
      # shadowed names
      /we4456
      /we4457
      /we4458
      /we4459
  )
  cs_add_compile_profile_rule(PROFILE ${profile} COMPILERS MSVC COMPILE_OPTIONS /we5038)
endfunction()

# The errors of cscmake_checks_standard (E2), added to profile: likely bugs, each one named (a group as -Werror=all
# would need a -Wno-error= for the unused names, which would also apply to a target having cscmake_checks_strict).
function(_cs_add_cscmake_errors_standard profile)
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    FRONTENDS GNU LANGUAGES C CXX
    COMPILE_OPTIONS
      -Werror=uninitialized
      -Werror=implicit-fallthrough
      -Werror=format
      -Werror=format-nonliteral
      -Werror=undef
      -Werror=cast-align
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    FRONTENDS GNU
    COMPILE_OPTIONS -Werror=non-virtual-dtor -Werror=overloaded-virtual
  )
  # GCC: -Werror=uninitialized also makes -Wmaybe-uninitialized an error, a warning in every level
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS GNU LANGUAGES C CXX
    COMPILE_OPTIONS
      -Werror=logical-op
      -Werror=duplicated-cond
      -Werror=duplicated-branches
      -Wno-error=maybe-uninitialized
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS Clang AppleClang
    FRONTENDS GNU LANGUAGES C CXX
    COMPILE_OPTIONS -Werror=comma
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS MSVC
    COMPILE_OPTIONS /we4265 /we4263 /we4264 /we4905 /we4906 /we4928 /we4640
  )
  cs_add_compile_profile_rule(
    PROFILE ${profile}
    COMPILERS MSVC LANGUAGES C CXX
    COMPILE_OPTIONS
      # uninitialized local variables
      /we4700
      /we4701
      /we4062
      /we4296
      /we4287
      /we4289
      /we4545
      /we4546
      /we4547
      /we4549
      /we4555
      /we4619
  )
endfunction()

_cs_add_cscmake_compile_profiles()
