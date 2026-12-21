# The coverage of the tests (csQuality.cmake), in script mode (cmake -P), from the target coverage: run the tests with
# Clang's profile runtime, merge the profiles, write the report, compare with the minimum of the project.
#
# Reads (-D): config (being built), clang (TRUE: Clang or AppleClang, GNU command
# line), compiler (id and version, for the messages), llvm_cov, llvm_profdata, build_dir (top build folder), inputs
# (source_dirs, ignore_regexes), executables (objects, executables, ignore_<executable>: of this configuration),
# minimum_lines, minimum_branches (percent), out_dir.
cmake_minimum_required(VERSION 3.31)

# Fail with the message of the target.
function(_cs_coverage_fail)
  string(JOIN "" text ${ARGN})
  message(FATAL_ERROR "[coverage] ${text}")
endfunction()

# Check the configuration, the compiler and the tools.
function(_cs_coverage_check)
  if(NOT config STREQUAL "Coverage")
    _cs_coverage_fail(
      "build it in the Coverage configuration (cmake --build <build> --config Coverage --target coverage, or the "
      "<preset>-coverage presets), not in ${config}"
    )
  endif()
  if(NOT clang)
    _cs_coverage_fail("coverage needs Clang or AppleClang with the GNU command line; the compiler is ${compiler}")
  endif()
  foreach(tool_variable "llvm-cov;llvm_cov;CSCMAKE_LLVM_COV" "llvm-profdata;llvm_profdata;CSCMAKE_LLVM_PROFDATA")
    list(GET tool_variable 0 tool)
    list(GET tool_variable 1 path_variable)
    list(GET tool_variable 2 cache_variable)
    if(NOT ${path_variable} OR NOT EXISTS "${${path_variable}}")
      _cs_coverage_fail(
        "${tool} of the compiler (${compiler}) not found: install it, or give it with -D${cache_variable}=<path>"
      )
    endif()
  endforeach()
endfunction()

# Fail when the build has no test in the configuration: coverage measures the tests.
function(_cs_coverage_check_tests)
  execute_process(
    COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${build_dir}" -C "${config}" --show-only=json-v1
    OUTPUT_VARIABLE json
    COMMAND_ERROR_IS_FATAL ANY
  )
  string(JSON count LENGTH "${json}" tests)
  if(count EQUAL 0)
    _cs_coverage_fail(
      "no tests in ${config}: coverage measures what the tests (add_test) run; a project without tests has nothing to "
      "measure (leave Coverage out of its DEFAULT_CONFIG)"
    )
  endif()
endfunction()

# Run the tests of the configuration, each process writing its profile in profiles_dir.
function(_cs_coverage_run_tests profiles_dir)
  _cs_coverage_check_tests()
  file(REMOVE_RECURSE "${profiles_dir}")
  file(MAKE_DIRECTORY "${profiles_dir}")
  set(ENV{LLVM_PROFILE_FILE} "${profiles_dir}/%p-%m.profraw")
  execute_process(
    COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${build_dir}" -C "${config}" --output-on-failure --no-tests=error
    RESULT_VARIABLE result
  )
  if(NOT result EQUAL 0)
    _cs_coverage_fail("the tests failed: no coverage report")
  endif()
endfunction()

# Return in out the files the tests run in this configuration (ctest --show-only=json-v1: the first word of each
# command).
function(_cs_coverage_test_commands out)
  execute_process(
    COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${build_dir}" -C "${config}" --show-only=json-v1
    OUTPUT_VARIABLE json
    COMMAND_ERROR_IS_FATAL ANY
  )
  set(commands "")
  string(JSON count LENGTH "${json}" tests)
  if(count GREATER 0)
    math(EXPR last "${count} - 1")
    foreach(index RANGE ${last})
      string(JSON command ERROR_VARIABLE no_command GET "${json}" tests ${index} command 0)
      if(NOT no_command)
        file(REAL_PATH "${command}" command)
        list(APPEND commands "${command}")
      endif()
    endforeach()
  endif()
  set(${out} "${commands}" PARENT_SCOPE)
endfunction()

# Return in args_out the arguments of llvm-cov naming the binaries, the profile and the files to report: the binaries
# of the build that exist, the files under the source folders but the build folder and the files of the executables the
# tests run.
function(_cs_coverage_llvm_cov_args profdata args_out)
  _cs_coverage_test_commands(test_commands)
  set(regexes ${ignore_regexes})
  foreach(executable ${executables})
    file(REAL_PATH "${executable}" real)
    if(real IN_LIST test_commands)
      list(APPEND regexes ${ignore_${executable}})
    endif()
  endforeach()
  set(args "-instr-profile=${profdata}")
  foreach(regex ${regexes})
    list(APPEND args "-ignore-filename-regex=${regex}")
  endforeach()
  set(first TRUE)
  foreach(object ${objects})
    if(NOT EXISTS "${object}")
      continue()
    elseif(first)
      list(APPEND args "${object}")
      set(first FALSE)
    else()
      list(APPEND args -object "${object}")
    endif()
  endforeach()
  if(first)
    _cs_coverage_fail("no executable or shared library built in ${config}")
  endif()
  set(${args_out} ${args} ${source_dirs} PARENT_SCOPE)
endfunction()

# Return in out the percent of covered / count, rounded down to 0.01 (100.00 when count is 0).
function(_cs_coverage_percent covered count out)
  if(count EQUAL 0)
    set(${out} "100.00" PARENT_SCOPE)
    return()
  endif()
  math(EXPR hundredths "${covered} * 10000 / ${count}")
  math(EXPR units "${hundredths} / 100")
  math(EXPR cents "${hundredths} % 100")
  if(cents LESS 10)
    set(cents "0${cents}")
  endif()
  set(${out} "${units}.${cents}" PARENT_SCOPE)
endfunction()

# Write the report in out_dir (html/, coverage.lcov, summary.json, summary.md), print the table; return in lines_out and
# branches_out the coverage (percent, rounded down to 0.01).
function(_cs_coverage_report llvm_cov_args lines_out branches_out)
  execute_process(
    COMMAND "${llvm_cov}" show -format=html "-output-dir=${out_dir}/html" -show-branches=count ${llvm_cov_args}
    COMMAND_ERROR_IS_FATAL ANY
  )
  execute_process(
    COMMAND "${llvm_cov}" export -format=lcov ${llvm_cov_args}
    OUTPUT_FILE "${out_dir}/coverage.lcov"
    COMMAND_ERROR_IS_FATAL ANY
  )
  execute_process(
    COMMAND "${llvm_cov}" export -summary-only ${llvm_cov_args}
    OUTPUT_VARIABLE json
    COMMAND_ERROR_IS_FATAL ANY
  )
  execute_process(COMMAND "${llvm_cov}" report ${llvm_cov_args} COMMAND_ERROR_IS_FATAL ANY)
  foreach(kind lines branches)
    string(
      JSON covered
      GET "${json}"
      data
      0
      totals
      ${kind}
      covered
    )
    string(
      JSON count
      GET "${json}"
      data
      0
      totals
      ${kind}
      count
    )
    _cs_coverage_percent(${covered} ${count} percent)
    set(${kind} "${percent}")
    set(${kind}_counts "${covered} / ${count}")
  endforeach()
  file(
    WRITE "${out_dir}/summary.json"
    "{\n  \"lines\": ${lines},\n  \"branches\": ${branches},\n"
    "  \"lines_covered\": \"${lines_counts}\",\n  \"branches_covered\": \"${branches_counts}\"\n}\n"
  )
  set(${lines_out} ${lines} PARENT_SCOPE)
  set(${branches_out} ${branches} PARENT_SCOPE)
endfunction()

# Compare lines and branches with the minimum of the project; write summary.md with the result; fail below it.
function(_cs_coverage_check_minimum lines branches)
  set(table "| | Coverage | Minimum |\n|---|---|---|\n")
  set(below "")
  foreach(kind lines branches)
    string(APPEND table "| ${kind} | ${${kind}} % | ${minimum_${kind}} % |\n")
    if(${kind} LESS minimum_${kind})
      list(APPEND below "${kind} ${${kind}} % < ${minimum_${kind}} %")
    endif()
  endforeach()
  file(WRITE "${out_dir}/summary.md" "${table}")
  if(below)
    list(JOIN below ", " below)
    _cs_coverage_fail(
      "the coverage is below the minimum of the project: ${below} (COVERAGE_MINIMUM_LINES / "
      "COVERAGE_MINIMUM_BRANCHES of cs_initialize_project); test the code the report shows as not run"
    )
  endif()
  message(
    STATUS
    "[coverage] lines ${lines} %, branches ${branches} % (minimum ${minimum_lines} %, ${minimum_branches} %)"
  )
endfunction()

_cs_coverage_check()
# no result of a previous run left when this one fails
file(REMOVE_RECURSE "${out_dir}")
include("${inputs}")
include("${executables}")
_cs_coverage_run_tests("${out_dir}/profiles")
file(GLOB profiles "${out_dir}/profiles/*.profraw")
if(NOT profiles)
  _cs_coverage_fail("the tests wrote no profile: are they built with the coverage instrumentation (cscmake_coverage)?")
endif()
execute_process(
  COMMAND "${llvm_profdata}" merge -sparse ${profiles} -o "${out_dir}/coverage.profdata"
  COMMAND_ERROR_IS_FATAL ANY
)
_cs_coverage_llvm_cov_args("${out_dir}/coverage.profdata" llvm_cov_args)
_cs_coverage_report("${llvm_cov_args}" lines branches)
message(STATUS "[coverage] ${out_dir}/html/index.html")
_cs_coverage_check_minimum(${lines} ${branches})
