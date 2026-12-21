#.rst:
# csInstructionSet
# ----------------
#
# The processors the binaries run on. The presets of the ``generic`` x64 variants of Linux build with
# ``-march=x86-64``, the baseline every x86-64 processor has: a compiler may target newer ones by default (the gcc of
# Ubuntu 26.04 from its ``amd64v3`` packages: AVX2). These presets also set the environment variable
# :variable:`CSCMAKE_INSTRUCTION_SET` to ``x86-64``, and :command:`cs_initialize_project` then checks what the C++
# compiler targets with the flags of the project (``CMAKE_CXX_FLAGS``): the configure fails when it is more than the
# baseline.
#
# Without that variable (another variant, no csCMake preset) nothing is checked. A project that builds for newer
# processors on purpose sets it to an empty value with its own flags, in its project setup (user guide, Presets). The
# options of a single target are not checked.
include_guard(GLOBAL)

#.rst:
# Variables
# ^^^^^^^^^
#
# .. variable:: CSCMAKE_INSTRUCTION_SET
#
#   Environment variable, set by the presets of the ``generic`` x64 variants of Linux: ``x86-64``, what the C++ compiler
#   may target at most. Empty or not set: no check.

# Fail when the C++ compiler, with CMAKE_CXX_FLAGS, targets more than the instruction set of the preset
# (cs_initialize_project). SSE3 is the first extension that is not in the x86-64 baseline: every newer level has it.
#
# Reads:
#
# * environment variable CSCMAKE_INSTRUCTION_SET (the presets): x86-64, or empty for no check
# * variable CMAKE_CXX_FLAGS
function(_cs_check_instruction_set)
  if(NOT "$ENV{CSCMAKE_INSTRUCTION_SET}" STREQUAL "x86-64" OR NOT CMAKE_CXX_COMPILER_LOADED)
    return()
  endif()
  string(
    JOIN "\n"
    source
    "#ifdef __SSE3__"
    "#error newer than the baseline"
    "#endif"
    "int main() {}"
    ""
  )
  try_compile(baseline SOURCE_FROM_CONTENT instruction_set.cpp "${source}" OUTPUT_VARIABLE output NO_CACHE)
  # another failure of the compiler is not ours to report
  if(NOT baseline AND output MATCHES "newer than the baseline")
    message(
      FATAL_ERROR
      "[csCMake] the preset is of a generic x64 machine (x86-64, every processor), the compiler targets newer ones: "
      "CMAKE_CXX_FLAGS is '${CMAKE_CXX_FLAGS}'. A build folder configured without -march=x86-64: delete it and "
      "configure again. An option such as -march=native or -mavx2 (CXXFLAGS of the environment, the project): remove "
      "it, or build for these processors on purpose, with every C++ library built the same way: "
      "CSCMAKE_INSTRUCTION_SET empty in the environment of the cscmake-project-setup preset."
    )
  endif()
endfunction()
