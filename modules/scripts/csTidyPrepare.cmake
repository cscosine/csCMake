# The compile commands of the target tidy (csQuality.cmake), in script mode (cmake -P): from the compile database of
# the build, the command of each file to analyse in the configuration of tidy, each in its own
# <folder>/<id>/compile_commands.json (clang-tidy given the whole database of Ninja Multi-Config would analyse a file
# once per configuration). A file is written only when its content changes: the analysis of the other files is not
# rerun.
#
# Reads (-D): database (compile_commands.json of the build), config, entries (lines <id>|<target>|<file>; the id: the
# first 16 characters of the MD5 of <target>|<file>), folder.
cmake_minimum_required(VERSION 3.31)

set(semicolon "<cs-semicolon>")

# Write content to path when it differs from what the file holds.
function(_cs_tidy_write_if_changed path content)
  if(EXISTS "${path}")
    file(READ "${path}" current)
    if(current STREQUAL content)
      return()
    endif()
  endif()
  file(WRITE "${path}" "${content}")
endfunction()

# the files to analyse, by id
file(READ "${entries}" entries_text)
string(REPLACE "\n" ";" entry_lines "${entries_text}")
set(ids "")
foreach(entry ${entry_lines})
  string(REGEX REPLACE "\\|.*$" "" id "${entry}")
  list(APPEND ids ${id})
endforeach()

# the entries of the database (CMake writes one object per entry, its fields one per line): split without parsing the
# whole document once per entry
file(READ "${database}" text)
string(REPLACE ";" "${semicolon}" text "${text}")
string(REGEX REPLACE "^\\[\n" "" text "${text}")
string(REGEX REPLACE "\n\\]\n?$" "" text "${text}")
string(REPLACE "\n},\n{\n" "\n};{\n" chunks "${text}")
foreach(chunk ${chunks})
  string(REPLACE "${semicolon}" ";" json "${chunk}")
  string(JSON output ERROR_VARIABLE no_output GET "${json}" output)
  string(JSON file GET "${json}" file)
  if(no_output OR NOT output MATCHES "/([^/]+)\\.dir/(.*)$")
    continue()
  endif()
  set(target_name "${CMAKE_MATCH_1}")
  set(object "${CMAKE_MATCH_2}")
  # Ninja Multi-Config: <target>.dir/<config>/<object>
  if(json MATCHES "CMAKE_INTDIR=" AND NOT object MATCHES "^${config}/")
    continue()
  endif()
  cmake_path(NORMAL_PATH file)
  string(MD5 id "${target_name}|${file}")
  string(SUBSTRING "${id}" 0 16 id)
  if(id IN_LIST ids)
    _cs_tidy_write_if_changed("${folder}/${id}/compile_commands.json" "[\n${json}\n]\n")
    list(REMOVE_ITEM ids ${id})
  endif()
endforeach()

# a file not compiled in the configuration: an empty database, the analysis of the file says so
foreach(id ${ids})
  _cs_tidy_write_if_changed("${folder}/${id}/compile_commands.json" "[]\n")
endforeach()
