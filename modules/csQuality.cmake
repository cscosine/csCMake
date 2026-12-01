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
#
# ``tidy``
#   Where the generator writes a compile database (Ninja, Makefiles; :variable:`CMAKE_EXPORT_COMPILE_COMMANDS`):
#   clang-tidy, with the ``.clang-tidy`` of the project (its ``HeaderFilterRegex`` replaced by every header: the files
#   that count are those of the targets), on every C and C++ source of the csCMake targets whose level of checks is not
#   ``none``, in one configuration: Paranoid, else Debug (a single-config generator: the one of the build). One
#   command per file, run in parallel by the build tool, rerun when the file, a header it includes, its compile command
#   or the ``.clang-tidy`` change. Each finding is judged by the level of the target owning its file
#   (the target listing it, else the one of the deepest folder holding it; a header of a ``strict`` library is
#   ``strict`` also from the files of its ``standard`` tests): an error when its check is an error of that level
#   (``basic``: T1, ``standard``: T1 and T2, ``strict``: every check), else a warning. Printed as compiler messages,
#   written in ``<build>/tidy/findings.txt`` and ``summary.md``; fails on an error. Left out: the build folder, files
#   no target owns, targets at level ``none``, the compiler's own warnings (``clang-diagnostic-*``). clang-tidy: the one
#   of the ``.venv`` of the top source folder, else of the system, 17 or newer (:variable:`CSCMAKE_CLANG_TIDY`); else
#   the target fails with a message.
#
# The checks the build runs are listed in ``<build>/cscmake-checks.json`` (for the CI quality job: what the project
# declares), each with its configuration: ``tidy`` where the target exists, ``coverage`` with the ``Coverage``
# configuration and Clang, ``sanitize`` (its tests run in the ``Sanitize`` configuration) with the GNU command line:
#
# .. code-block:: json
#
#   {
#     "version": 1,
#     "checks": {
#       "tidy": {"configuration": "Paranoid"},
#       "coverage": {"configuration": "Coverage"},
#       "sanitize": {"configuration": "Sanitize"}
#     }
#   }
#
# The csCMake presets have a workflow preset for each (Linux, Clang): ``workflow-<variant>-tidy``, ``-coverage``,
# ``-sanitize``.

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
  _cs_add_tidy_target()
  _cs_write_quality_checks()
endfunction()

# Write <build>/cscmake-checks.json: the quality checks the build runs, each with its configuration ({"version": 1,
# "checks": {"tidy": {"configuration": "Paranoid"}, ...}}): tidy where the target exists, coverage with the Coverage
# configuration and Clang (GNU command line), sanitize with the Sanitize configuration and the GNU command line. For the
# CI quality job: what the project enables, from its own declaration.
function(_cs_write_quality_checks)
  cs_get_build_configurations(configs)
  set(gnu_clang FALSE)
  if(CMAKE_CXX_COMPILER_ID MATCHES "^(Clang|AppleClang)$" AND CMAKE_CXX_COMPILER_FRONTEND_VARIANT STREQUAL "GNU")
    set(gnu_clang TRUE)
  endif()
  set(checks "")
  if(TARGET tidy)
    _cs_tidy_config(tidy_config)
    list(APPEND checks "\"tidy\": {\"configuration\": \"${tidy_config}\"}")
  endif()
  if("Coverage" IN_LIST configs AND gnu_clang)
    list(APPEND checks "\"coverage\": {\"configuration\": \"Coverage\"}")
  endif()
  if("Sanitize" IN_LIST configs AND CMAKE_CXX_COMPILER_FRONTEND_VARIANT STREQUAL "GNU")
    list(APPEND checks "\"sanitize\": {\"configuration\": \"Sanitize\"}")
  endif()
  list(JOIN checks ",\n    " checks)
  if(checks)
    set(checks "\n    ${checks}\n  ")
  endif()
  file(
    CONFIGURE
    OUTPUT "${CMAKE_BINARY_DIR}/cscmake-checks.json"
    CONTENT "{\n  \"version\": 1,\n  \"checks\": {${checks}}\n}\n"
  )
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

# Return in out path (CMake's, with /) as a regular expression of llvm-cov matching it, each / matching / or \ (Clang
# on Windows writes the file names of the coverage with \).
function(_cs_regex_escape path out)
  string(REGEX REPLACE "([][.*+?^$(){}|\\\\])" "\\\\\\1" escaped "${path}")
  string(REPLACE "/" "[/\\]" escaped "${escaped}")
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

# --- tidy -------------------------------------------------------------------------------------------------------------

# Return in out the configuration the target tidy analyses: with a single-config generator the one of the build, else
# Paranoid, else Debug, else the first one.
function(_cs_tidy_config out)
  get_property(multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
  cs_get_build_configurations(configs)
  if(NOT multi_config)
    set(config "${CMAKE_BUILD_TYPE}")
  elseif("Paranoid" IN_LIST configs)
    set(config Paranoid)
  elseif("Debug" IN_LIST configs)
    set(config Debug)
  else()
    list(GET configs 0 config)
  endif()
  set(${out} "${config}" PARENT_SCOPE)
endfunction()

# Return in levels_out the levels of checks (none, basic, standard, strict) in profile and the profiles of its rules,
# recursively (visited: the profiles already seen).
#
# Reads:
#
# * global property CSCMAKE_COMPILE_PROFILE_<profile>_RULES, _CSCMAKE_COMPILE_PROFILE_RULE_<rule>_PROFILES
function(_cs_profile_check_levels profile visited levels_out)
  set(levels "")
  if(profile MATCHES "^cscmake_checks_(none|basic|standard|strict)$")
    set(levels ${CMAKE_MATCH_1})
  endif()
  list(APPEND visited ${profile})
  get_property(rules GLOBAL PROPERTY CSCMAKE_COMPILE_PROFILE_${profile}_RULES)
  foreach(rule ${rules})
    get_property(nested GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_${rule}_PROFILES)
    foreach(nested_profile ${nested})
      if(NOT nested_profile IN_LIST visited)
        _cs_profile_check_levels(${nested_profile} "${visited}" nested_levels)
        list(APPEND levels ${nested_levels})
      endif()
    endforeach()
  endforeach()
  set(${levels_out} "${levels}" PARENT_SCOPE)
endfunction()

# Return in out the level of checks of target_name: the strictest of its compile profiles (as the compiler errors of two
# levels add up); none when it has no level.
function(_cs_target_check_level target_name out)
  _cs_get_target_compile_profiles(${target_name} profiles)
  set(levels "")
  foreach(profile ${profiles})
    _cs_profile_check_levels(${profile} "" profile_levels)
    list(APPEND levels ${profile_levels})
  endforeach()
  set(level none)
  foreach(candidate basic standard strict)
    if(candidate IN_LIST levels)
      set(level ${candidate})
    endif()
  endforeach()
  set(${out} ${level} PARENT_SCOPE)
endfunction()

# Return in out the files of target_name (SOURCES and INTERFACE_SOURCES; cs_target_sources wraps them in
# $<BUILD_INTERFACE:...>), absolute; other generator expressions skipped.
function(_cs_target_files target_name out)
  get_target_property(dir ${target_name} SOURCE_DIR)
  set(files "")
  foreach(property SOURCES INTERFACE_SOURCES)
    get_target_property(sources ${target_name} ${property})
    if(NOT sources)
      continue()
    endif()
    foreach(source ${sources})
      if(source MATCHES "^\\$<BUILD_INTERFACE:([^>]*)>$")
        set(source "${CMAKE_MATCH_1}")
      elseif(source MATCHES "\\$<")
        continue()
      endif()
      cmake_path(ABSOLUTE_PATH source BASE_DIRECTORY "${dir}" NORMALIZE OUTPUT_VARIABLE file)
      list(APPEND files "${file}")
    endforeach()
  endforeach()
  list(REMOVE_DUPLICATES files)
  set(${out} "${files}" PARENT_SCOPE)
endfunction()

# Find clang-tidy: in the .venv of the top source folder (the version the project pins), else on the system. Return in
# problem_out why it cannot run (not found, older than 17), empty when it can.
#
# Writes:
#
# * cache variable CSCMAKE_CLANG_TIDY
function(_cs_find_clang_tidy problem_out)
  find_program(
    CSCMAKE_CLANG_TIDY
    NAMES clang-tidy
    PATHS "${CMAKE_SOURCE_DIR}/.venv/bin" "${CMAKE_SOURCE_DIR}/.venv/Scripts"
    NO_DEFAULT_PATH
    DOC "csCMake: clang-tidy of the target tidy"
  )
  find_program(CSCMAKE_CLANG_TIDY NAMES clang-tidy DOC "csCMake: clang-tidy of the target tidy")
  if(NOT CSCMAKE_CLANG_TIDY OR NOT EXISTS "${CSCMAKE_CLANG_TIDY}")
    string(
      CONCAT problem
      "clang-tidy not found: install the project's .venv (it pins clang-tidy), or give it with "
      "-DCSCMAKE_CLANG_TIDY=<path>"
    )
    set(${problem_out} "${problem}" PARENT_SCOPE)
    return()
  endif()
  execute_process(COMMAND "${CSCMAKE_CLANG_TIDY}" --version OUTPUT_VARIABLE version_text ERROR_QUIET)
  string(REGEX MATCH "version ([0-9]+)" version_match "${version_text}")
  if(NOT CMAKE_MATCH_1 OR CMAKE_MATCH_1 LESS 17)
    string(
      CONCAT problem
      "${CSCMAKE_CLANG_TIDY} is older than 17 (${CMAKE_MATCH_1}): install the project's .venv (it pins clang-tidy), or "
      "give a newer one with -DCSCMAKE_CLANG_TIDY=<path>"
    )
    set(${problem_out} "${problem}" PARENT_SCOPE)
    return()
  endif()
  set(${problem_out} "" PARENT_SCOPE)
endfunction()

# Return in out a folder holding only the omp.h of the C++ compiler, for clang-tidy (the PyPI clang-tidy has no omp.h;
# the whole include folder of another compiler would replace its own headers); empty when the compiler has none.
function(_cs_tidy_omp_dir out)
  set(omp_h "")
  if(CMAKE_CXX_COMPILER_ID MATCHES "Clang")
    execute_process(
      COMMAND "${CMAKE_CXX_COMPILER}" -print-resource-dir
      OUTPUT_VARIABLE resource_dir
      OUTPUT_STRIP_TRAILING_WHITESPACE
      ERROR_QUIET
    )
    set(omp_h "${resource_dir}/include/omp.h")
  elseif(CMAKE_CXX_COMPILER_ID STREQUAL "GNU")
    execute_process(
      COMMAND "${CMAKE_CXX_COMPILER}" -print-file-name=include/omp.h
      OUTPUT_VARIABLE omp_h
      OUTPUT_STRIP_TRAILING_WHITESPACE
      ERROR_QUIET
    )
  endif()
  set(dir "")
  if(omp_h AND EXISTS "${omp_h}")
    set(dir "${CMAKE_BINARY_DIR}/cscmake/tidy/omp")
    file(COPY "${omp_h}" DESTINATION "${dir}")
  endif()
  set(${out} "${dir}" PARENT_SCOPE)
endfunction()

# Return in out the C and C++ sources compiled by target_name (absolute).
function(_cs_tidy_target_sources target_name out)
  get_target_property(type ${target_name} TYPE)
  set(sources "")
  if(type MATCHES "^(EXECUTABLE|STATIC_LIBRARY|SHARED_LIBRARY|MODULE_LIBRARY|OBJECT_LIBRARY)$")
    _cs_target_files(${target_name} files)
    foreach(file ${files})
      if(file MATCHES "\\.(c|cc|cpp|cxx|c\\+\\+|C)$")
        list(APPEND sources "${file}")
      endif()
    endforeach()
  endif()
  set(${out} "${sources}" PARENT_SCOPE)
endfunction()

# Write <build>/cscmake/tidy/owners.cmake: for each target of the csCMake projects, its level, folder and files (the
# owner of a file: the target listing it, else the one of the deepest folder holding it). Return in targets_out the
# targets with their level, in levels_out.
#
# Reads:
#
# * global property _CSCMAKE_QUALITY_NAMESPACES, CSCMAKE_<namespace>_PROJECT_TARGETS
function(_cs_write_tidy_owners targets_out)
  get_property(namespaces GLOBAL PROPERTY _CSCMAKE_QUALITY_NAMESPACES)
  set(content "set(owner_targets \"\")\n")
  set(targets "")
  foreach(namespace ${namespaces})
    get_property(project_targets GLOBAL PROPERTY CSCMAKE_${namespace}_PROJECT_TARGETS)
    foreach(target_name ${project_targets})
      _cs_target_check_level(${target_name} level)
      get_target_property(dir ${target_name} SOURCE_DIR)
      _cs_target_files(${target_name} files)
      string(
        APPEND content
        "list(APPEND owner_targets [==[${target_name}]==])\n"
        "set([==[owner_${target_name}_level]==] ${level})\n"
        "set([==[owner_${target_name}_dir]==] [==[${dir}]==])\n"
        "set([==[owner_${target_name}_files]==] [==[${files}]==])\n"
      )
      list(APPEND targets "${target_name}:${level}")
    endforeach()
  endforeach()
  file(WRITE "${CMAKE_BINARY_DIR}/cscmake/tidy/owners.cmake" "${content}")
  set(${targets_out} "${targets}" PARENT_SCOPE)
endfunction()

# Add the command running clang-tidy on file of target_name (id: its folder of results; settings: the -D arguments of
# the script): its findings in <build>/cscmake/tidy/files/<id>/findings.txt, rerun when the file, a header it includes
# (DEPFILE), its compile command or the .clang-tidy of the top folder change. Return the findings file in out.
function(
  _cs_add_tidy_file_command
  target_name
  file
  id
  settings
  out
)
  _cs_get_root_dir(cscmake_root)
  set(folder "${CMAKE_BINARY_DIR}/cscmake/tidy/files/${id}")
  set(config_file "")
  if(EXISTS "${CMAKE_SOURCE_DIR}/.clang-tidy")
    set(config_file "${CMAKE_SOURCE_DIR}/.clang-tidy")
  endif()
  cmake_path(RELATIVE_PATH file BASE_DIRECTORY "${CMAKE_SOURCE_DIR}" OUTPUT_VARIABLE relative)
  add_custom_command(
    OUTPUT "${folder}/findings.txt"
    COMMAND
      "${CMAKE_COMMAND}" ${settings} "-Dfile=${file}" "-Dfolder=${folder}" -P
      "${cscmake_root}/modules/scripts/csTidyFile.cmake"
    DEPENDS "${file}" "${folder}/compile_commands.json" ${config_file}
    DEPFILE "${folder}/findings.d"
    COMMENT "clang-tidy ${relative} (${target_name})"
    VERBATIM
  )
  set(${out} "${folder}/findings.txt" PARENT_SCOPE)
endfunction()

# Add the target tidy: clang-tidy on every C / C++ source of the csCMake targets whose level is not none, in the
# configuration of _cs_tidy_config, one command per file, then the report (scripts/csTidyReport.cmake). Not with a
# generator without a compile database (CMAKE_EXPORT_COMPILE_COMMANDS: Ninja, Makefiles).
function(_cs_add_tidy_target)
  if(NOT CMAKE_EXPORT_COMPILE_COMMANDS OR NOT CMAKE_GENERATOR MATCHES "Ninja|Makefiles")
    message(
      VERBOSE
      "no target tidy: no compile database (Ninja and Makefiles generators, CMAKE_EXPORT_COMPILE_COMMANDS)"
    )
    return()
  endif()
  _cs_tidy_config(config)
  _cs_find_clang_tidy(problem)
  _cs_tidy_omp_dir(omp_dir)
  _cs_write_tidy_owners(targets)
  _cs_get_root_dir(cscmake_root)
  set(scripts_dir "${cscmake_root}/modules/scripts")
  set(tidy_dir "${CMAKE_BINARY_DIR}/cscmake/tidy")
  set(settings "-Dclang_tidy=${CSCMAKE_CLANG_TIDY}" "-Dproblem=${problem}" "-Domp_dir=${omp_dir}")
  set(entries "")
  set(databases "")
  set(findings "")
  foreach(target_level ${targets})
    string(REPLACE ":" ";" target_level "${target_level}")
    list(GET target_level 0 target_name)
    list(GET target_level 1 level)
    if(level STREQUAL "none")
      continue()
    endif()
    _cs_tidy_target_sources(${target_name} sources)
    foreach(file ${sources})
      string(MD5 id "${target_name}|${file}")
      string(SUBSTRING "${id}" 0 16 id)
      list(APPEND entries "${id}|${target_name}|${file}")
      list(APPEND databases "${tidy_dir}/files/${id}/compile_commands.json")
      _cs_add_tidy_file_command(${target_name} "${file}" ${id} "${settings}" finding)
      list(APPEND findings "${finding}")
    endforeach()
  endforeach()
  string(REPLACE ";" "\n" entries_text "${entries}")
  file(WRITE "${tidy_dir}/entries.txt" "${entries_text}\n")
  string(REPLACE ";" "\n" findings_text "${findings}")
  file(WRITE "${tidy_dir}/findings-files.txt" "${findings_text}\n")
  if(databases)
    add_custom_command(
      OUTPUT ${databases}
      COMMAND
        "${CMAKE_COMMAND}" "-Ddatabase=${CMAKE_BINARY_DIR}/compile_commands.json" "-Dconfig=${config}"
        "-Dentries=${tidy_dir}/entries.txt" "-Dfolder=${tidy_dir}/files" -P "${scripts_dir}/csTidyPrepare.cmake"
      DEPENDS "${CMAKE_BINARY_DIR}/compile_commands.json" "${tidy_dir}/entries.txt"
      COMMENT "clang-tidy: the compile commands of ${config}"
      VERBATIM
    )
  endif()
  add_custom_target(
    tidy
    COMMAND
      "${CMAKE_COMMAND}" "-Dfindings=${tidy_dir}/findings-files.txt" "-Downers=${tidy_dir}/owners.cmake"
      "-Dbuild_dir=${CMAKE_BINARY_DIR}" "-Dconfig=${config}" "-Dout_dir=${CMAKE_BINARY_DIR}/tidy" -P
      "${scripts_dir}/csTidyReport.cmake"
    DEPENDS ${findings}
    COMMENT "clang-tidy (${config})"
    USES_TERMINAL
    VERBATIM
  )
  list(LENGTH findings count)
  message(VERBOSE "the target tidy: clang-tidy on ${count} files, configuration ${config}")
endfunction()

#.rst:
# Variables
# ^^^^^^^^^
#
# .. variable:: CSCMAKE_CLANG_TIDY
#
#   Cache variable: clang-tidy of the target ``tidy``: the one of the ``.venv`` of the top source folder, else of the
#   system; 17 or newer.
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
