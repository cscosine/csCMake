#.rst:
# csQuality
# ---------
#
# The quality targets of the build, added at the end of its top folder for every csCMake project in it:
#
# ``coverage``
#   Where the build has the ``Coverage`` configuration (:command:`cs_initialize_project`), built in it: builds the
#   targets, runs the tests (ctest) with Clang's profile runtime writing to ``<build>/coverage/profiles``, merges the
#   profiles (``llvm-profdata``) and writes the report of ``llvm-cov`` in ``<build>/coverage``: ``html/index.html``,
#   ``coverage.lcov``, ``summary.json`` (lines and branches), ``summary.md``; the table is printed. Reported: the files
#   in the folders of the csCMake projects of the build, but the build folder and the tests (the sources of the
#   executables the tests run, and their folder when no library is defined in it). Fails when a test fails, and when
#   the line or branch coverage (rounded down to 0.01 %) is below the minimum of the project, ``COVERAGE_MINIMUM_LINES``
#   / ``COVERAGE_MINIMUM_BRANCHES`` of :command:`cs_initialize_project` (of the first csCMake project of the build;
#   default 0: the report only). Clang and AppleClang with the GNU command line, ``llvm-cov`` and ``llvm-profdata`` of
#   the compiler (next to it, else ``llvm-cov-<major>``; AppleClang: ``xcrun``). Fails in another configuration than
#   ``Coverage``, and with another compiler.

include_guard(GLOBAL)
include(modules/csBuildConfigurations)
include(modules/csDebug)
include(modules/csInternal)

# Record the project of namespace (in its folder: CMAKE_CURRENT_SOURCE_DIR) for the quality targets; the first project
# of the build defers _cs_add_quality_targets to the end of the top folder.
#
# Writes:
#
# * global property _CSCMAKE_QUALITY_NAMESPACES, _CSCMAKE_QUALITY_SOURCE_DIR_<namespace>
function(_cs_defer_quality_targets namespace)
  get_property(namespaces GLOBAL PROPERTY _CSCMAKE_QUALITY_NAMESPACES)
  if(NOT namespaces)
    cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _cs_add_quality_targets)
  endif()
  set_property(GLOBAL APPEND PROPERTY _CSCMAKE_QUALITY_NAMESPACES ${namespace})
  set_property(GLOBAL PROPERTY _CSCMAKE_QUALITY_SOURCE_DIR_${namespace} "${CMAKE_CURRENT_SOURCE_DIR}")
endfunction()

# Add the quality targets of the build (end of its top folder).
function(_cs_add_quality_targets)
  _cs_message_context(quality)
  cs_get_build_configurations(configs)
  if("Coverage" IN_LIST configs)
    _cs_add_coverage_targets()
  endif()
endfunction()

# Return in out the targets built by the build (not imported, not utility), from dir and its subfolders.
function(_cs_get_build_targets dir out)
  set(result "")
  get_property(targets DIRECTORY "${dir}" PROPERTY BUILDSYSTEM_TARGETS)
  foreach(target_name ${targets})
    get_target_property(type ${target_name} TYPE)
    if(type MATCHES "^(EXECUTABLE|STATIC_LIBRARY|SHARED_LIBRARY|MODULE_LIBRARY|OBJECT_LIBRARY)$")
      list(APPEND result ${target_name})
    endif()
  endforeach()
  get_property(subdirs DIRECTORY "${dir}" PROPERTY SUBDIRECTORIES)
  foreach(subdir ${subdirs})
    _cs_get_build_targets("${subdir}" sub_targets)
    list(APPEND result ${sub_targets})
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Return in out path as a regular expression matching it literally.
function(_cs_regex_escape path out)
  string(REGEX REPLACE "([][.*+?^$(){}|\\\\])" "\\\\\\1" escaped "${path}")
  set(${out} "${escaped}" PARENT_SCOPE)
endfunction()

# Return in out the folders where the libraries of the build are defined (their SOURCE_DIR).
function(_cs_library_source_dirs build_targets out)
  set(dirs "")
  foreach(target_name ${build_targets})
    get_target_property(type ${target_name} TYPE)
    if(type MATCHES "_LIBRARY$")
      get_target_property(dir ${target_name} SOURCE_DIR)
      list(APPEND dirs "${dir}")
    endif()
  endforeach()
  set(${out} "${dirs}" PARENT_SCOPE)
endfunction()

# Return in out the regular expressions of the files of executable target_name, left out of the coverage report when a
# test runs it: its folder when no library is defined in it (library_dirs), else its sources (absolute; the generator
# expressions skipped).
function(_cs_coverage_executable_regexes target_name library_dirs out)
  get_target_property(dir ${target_name} SOURCE_DIR)
  if(NOT dir IN_LIST library_dirs)
    _cs_regex_escape("${dir}/" regex)
    set(${out} "^${regex}" PARENT_SCOPE)
    return()
  endif()
  get_target_property(sources ${target_name} SOURCES)
  set(regexes "")
  foreach(source ${sources})
    if(source MATCHES "\\$<")
      continue()
    endif()
    cmake_path(ABSOLUTE_PATH source BASE_DIRECTORY "${dir}" NORMALIZE OUTPUT_VARIABLE file)
    _cs_regex_escape("${file}" regex)
    list(APPEND regexes "^${regex}$")
  endforeach()
  set(${out} "${regexes}" PARENT_SCOPE)
endfunction()

# Write the inputs of the coverage script: at configure time <build>/cscmake/coverage/inputs.cmake (the folders to
# report, the build folder left out), at generate time one file per configuration, executables-<config>.cmake (every
# executable and shared library of the build, csCoverage reads their coverage; for each executable the files left out
# when a test runs it). Return in out the inputs file, the executables file with $<CONFIG>.
#
# Reads:
#
# * global property _CSCMAKE_QUALITY_NAMESPACES, _CSCMAKE_QUALITY_SOURCE_DIR_<namespace>
function(_cs_write_coverage_inputs build_targets out)
  set(folder "${CMAKE_BINARY_DIR}/cscmake/coverage")
  get_property(namespaces GLOBAL PROPERTY _CSCMAKE_QUALITY_NAMESPACES)
  set(source_dirs "")
  foreach(namespace ${namespaces})
    get_property(dir GLOBAL PROPERTY _CSCMAKE_QUALITY_SOURCE_DIR_${namespace})
    list(APPEND source_dirs "${dir}")
  endforeach()
  list(REMOVE_DUPLICATES source_dirs)
  _cs_regex_escape("${CMAKE_BINARY_DIR}/" build_regex)
  file(
    WRITE "${folder}/inputs.cmake"
    "set(source_dirs [==[${source_dirs}]==])\nset(ignore_regexes [==[^${build_regex}]==])\n"
  )

  _cs_library_source_dirs("${build_targets}" library_dirs)
  set(content "set(objects \"\")\nset(executables \"\")\n")
  foreach(target_name ${build_targets})
    get_target_property(type ${target_name} TYPE)
    if(type MATCHES "^(SHARED|MODULE)_LIBRARY$")
      string(APPEND content "list(APPEND objects [==[$<TARGET_FILE:${target_name}>]==])\n")
    elseif(type STREQUAL "EXECUTABLE")
      _cs_coverage_executable_regexes(${target_name} "${library_dirs}" regexes)
      string(
        APPEND content
        "list(APPEND objects [==[$<TARGET_FILE:${target_name}>]==])\n"
        "list(APPEND executables [==[$<TARGET_FILE:${target_name}>]==])\n"
        "set([==[ignore_$<TARGET_FILE:${target_name}>]==] [==[${regexes}]==])\n"
      )
    endif()
  endforeach()
  file(GENERATE OUTPUT "${folder}/executables-$<CONFIG>.cmake" CONTENT "${content}")
  set(${out} "${folder}/inputs.cmake;${folder}/executables-$<CONFIG>.cmake" PARENT_SCOPE)
endfunction()

# Return in out the path of the Xcode tool (xcrun --find), empty when not found.
function(_cs_xcrun_find tool out)
  execute_process(COMMAND xcrun --find ${tool} OUTPUT_VARIABLE found OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
  set(${out} "${found}" PARENT_SCOPE)
endfunction()

# Find llvm-cov and llvm-profdata of the C++ compiler: next to it (its real path), else llvm-<tool>-<major>, else
# llvm-<tool>; AppleClang: xcrun. Not found: empty (the coverage target fails with a message).
#
# Writes:
#
# * cache variable CSCMAKE_LLVM_COV, CSCMAKE_LLVM_PROFDATA
function(_cs_find_llvm_coverage_tools)
  if(CMAKE_CXX_COMPILER_ID STREQUAL "AppleClang")
    _cs_xcrun_find(llvm-cov cov)
    _cs_xcrun_find(llvm-profdata profdata)
    set(CSCMAKE_LLVM_COV "${cov}" CACHE FILEPATH "csCMake: llvm-cov of the C++ compiler")
    set(CSCMAKE_LLVM_PROFDATA "${profdata}" CACHE FILEPATH "csCMake: llvm-profdata of the C++ compiler")
    return()
  endif()
  get_filename_component(compiler "${CMAKE_CXX_COMPILER}" REALPATH)
  get_filename_component(compiler_dir "${compiler}" DIRECTORY)
  string(REGEX MATCH "^[0-9]+" major "${CMAKE_CXX_COMPILER_VERSION}")
  find_program(
    CSCMAKE_LLVM_COV
    NAMES llvm-cov llvm-cov-${major}
    NAMES_PER_DIR
    HINTS "${compiler_dir}"
    DOC "csCMake: llvm-cov of the C++ compiler"
  )
  find_program(
    CSCMAKE_LLVM_PROFDATA
    NAMES llvm-profdata llvm-profdata-${major}
    NAMES_PER_DIR
    HINTS "${compiler_dir}"
    DOC "csCMake: llvm-profdata of the C++ compiler"
  )
endfunction()

# Add the target coverage (the build has the Coverage configuration): it builds every target of the build, then runs
# modules/scripts/csCoverage.cmake in the configuration being built, with the minimum coverage of the first project.
#
# Reads:
#
# * global property _CSCMAKE_QUALITY_NAMESPACES, _CSCMAKE_COVERAGE_MINIMUM_<kind>_<namespace>
function(_cs_add_coverage_targets)
  _cs_get_build_targets("${CMAKE_SOURCE_DIR}" build_targets)
  _cs_write_coverage_inputs("${build_targets}" inputs)
  list(GET inputs 0 inputs_file)
  list(GET inputs 1 executables_file)
  set(clang FALSE)
  if(CMAKE_CXX_COMPILER_ID MATCHES "^(Clang|AppleClang)$" AND CMAKE_CXX_COMPILER_FRONTEND_VARIANT STREQUAL "GNU")
    set(clang TRUE)
    _cs_find_llvm_coverage_tools()
  endif()
  get_property(namespaces GLOBAL PROPERTY _CSCMAKE_QUALITY_NAMESPACES)
  list(GET namespaces 0 top_namespace)
  get_property(minimum_lines GLOBAL PROPERTY _CSCMAKE_COVERAGE_MINIMUM_LINES_${top_namespace})
  get_property(minimum_branches GLOBAL PROPERTY _CSCMAKE_COVERAGE_MINIMUM_BRANCHES_${top_namespace})
  _cs_get_root_dir(cscmake_root)
  add_custom_target(
    coverage
    COMMAND
      "${CMAKE_COMMAND}" "-Dconfig=$<CONFIG>" "-Dclang=${clang}"
      "-Dcompiler=${CMAKE_CXX_COMPILER_ID} ${CMAKE_CXX_COMPILER_VERSION}" "-Dllvm_cov=${CSCMAKE_LLVM_COV}"
      "-Dllvm_profdata=${CSCMAKE_LLVM_PROFDATA}" "-Dbuild_dir=${CMAKE_BINARY_DIR}" "-Dinputs=${inputs_file}"
      "-Dexecutables=${executables_file}" "-Dminimum_lines=${minimum_lines}" "-Dminimum_branches=${minimum_branches}"
      "-Dout_dir=${CMAKE_BINARY_DIR}/coverage" -P "${cscmake_root}/modules/scripts/csCoverage.cmake"
    COMMENT "Coverage ($<CONFIG>)"
    USES_TERMINAL
    VERBATIM
  )
  if(build_targets)
    add_dependencies(coverage ${build_targets})
  endif()
  message(
    VERBOSE
    "the target coverage (configuration Coverage; minimum lines ${minimum_lines} %, branches "
    "${minimum_branches} %)"
  )
endfunction()

#.rst:
# Variables
# ^^^^^^^^^
#
# .. variable:: CSCMAKE_LLVM_COV
#
#   Cache variable: ``llvm-cov`` of the C++ compiler, for the target ``coverage`` (Clang, AppleClang).
#
# .. variable:: CSCMAKE_LLVM_PROFDATA
#
#   Cache variable: ``llvm-profdata`` of the C++ compiler, for the target ``coverage``.
#
# Global properties
# ^^^^^^^^^^^^^^^^^
#
# .. prop_gbl:: _CSCMAKE_QUALITY_NAMESPACES
#
#   Internal: the csCMake projects of the build, for the quality targets.
#
# .. prop_gbl:: _CSCMAKE_QUALITY_SOURCE_DIR_<namespace>
#
#   Internal: the folder of a csCMake project (its :command:`cs_initialize_project`), reported by ``coverage``.
