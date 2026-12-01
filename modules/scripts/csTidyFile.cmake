# clang-tidy on one file of the target tidy (csQuality.cmake), in script mode (cmake -P): its findings in
# <folder>/findings.txt (one per line: file, line, column, severity, checks, message, tab separated), the output of
# clang-tidy in <folder>/clang-tidy.log, the files it includes in <folder>/findings.d (the compiler, syntax only), so
# that the build reruns it when one changes. Fails only when clang-tidy cannot run, or fails without a finding.
#
# Reads (-D): clang_tidy, problem (why clang-tidy cannot run; empty: it can), omp_dir (a folder with omp.h, or empty),
# file, folder (with the compile_commands.json of the file).
cmake_minimum_required(VERSION 3.31)

set(semicolon "<cs-semicolon>")
set(findings_file "${folder}/findings.txt")

if(problem)
  message(FATAL_ERROR "[tidy] ${problem}")
endif()

file(READ "${folder}/compile_commands.json" database)
string(JSON entry_count LENGTH "${database}")
if(entry_count EQUAL 0)
  message(FATAL_ERROR "[tidy] ${file}: no compile command in the configuration of tidy (is it compiled there?)")
endif()
string(JSON command GET "${database}" 0 command)
string(JSON directory GET "${database}" 0 directory)

# Write the files file includes in the dependency file of the analysis: the compile command, syntax only, its output and
# dependency options replaced (GNU command line; MSVC: the file itself only).
function(_cs_tidy_write_depfile)
  set(depfile "${folder}/findings.d")
  file(REMOVE "${depfile}")
  if(CMAKE_HOST_WIN32)
    separate_arguments(arguments WINDOWS_COMMAND "${command}")
  else()
    separate_arguments(arguments UNIX_COMMAND "${command}")
  endif()
  list(GET arguments 0 compiler)
  if(NOT compiler MATCHES "(^|[/\\\\])(cl|clang-cl)(\\.exe)?$")
    set(kept "")
    set(skip_next FALSE)
    foreach(argument ${arguments})
      if(skip_next)
        set(skip_next FALSE)
      elseif(argument MATCHES "^-(o|MF|MT|MQ)$")
        set(skip_next TRUE)
      elseif(NOT argument MATCHES "^-(c|MD|MMD)$")
        list(APPEND kept "${argument}")
      endif()
    endforeach()
    execute_process(
      COMMAND ${kept} -fsyntax-only -MD -MF "${depfile}" -MT "${findings_file}"
      WORKING_DIRECTORY "${directory}"
      OUTPUT_QUIET
      ERROR_QUIET
    )
  endif()
  if(NOT EXISTS "${depfile}")
    file(WRITE "${depfile}" "${findings_file}: ${file}\n")
  endif()
endfunction()

_cs_tidy_write_depfile()

# every header: the report keeps the files of the targets (HeaderFilterRegex of .clang-tidy is not applied when the file
# is reached through a symbolic link)
set(extra_arguments --quiet "--header-filter=.*" "--extra-arg=-Wno-unknown-warning-option")
if(omp_dir)
  list(APPEND extra_arguments "--extra-arg-before=-isystem${omp_dir}")
endif()
execute_process(
  COMMAND "${clang_tidy}" -p "${folder}" ${extra_arguments} "${file}"
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  RESULT_VARIABLE result
)
file(WRITE "${folder}/clang-tidy.log" "${output}")

string(REPLACE ";" "${semicolon}" output "${output}")
string(REPLACE "\n" ";" lines "${output}")
set(findings "")
foreach(line ${lines})
  if(line MATCHES "^(.+):([0-9]+):([0-9]+): (warning|error): (.*) \\[([^] ]+)\\]$")
    list(
      APPEND findings
      "${CMAKE_MATCH_1}\t${CMAKE_MATCH_2}\t${CMAKE_MATCH_3}\t${CMAKE_MATCH_4}\t${CMAKE_MATCH_6}\t${CMAKE_MATCH_5}"
    )
  endif()
endforeach()
if(NOT result EQUAL 0 AND NOT findings)
  message(FATAL_ERROR "[tidy] clang-tidy failed on ${file}:\n${errors}")
endif()
list(JOIN findings "\n" findings_text)
file(WRITE "${findings_file}" "${findings_text}")
