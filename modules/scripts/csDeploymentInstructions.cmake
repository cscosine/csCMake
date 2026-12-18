# Write what a deployment says to who runs it: README.md and, on Linux, install-system-packages.sh. Included by
# csDeploymentClosure.cmake (its policies), in the install script, once the deployment is checked.

# Write README.md in the deployment in prefix and, on Linux, install-system-packages.sh, with the Debian packages of
# the libraries of the system it needs (none known, without dpkg-query: no script).
#
# Arguments: NAME, CONFIG, PLATFORM (Linux, Windows, Darwin), PROJECT (name and version), NEEDS (Windows, macOS: what
# the machine must have, a sentence), EXECUTABLES (in the deployment, relative), SYSTEM_LIBRARIES (Linux: their files).
function(_cs_deployment_write_instructions prefix)
  cmake_parse_arguments(PARSE_ARGV 1 arg "" "NAME;CONFIG;PLATFORM;PROJECT;NEEDS" "EXECUTABLES;SYSTEM_LIBRARIES")
  set(readme "${prefix}/README.md")
  if(EXISTS "${readme}")
    message(
      FATAL_ERROR
      "[cs_deploy_${arg_NAME}] README.md: the one of the deployment is written by csCMake (what to install, what to "
      "run); ship the one of the project with another name or in a folder (cs_deployment DESTINATION)"
    )
  endif()
  set(needs "${arg_NEEDS}\n")
  if(arg_PLATFORM STREQUAL "Linux")
    _cs_deployment_linux_needs(${arg_NAME} ${arg_CONFIG} "${prefix}" "${arg_SYSTEM_LIBRARIES}" needs)
  endif()
  set(programs "")
  foreach(file IN LISTS arg_EXECUTABLES)
    string(APPEND programs "- `${file}`\n")
  endforeach()
  if(NOT programs STREQUAL "")
    string(PREPEND programs "## Programs\n\n")
    string(APPEND programs "\n")
  endif()
  string(
    CONCAT text
    "# ${arg_NAME}\n\n"
    "The deployment `${arg_NAME}` of ${arg_PROJECT}, configuration ${arg_CONFIG}: this folder runs on its own, from "
    "anywhere.\n\n"
    "${programs}"
    "## What the machine needs\n\n"
    "${needs}"
  )
  file(WRITE "${readme}" "${text}")
endfunction()

# Write install-system-packages.sh in the deployment name in prefix, for the libraries of the system files, and set out
# to the section of README.md about them.
function(
  _cs_deployment_linux_needs
  name
  config
  prefix
  files
  out
)
  cmake_host_system_information(RESULT system QUERY DISTRIB_INFO)
  set(release "${system_PRETTY_NAME}")
  if(release STREQUAL "")
    set(release "Linux")
  endif()
  _cs_deployment_packages("${files}" packages)
  set(names ${packages})
  list(FILTER names EXCLUDE REGEX "^-$")
  list(REMOVE_DUPLICATES names)
  _cs_deployment_minimal_packages("${names}" names)
  list(JOIN names " " install)

  set(text "${release}, the system it was built on: another release may have other versions of the libraries.\n")
  if(names)
    _cs_deployment_write_script(
      "${prefix}/install-system-packages.sh" "deployment ${name} (${config})" "${system_ID} ${system_VERSION_ID}"
      "${release}" "${install}"
    )
    string(
      APPEND text
      "\nInstall the packages of the system it needs, once:\n\n"
      "```sh\n./install-system-packages.sh\n```\n\n"
      "or by hand:\n\n"
      "```sh\nsudo apt-get update\nsudo apt-get install --no-install-recommends ${install}\n```\n"
    )
  endif()
  _cs_deployment_libraries_table("${files}" "${packages}" table)
  set(${out} "${text}${table}" PARENT_SCOPE)
endfunction()

# Set out to the table of the libraries of the system files, each with its package of packages (in the same order; -:
# unknown), sorted by name; empty without files.
function(_cs_deployment_libraries_table files packages out)
  set(rows "")
  foreach(file package IN ZIP_LISTS files packages)
    cmake_path(GET file FILENAME file_name)
    if(package STREQUAL "-")
      set(package "unknown")
    endif()
    list(APPEND rows "| `${file_name}` | ${package} |")
  endforeach()
  list(SORT rows)
  set(table "")
  if(rows)
    list(JOIN rows "\n" table)
    string(
      PREPEND table
      "\nThe libraries of the system it needs (a package may come with another one):\n\n"
      "| Library | Package |\n|---|---|\n"
    )
    string(APPEND table "\n")
  endif()
  set(${out} "${table}" PARENT_SCOPE)
endfunction()

# Write the shell script file: install the packages names (separated by spaces) that what (the deployment) needs; a
# warning on a system that is not system ("<ID> <VERSION_ID>" of os-release; release: its name). Its arguments go to
# apt-get install (e.g. --yes).
function(
  _cs_deployment_write_script
  file
  what
  system
  release
  names
)
  string(
    CONCAT text
    "#!/bin/sh\n"
    "# Install the packages of ${release} the ${what} needs. Written by csCMake: see README.md.\n"
    "# The arguments go to apt-get install, e.g. --yes: without asking.\n"
    "set -eu\n\n"
    "system=$(. /etc/os-release && echo \"$ID \${VERSION_ID:-}\")\n"
    "if [ \"$system\" != \"${system}\" ]; then\n"
    "  echo \"warning: made for ${release}, this is $system: the packages may have other names or versions\" >&2\n"
    "fi\n\n"
    "as_root=\n"
    "if [ \"$(id -u)\" -ne 0 ]; then\n"
    "  as_root=sudo\n"
    "fi\n"
    "$as_root apt-get update\n"
    "$as_root apt-get install --no-install-recommends \"$@\" ${names}\n"
  )
  file(WRITE "${file}" "${text}")
  file(
    CHMOD "${file}"
    PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE
  )
endfunction()

# Set out to the Debian package of each file of files (in the same order; - when unknown), from dpkg-query -S: the
# path, its real path, each with and without the leading /usr (merged /usr).
function(_cs_deployment_packages files out)
  find_program(dpkg_query dpkg-query)
  if(dpkg_query AND files)
    set(candidates "")
    foreach(file IN LISTS files)
      file(REAL_PATH "${file}" real)
      foreach(path IN ITEMS "${file}" "${real}")
        string(REGEX REPLACE "^/usr/" "/" without_usr "${path}")
        list(APPEND candidates "${without_usr}" "/usr${without_usr}")
      endforeach()
    endforeach()
    list(REMOVE_DUPLICATES candidates)
    execute_process(COMMAND "${dpkg_query}" -S ${candidates} OUTPUT_VARIABLE output ERROR_QUIET)
    # lines "<package>[:<arch>][, <package>...]: <path>" (and "diversion by ...", skipped)
    string(REGEX MATCHALL "[^\n]+" output_lines "${output}")
    foreach(line IN LISTS output_lines)
      if(NOT line MATCHES "^diversion " AND line MATCHES "^([^:, ]+).*: (/.*)$")
        set("package_of_${CMAKE_MATCH_2}" "${CMAKE_MATCH_1}")
      endif()
    endforeach()
  endif()
  set(result "")
  foreach(file IN LISTS files)
    file(REAL_PATH "${file}" real)
    set(package "-")
    foreach(path IN ITEMS "${file}" "${real}")
      string(REGEX REPLACE "^/usr/" "/" without_usr "${path}")
      foreach(candidate IN ITEMS "${without_usr}" "/usr${without_usr}")
        if(package STREQUAL "-" AND DEFINED "package_of_${candidate}")
          set(package "${package_of_${candidate}}")
        endif()
      endforeach()
    endforeach()
    list(APPEND result "${package}")
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Set out to packages (Debian, installed here) without those another one of them brings (its dependencies, and theirs),
# sorted. A dependency with alternatives (a | b) or on a virtual package is not followed: another machine may choose
# otherwise.
function(_cs_deployment_minimal_packages packages out)
  _cs_deployment_package_graph("${packages}" graph)
  set(result ${packages})
  list(SORT result)
  foreach(package IN LISTS packages)
    # what package brings: the ones of result among them go, not package itself (two that need each other: one stays)
    if(NOT package IN_LIST result)
      continue()
    endif()
    set(seen ${package})
    set(next ${package})
    while(next)
      list(POP_FRONT next current)
      foreach(dependency IN LISTS graph_${current})
        if(NOT dependency IN_LIST seen)
          list(APPEND seen ${dependency})
          list(APPEND next ${dependency})
        endif()
      endforeach()
    endwhile()
    list(REMOVE_ITEM seen ${package})
    if(seen)
      list(REMOVE_ITEM result ${seen})
    endif()
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Set <prefix>_<package> to the dependencies (Pre-Depends, Depends) of each of packages and of what they need, from
# dpkg-query.
function(_cs_deployment_package_graph packages prefix)
  find_program(dpkg_query dpkg-query)
  set(known "")
  set(next ${packages})
  while(next)
    list(APPEND known ${next})
    execute_process(
      COMMAND "${dpkg_query}" -W "-f=\${Package}=\${Pre-Depends}, \${Depends}\\n" ${next}
      OUTPUT_VARIABLE output
      ERROR_QUIET
    )
    set(next "")
    string(REGEX MATCHALL "[^\n]+" lines "${output}")
    foreach(line IN LISTS lines)
      string(REGEX MATCH "^([^=]+)=(.*)$" matched "${line}")
      set(package "${CMAKE_MATCH_1}")
      string(REPLACE "," ";" dependencies "${CMAKE_MATCH_2}")
      list(FILTER dependencies EXCLUDE REGEX "[|]|^ *$")
      list(TRANSFORM dependencies REPLACE "^ *([^ :(]+).*$" "\\1")
      set(${prefix}_${package} "${dependencies}" PARENT_SCOPE)
      list(APPEND next ${dependencies})
    endforeach()
    list(REMOVE_DUPLICATES next)
    list(REMOVE_ITEM next ${known})
  endwhile()
endfunction()
