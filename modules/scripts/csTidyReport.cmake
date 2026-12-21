# The report of the target tidy (csQuality.cmake), in script mode (cmake -P): the findings of every file, each once (a
# header is seen from many files), judged by the level of the target owning the file where it is (the target listing
# the file, else the one of the deepest folder holding it): an error when its check is one of the errors of that level,
# else a warning; printed as the compiler does (file:line:column), written in <out_dir>/findings.txt and summary.md;
# fails on an error. Left out: the findings in the build folder, in files no target owns or of a target at level none,
# and the compiler's own warnings (clang-diagnostic-*, the build reports them), but a file clang-tidy cannot compile
# (clang-diagnostic-error, an error).
#
# Reads (-D): findings (a file listing the findings files), owners (owners.cmake: owner_targets, owner_<target>_level,
# _dir, _files), build_dir, config, out_dir.
cmake_minimum_required(VERSION 3.31)

set(semicolon "<cs-semicolon>")

# The errors of each level: the sets T1 (bugs) and T2 (likely bugs, costs, ownership, naming) of the cscosine C++ rules,
# copied from cs-cpp-rules references/levels.md (cscosine/.github): change them there first. strict: every check.
set(
  errors_t1
  clang-analyzer-core.*
  clang-analyzer-cplusplus.*
  clang-analyzer-deadcode.*
  bugprone-use-after-move
  bugprone-dangling-handle
  bugprone-undefined-memory-manipulation
  bugprone-sizeof-expression
  bugprone-infinite-loop
  bugprone-macro-repeated-side-effects
  bugprone-move-forwarding-reference
  bugprone-integer-division
  bugprone-incorrect-roundings
  bugprone-unchecked-optional-access
  misc-redundant-expression
)
set(
  errors_t2
  bugprone-*
  performance-*
  modernize-use-override
  cppcoreguidelines-owning-memory
  cppcoreguidelines-no-malloc
  readability-identifier-naming
)
set(errors_basic ${errors_t1})
set(errors_standard ${errors_t1} ${errors_t2})
set(errors_strict "*")

# Return in out the regular expression of the check names of the globs (clang-tidy's: * for any text).
function(_cs_tidy_globs_regex globs out)
  set(regexes "")
  foreach(glob ${globs})
    string(REPLACE "." "\\." regex "${glob}")
    string(REPLACE "*" ".*" regex "${regex}")
    list(APPEND regexes "${regex}")
  endforeach()
  list(JOIN regexes "|" regex)
  set(${out} "^(${regex})$" PARENT_SCOPE)
endfunction()

foreach(level basic standard strict)
  _cs_tidy_globs_regex("${errors_${level}}" errors_regex_${level})
endforeach()

include("${owners}")
foreach(target_name ${owner_targets})
  foreach(owned ${owner_${target_name}_files})
    set("owner_of_${owned}" ${target_name})
  endforeach()
endforeach()

# Return in out the target owning file: the one listing it, else the one of the deepest folder holding it; empty when
# none.
function(_cs_tidy_owner file out)
  set(owner "${owner_of_${file}}")
  if(NOT owner)
    set(owner_length 0)
    foreach(target_name ${owner_targets})
      set(dir "${owner_${target_name}_dir}")
      string(LENGTH "${dir}" length)
      string(FIND "${file}" "${dir}/" position)
      if(position EQUAL 0 AND length GREATER owner_length)
        set(owner ${target_name})
        set(owner_length ${length})
      endif()
    endforeach()
  endif()
  set(${out} "${owner}" PARENT_SCOPE)
endfunction()

# Return in out error or warning: the severity of a finding of checks (comma separated) in a file of level.
function(_cs_tidy_severity checks level out)
  string(REPLACE "," ";" checks "${checks}")
  set(severity warning)
  foreach(check ${checks})
    if(check STREQUAL "clang-diagnostic-error" OR check MATCHES "${errors_regex_${level}}")
      set(severity error)
    endif()
  endforeach()
  set(${out} ${severity} PARENT_SCOPE)
endfunction()

# the findings of every file, each once
file(STRINGS "${findings}" findings_files)
set(records "")
foreach(findings_file ${findings_files})
  file(READ "${findings_file}" text)
  if(text)
    string(REPLACE "\n" ";" file_records "${text}")
    list(APPEND records ${file_records})
  endif()
endforeach()
list(REMOVE_DUPLICATES records)
list(SORT records)

set(report "")
set(error_count 0)
set(warning_count 0)
foreach(record ${records})
  string(REPLACE "\t" ";" fields "${record}")
  list(GET fields 0 file)
  list(GET fields 1 line)
  list(GET fields 2 column)
  list(GET fields 4 checks)
  list(SUBLIST fields 5 -1 message_parts)
  list(JOIN message_parts "\t" message_text)
  if(checks MATCHES "^clang-diagnostic-" AND NOT checks STREQUAL "clang-diagnostic-error")
    continue()
  endif()
  cmake_path(NORMAL_PATH file)
  string(FIND "${file}" "${build_dir}/" in_build)
  if(in_build EQUAL 0)
    continue()
  endif()
  _cs_tidy_owner("${file}" owner)
  if(NOT owner OR owner_${owner}_level STREQUAL "none")
    continue()
  endif()
  set(level ${owner_${owner}_level})
  _cs_tidy_severity("${checks}" ${level} severity)
  math(EXPR ${severity}_count "${${severity}_count} + 1")
  string(REPLACE "${semicolon}" ";" message_text "${message_text}")
  string(APPEND report "${file}:${line}:${column}: ${severity}: ${message_text} [${checks}] (${owner}: ${level})\n")
endforeach()

file(MAKE_DIRECTORY "${out_dir}")
file(WRITE "${out_dir}/findings.txt" "${report}")
file(WRITE "${out_dir}/summary.md" "clang-tidy (${config}): ${error_count} errors, ${warning_count} warnings\n")
if(report)
  message(NOTICE "${report}")
endif()
set(summary "[tidy] ${config}: ${error_count} errors, ${warning_count} warnings (${out_dir}/findings.txt)")
if(error_count GREATER 0)
  message(FATAL_ERROR "${summary}: the errors are those of the level of each target (cscmake_checks_<level>)")
endif()
message(STATUS "${summary}")
