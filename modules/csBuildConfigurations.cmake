#.rst:
# csBuildConfigurations
# ---------------------
#
# The build configurations of the build tree (``DEFAULT_CONFIG``, ``DEFAULT_CONFIG_MAPPED``, ``CUSTOM_CONFIG`` of
# :command:`cs_initialize_project`): the first csCMake project defines them, a nested project uses some of them, defined
# the same way.
#
# Commands
# ^^^^^^^^
include_guard(GLOBAL)
include(modules/csDebug)

# Defaults chosen by csCMake are cache variables: override them with -D<variable>=<value>. Values derived from the
# cs_initialize_project arguments are normal variables of the project scope (_cs_set_in_project_scope).

# output name postfix of the targets, per default configuration
set(CSCMAKE_DEBUG_POSTFIX "d" CACHE STRING "csCMake: output name postfix in the Debug configuration")
set(CSCMAKE_RELEASE_POSTFIX "" CACHE STRING "csCMake: output name postfix in the Release configuration")
set(CSCMAKE_RELWITHDEBINFO_POSTFIX "rd" CACHE STRING "csCMake: output name postfix in the RelWithDebInfo configuration")
set(CSCMAKE_PARANOID_POSTFIX "dp" CACHE STRING "csCMake: output name postfix in the Paranoid configuration")
set(CSCMAKE_COVERAGE_POSTFIX "dc" CACHE STRING "csCMake: output name postfix in the Coverage configuration")
set(CSCMAKE_SANITIZE_POSTFIX "ds" CACHE STRING "csCMake: output name postfix in the Sanitize configuration")

# note, MSVC supports also MinSizeRel, but it is not supported here

# MSVC runtime library, per default configuration
set(
  CSCMAKE_MSVC_RUNTIME_LIBRARY_DEBUG
  "MultiThreadedDebugDLL"
  CACHE STRING
  "csCMake: MSVC runtime library in the Debug configuration"
)
set(
  CSCMAKE_MSVC_RUNTIME_LIBRARY_RELWITHDEBINFO
  "MultiThreadedDLL"
  CACHE STRING
  "csCMake: MSVC runtime library in the RelWithDebInfo configuration"
)
set(
  CSCMAKE_MSVC_RUNTIME_LIBRARY_RELEASE
  "MultiThreadedDLL"
  CACHE STRING
  "csCMake: MSVC runtime library in the Release configuration"
)

#.rst:
# .. command:: cs_get_build_configurations
#
#   Return the build configurations of the build (default, mapped and custom ones).
#
#   .. code-block:: cmake
#
#     cs_get_build_configurations(<out-var>)
#
#   ``<out-var>``
#     The variable to set, in the scope of the caller.
#
#   :Reads: :prop_gbl:`CSCMAKE_BUILD_CONFIGURATIONS`
function(cs_get_build_configurations configs_list)
  get_property(val GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATIONS)
  set(${configs_list} ${val} PARENT_SCOPE)
endfunction()

# Return the default configurations of the build (DEFAULT_CONFIG and DEFAULT_CONFIG_MAPPED).
#
# Reads:
#
# * global property CSCMAKE_DEFAULT_BUILD_CONFIGURATIONS
function(_cs_get_default_build_configurations configs_list)
  get_property(val GLOBAL PROPERTY CSCMAKE_DEFAULT_BUILD_CONFIGURATIONS)
  set(${configs_list} ${val} PARENT_SCOPE)
endfunction()

# Return in configs_list the CMake variables with a <CONFIG> part (CMAKE_CXX_FLAGS_<CONFIG>, ...).
#
# Reads:
#
# * global property CSCMAKE_PER_CONFIG_VARIABLES
function(_cs_get_per_config_variables configs_list)
  get_property(val GLOBAL PROPERTY CSCMAKE_PER_CONFIG_VARIABLES)
  set(${configs_list} ${val} PARENT_SCOPE)
endfunction()

# The configurations of CMake (Debug, Release, RelWithDebInfo) and those defined by csCMake (Paranoid, Coverage,
# Sanitize), in out.
function(_cs_default_configuration_names cmake_out cscmake_out)
  set(${cmake_out} "Debug;Release;RelWithDebInfo" PARENT_SCOPE)
  set(${cscmake_out} "Paranoid;Coverage;Sanitize" PARENT_SCOPE)
endfunction()

# The configurations defined by csCMake that a package never has (the quality checks: never installed), in out: a
# consumer building in one of them uses the package's Paranoid build (their imported targets).
function(_cs_never_installed_configuration_names out)
  set(${out} "Coverage;Sanitize" PARENT_SCOPE)
endfunction()

# Add the default configuration config (a configuration of CMake, or one defined by csCMake) to the build.
#
# Writes:
#
# * global property CSCMAKE_BUILD_CONFIGURATIONS, CSCMAKE_DEFAULT_BUILD_CONFIGURATIONS
function(_cs_add_default_build_configuration config)
  cs_get_build_configurations(configs_list)
  _cs_get_default_build_configurations(configs_list_default)

  _cs_default_configuration_names(cmake_configs cscmake_configs)
  if(NOT "${config}" IN_LIST cmake_configs AND NOT "${config}" IN_LIST cscmake_configs)
    message(
      FATAL_ERROR
      "[cs_initialize_project] DEFAULT_CONFIG ${config}: not a configuration of CMake (Debug, Release, "
      "RelWithDebInfo) or of csCMake (Paranoid, Coverage, Sanitize); other names are CUSTOM_CONFIG"
    )
  endif()

  if(NOT "${config}" IN_LIST configs_list)
    list(APPEND configs_list ${config})
  else()
    message(FATAL_ERROR "[cs_initialize_project] ${config}: the configuration is given twice")
  endif()
  # a subset of configs_list: no duplicate here either
  list(APPEND configs_list_default ${config})

  set_property(GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATIONS ${configs_list})
  set_property(GLOBAL PROPERTY CSCMAKE_DEFAULT_BUILD_CONFIGURATIONS ${configs_list_default})

  if("${config}" IN_LIST cscmake_configs)
    _cs_define_cscmake_build_configuration(${config})
  endif()
endfunction()

# Define config, a configuration of csCMake: a copy of Debug (flags, MSVC runtime), imported targets mapped onto
# Paranoid, Debug, Release, then the configuration-less location; Paranoid is based on Debug, Coverage and Sanitize on
# Paranoid (cs_get_configuration_bases), even when the build has no Paranoid: they get the CONFIGS Paranoid rules. Their
# own compile profile rules: the profile cscmake_configurations (csCompileProfilesShipped).
#
# Writes:
#
# * global property CSCMAKE_BUILD_CONFIGURATION_<config>_BASE (also of Paranoid)
# * the copies of _cs_copy_build_configuration
# * the output folders of the configuration (_cs_set_custom_config_output_directories)
function(_cs_define_cscmake_build_configuration config)
  _cs_copy_build_configuration(Debug ${config} "Paranoid;Debug;Release;")
  set_property(GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATION_Paranoid_BASE Debug)
  if(NOT config STREQUAL "Paranoid")
    set_property(GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATION_${config}_BASE Paranoid)
  endif()
  _cs_set_custom_config_output_directories(${config})
  _cs_report_cscmake_build_configuration(${config})
endfunction()

# Report (VERBOSE) a configuration of csCMake whose instrumentation this compiler does not get: Coverage without Clang,
# Sanitize with the MSVC command line.
function(_cs_report_cscmake_build_configuration config)
  if(config STREQUAL "Coverage" AND NOT CMAKE_CXX_COMPILER_ID MATCHES "^(Clang|AppleClang)$")
    message(VERBOSE "configuration Coverage: no coverage instrumentation with ${CMAKE_CXX_COMPILER_ID} (Clang only)")
  elseif(config STREQUAL "Sanitize" AND CMAKE_CXX_COMPILER_FRONTEND_VARIANT STREQUAL "MSVC")
    message(VERBOSE "configuration Sanitize: no sanitizers with the MSVC command line")
  endif()
endfunction()

# Add the default configuration config with the configurations of imported targets to use (base_config_and_fallback).
#
# Writes:
#
# * variable CMAKE_MAP_IMPORTED_CONFIG_<CONFIG>: project scope
function(_cs_add_default_build_configuration_mapped config base_config_and_fallback)
  _cs_add_default_build_configuration(${config})

  string(TOUPPER "${config}" config_ucase)

  _cs_set_in_project_scope(CMAKE_MAP_IMPORTED_CONFIG_${config_ucase} "${base_config_and_fallback}")
  message(DEBUG "configuration ${config}: imported targets use ${base_config_and_fallback}")
endfunction()

# Add the custom configuration config, a copy of base_config (a configuration defined before it, default or custom)
# with its own postfix.
#
# Writes:
#
# * global property CSCMAKE_BUILD_CONFIGURATIONS, CSCMAKE_BUILD_CONFIGURATION_<config>_BASE
# * variable CSCMAKE_<CONFIG>_POSTFIX: project scope
function(_cs_add_custom_build_configuration config base_config postfix base_config_and_fallback)
  cs_get_build_configurations(configs_list)

  _cs_default_configuration_names(cmake_configs cscmake_configs)
  if("${config}" IN_LIST cmake_configs OR "${config}" IN_LIST cscmake_configs)
    message(
      FATAL_ERROR
      "[cs_initialize_project] CUSTOM_CONFIG ${config}: ${config} is a configuration of CMake or csCMake, list it in "
      "DEFAULT_CONFIG instead (csCMake defines Paranoid, Coverage and Sanitize the same way in every project)"
    )
  endif()
  if("${config}" IN_LIST configs_list)
    message(FATAL_ERROR "[cs_initialize_project] CUSTOM_CONFIG ${config}: the configuration is already defined")
  endif()
  if(NOT "${base_config}" IN_LIST configs_list)
    message(
      FATAL_ERROR
      "[cs_initialize_project] CUSTOM_CONFIG ${config}: BASED_ON ${base_config} is not a configuration defined "
      "before it (${configs_list})"
    )
  endif()
  list(APPEND configs_list ${config})

  _cs_imported_configs_of_custom_configuration(${base_config} "${base_config_and_fallback}" imported_configs)
  _cs_copy_build_configuration(${base_config} ${config} "${imported_configs}")
  set_property(GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATION_${config}_BASE ${base_config})

  string(TOUPPER "${config}" config_upper)

  # the postfix is given by the project code (POSTFIX of cs_initialize_project)
  _cs_set_in_project_scope(CSCMAKE_${config_upper}_POSTFIX "${postfix}")

  set_property(GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATIONS ${configs_list})
endfunction()

# Return in out the configurations of imported targets for a custom configuration based on base_config: the given ones
# (base_config_and_fallback), then those of base_config when it is a custom configuration too (each once, the empty
# entry, "the imported configuration without a mapping", last).
#
# Reads:
#
# * global property _CSCMAKE_BUILD_CONFIGURATION_<config>_IMPORTED_CONFIGS
function(_cs_imported_configs_of_custom_configuration base_config base_config_and_fallback out)
  set(configs "${base_config_and_fallback}")
  get_property(base_configs GLOBAL PROPERTY _CSCMAKE_BUILD_CONFIGURATION_${base_config}_IMPORTED_CONFIGS)
  set(with_empty FALSE)
  set(merged "")
  foreach(imported_config IN LISTS configs base_configs)
    if("${imported_config}" STREQUAL "")
      set(with_empty TRUE)
    elseif(NOT imported_config IN_LIST merged)
      list(APPEND merged ${imported_config})
    endif()
  endforeach()
  if(with_empty)
    list(APPEND merged "")
  endif()
  set(${out} "${merged}" PARENT_SCOPE)
endfunction()

#.rst:
# .. command:: cs_get_configuration_bases
#
#   Return the configurations a configuration is based on, nearest first.
#
#   .. code-block:: cmake
#
#     cs_get_configuration_bases(<config> <out-var>)
#
#   The configurations of csCMake are based on Debug (Paranoid) and on Paranoid (Coverage, Sanitize): the bases of
#   ``Coverage`` are ``Paranoid;Debug``, also in a build without Paranoid. A custom configuration (``CUSTOM_CONFIG ...
#   BASED_ON`` of :command:`cs_initialize_project`) is based on a configuration defined before it. Empty for a
#   configuration of CMake (Debug, Release, RelWithDebInfo) and for a name that is not a configuration. For the
#   settings a project keeps per configuration (e.g. a default of its own per configuration): a configuration without
#   its own value takes the one of its nearest base.
#
#   ``<config>``
#     A configuration of the build.
#
#   ``<out-var>``
#     The variable to set, in the scope of the caller.
#
#   :Reads: :prop_gbl:`CSCMAKE_BUILD_CONFIGURATION_<config>_BASE`
function(cs_get_configuration_bases config out)
  set(bases "")
  set(current "${config}")
  while(TRUE)
    get_property(base GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATION_${current}_BASE)
    if("${base}" STREQUAL "")
      break()
    endif()
    list(APPEND bases ${base})
    set(current ${base})
  endwhile()
  set(${out} "${bases}" PARENT_SCOPE)
endfunction()

# Return in out the configurations of configs plus the custom configurations that inherit their compile profile rules:
# a custom configuration inherits the rules of its base when the base is a custom configuration too (Coverage based on
# Paranoid gets the CONFIGS Paranoid rules), transitively; never those of a default configuration (Paranoid based on
# Debug does not get the CONFIGS Debug rules).
#
# Reads:
#
# * global property CSCMAKE_BUILD_CONFIGURATIONS, CSCMAKE_BUILD_CONFIGURATION_<config>_BASE
function(_cs_configs_with_inheriting configs out)
  set(result "${configs}")
  cs_get_build_configurations(build_configs)
  foreach(config ${build_configs})
    if(config IN_LIST result)
      continue()
    endif()
    cs_get_configuration_bases(${config} bases)
    foreach(base ${bases})
      # only the custom bases pass their rules on: stop at the first default one
      get_property(base_of_base GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATION_${base}_BASE)
      if("${base_of_base}" STREQUAL "")
        break()
      endif()
      if(base IN_LIST configs)
        list(APPEND result ${config})
        break()
      endif()
    endforeach()
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Split the base configuration and its fallbacks of DEFAULT_CONFIG_MAPPED / CUSTOM_CONFIG ("Release,Debug" or "Release")
# into the base configuration (base_config_var) and the list of all of them (fallbacks_var).
function(_cs_split_base_config base_config_and_fallback base_config_var fallbacks_var)
  string(REPLACE "," ";" fallbacks "${base_config_and_fallback}")
  list(GET fallbacks 0 base_config)
  set(${base_config_var} "${base_config}" PARENT_SCOPE)
  set(${fallbacks_var} "${fallbacks}" PARENT_SCOPE)
endfunction()

# Add the DEFAULT_CONFIG configurations of cs_initialize_project; in a nested project (nested TRUE), check them against
# the build instead.
#
# Writes:
#
# * global property CSCMAKE_BUILD_CONFIGURATION_<config>_DEFINITION: "default"
function(_cs_add_default_configurations namespace nested)
  foreach(config ${ARGN})
    if(nested)
      _cs_check_build_configuration(${namespace} ${config} "default")
      continue()
    endif()
    _cs_add_default_build_configuration(${config})
    set_property(GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATION_${config}_DEFINITION "default")
  endforeach()
endfunction()

# Add the DEFAULT_CONFIG_MAPPED configurations of cs_initialize_project, given as triples <config> MAPPED_TO
# <base,fallbacks>; in a nested project (nested TRUE), check them against the build instead.
#
# Writes:
#
# * global property CSCMAKE_BUILD_CONFIGURATION_<config>_DEFINITION: "mapped <fallbacks>"
function(_cs_add_mapped_configurations namespace nested)
  set(mapped_list ${ARGN})
  list(LENGTH mapped_list mapped_size)
  math(EXPR mod_size "${mapped_size} % 3")
  if(NOT "${mod_size}" EQUAL 0)
    message(
      FATAL_ERROR
      "[cs_initialize_project] DEFAULT_CONFIG_MAPPED <config> MAPPED_TO \"<config>,<fallback>,\"..., e.g. "
      "DEFAULT_CONFIG_MAPPED RelWithDebInfo MAPPED_TO \"Release,\"; got ${mapped_list}"
    )
  endif()

  while(NOT "${mapped_list}" STREQUAL "")
    list(POP_FRONT mapped_list config mapped_to_keyword base_config_and_fallback)
    if(NOT "${mapped_to_keyword}" STREQUAL "MAPPED_TO")
      message(
        FATAL_ERROR
        "[cs_initialize_project] DEFAULT_CONFIG_MAPPED <config> MAPPED_TO \"<config>,<fallback>,\"..., e.g. "
        "DEFAULT_CONFIG_MAPPED RelWithDebInfo MAPPED_TO \"Release,\"; got ${ARGN}"
      )
    endif()
    _cs_split_base_config("${base_config_and_fallback}" base_config fallbacks)
    _cs_default_configuration_names(cmake_configs cscmake_configs)
    if(NOT config IN_LIST cmake_configs)
      message(
        FATAL_ERROR
        "[cs_initialize_project] DEFAULT_CONFIG_MAPPED ${config}: a configuration of CMake only (Debug, Release, "
        "RelWithDebInfo); csCMake maps the imported targets of Paranoid, Coverage and Sanitize itself"
      )
    endif()

    set(definition "mapped ${fallbacks}")
    if(nested)
      _cs_check_build_configuration(${namespace} ${config} "${definition}")
      continue()
    endif()
    _cs_add_default_build_configuration_mapped(${config} "${fallbacks}")
    set_property(GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATION_${config}_DEFINITION "${definition}")
  endwhile()
endfunction()

# Set the output folders of a custom configuration in the project scope, unless the user set them: the ones without
# configuration suffix do not apply to it (CMake uses the per-configuration ones copied from the base configuration).
#
# Writes:
#
# * variable CMAKE_<RUNTIME|LIBRARY|ARCHIVE>_OUTPUT_DIRECTORY_<CONFIG>: project scope
function(_cs_set_custom_config_output_directories config)
  get_property(generator_is_multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
  string(TOUPPER "${config}" config_ucase)
  if(generator_is_multi_config)
    set(config_subfolder "/${config}")
  else()
    set(config_subfolder "")
  endif()
  foreach(kind_folder RUNTIME/bin LIBRARY/lib ARCHIVE/lib)
    string(REPLACE "/" ";" kind_folder "${kind_folder}")
    list(GET kind_folder 0 kind)
    list(GET kind_folder 1 folder)
    if(NOT CMAKE_${kind}_OUTPUT_DIRECTORY_${config_ucase})
      _cs_set_in_project_scope(CMAKE_${kind}_OUTPUT_DIRECTORY_${config_ucase}
                               "${CMAKE_BINARY_DIR}/${folder}${config_subfolder}"
      )
    endif()
  endforeach()
endfunction()

# Add the CUSTOM_CONFIG configurations of cs_initialize_project, given as <config> BASED_ON <base,fallbacks> POSTFIX
# <postfix>; in a nested project (nested TRUE), check them against the build instead.
#
# Writes:
#
# * global property CSCMAKE_BUILD_CONFIGURATION_<config>_DEFINITION: "custom <base and fallbacks> postfix <postfix>"
# * the output folders of each configuration (_cs_set_custom_config_output_directories)
function(_cs_add_custom_configurations namespace nested)
  set(custom_list ${ARGN})
  list(LENGTH custom_list custom_size)
  math(EXPR mod_size "${custom_size} % 5")
  if(NOT "${mod_size}" EQUAL 0)
    message(
      FATAL_ERROR
      "[cs_initialize_project] CUSTOM_CONFIG <config> BASED_ON \"<config>,<fallback>,\" POSTFIX \"<postfix>\"..., "
      "e.g. CUSTOM_CONFIG Paranoid BASED_ON \"Debug,\" POSTFIX \"dp\"; got ${custom_list}"
    )
  endif()

  while(NOT "${custom_list}" STREQUAL "")
    list(
      POP_FRONT custom_list
      config
      based_on_keyword
      base_config_and_fallback
      postfix_keyword
      postfix_value
    )
    if(NOT "${based_on_keyword}" STREQUAL "BASED_ON")
      message(
        FATAL_ERROR
        "[cs_initialize_project] CUSTOM_CONFIG ${config}: BASED_ON expected after the name, got "
        "${based_on_keyword}"
      )
    endif()
    if(NOT "${postfix_keyword}" STREQUAL "POSTFIX")
      message(
        FATAL_ERROR
        "[cs_initialize_project] CUSTOM_CONFIG ${config}: POSTFIX expected after BASED_ON, got ${postfix_keyword}"
      )
    endif()
    _cs_split_base_config("${base_config_and_fallback}" base_config fallbacks)

    set(definition "custom ${fallbacks} postfix ${postfix_value}")
    if(nested)
      _cs_check_build_configuration(${namespace} ${config} "${definition}")
      continue()
    endif()
    _cs_add_custom_build_configuration(${config} ${base_config} ${postfix_value} "${fallbacks}")
    set_property(GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATION_${config}_DEFINITION "${definition}")
    _cs_set_custom_config_output_directories(${config})
  endwhile()
endfunction()

# Set the MSVC runtime library of every configuration in the project scope, from CSCMAKE_MSVC_RUNTIME_LIBRARY_<CONFIG>.
#
# Writes:
#
# * variable CSCMAKE_MSVC_RUNTIME_LIBRARY_GENERATOR_EXPRESSION: project scope, used by cs_add_library /
#   cs_add_executable
# * variable CMAKE_MSVC_RUNTIME_LIBRARY: project scope, for the targets not created by them
function(_cs_set_msvc_runtime_library_variables)
  set(runtime_expression "")
  cs_get_build_configurations(configs_list)
  foreach(config ${configs_list})
    string(TOUPPER "${config}" config_ucase)
    string(APPEND runtime_expression "$<$<CONFIG:${config}>:${CSCMAKE_MSVC_RUNTIME_LIBRARY_${config_ucase}}>")
  endforeach()
  _cs_set_in_project_scope(CSCMAKE_MSVC_RUNTIME_LIBRARY_GENERATOR_EXPRESSION "${runtime_expression}")
  _cs_set_in_project_scope(CMAKE_MSVC_RUNTIME_LIBRARY "${runtime_expression}")
endfunction()

# Set out to the VERSION_COMPATIBILITY given to cs_initialize_project (value), SameMajorVersion when empty; fail on a
# value write_basic_package_version_file does not take.
function(_cs_version_compatibility value out)
  if("${value}" STREQUAL "")
    set(value SameMajorVersion)
  endif()
  if(NOT value MATCHES "^(AnyNewerVersion|SameMajorVersion|SameMinorVersion|ExactVersion)$")
    message(
      FATAL_ERROR
      "[cs_initialize_project] VERSION_COMPATIBILITY is AnyNewerVersion, SameMajorVersion, SameMinorVersion or "
      "ExactVersion, got ${value}"
    )
  endif()
  set(${out} ${value} PARENT_SCOPE)
endfunction()

# Report (VERBOSE) that the project of namespace is nested: the configurations come from the first csCMake project.
function(_cs_report_nested_configurations namespace)
  cs_get_build_configurations(configs)
  list(JOIN configs ", " configs)
  message(
    VERBOSE
    "${namespace}: nested project: the configurations of the build come from the first csCMake project "
    "(${configs}); the ones of ${namespace} are checked against them"
  )
endfunction()

# Parse the arguments of cs_initialize_project: namespace, C++ standard (returned in required_cxx_standard), default
# compile profiles, build configurations. A nested csCMake project checks its configurations against the build instead
# of adding them.
#
# Writes:
#
# * variable CSCMAKE_NAMESPACE, CSCMAKE_DEFAULT_COMPILE_PROFILES, CSCMAKE_VERSION_COMPATIBILITY, CSCMAKE_INSTALL_RPATH
#   (if given): caller scope
# * global property CSCMAKE_BUILD_CONFIGURATION_<config>_DEFINITION: "default", "mapped <fallbacks>" or "custom <base
#   and fallbacks> postfix <postfix>"
# * variable CMAKE_<RUNTIME|LIBRARY|ARCHIVE>_OUTPUT_DIRECTORY_<CONFIG>: project scope, custom configurations, unless set
# * variable CSCMAKE_MSVC_RUNTIME_LIBRARY_GENERATOR_EXPRESSION, CMAKE_MSVC_RUNTIME_LIBRARY: project scope
function(_cs_parse_additional_configurations required_cxx_standard)
  _cs_message_context(cs_initialize_project)
  message(DEBUG "arguments: ${ARGN}")

  set(options "")
  set(
    onevalue
    NAMESPACE
    CXX_STANDARD
    INSTALL_RPATH
    VERSION_COMPATIBILITY
    COVERAGE_MINIMUM_LINES
    COVERAGE_MINIMUM_BRANCHES
  )
  set(multivalue DEFAULT_CONFIG DEFAULT_CONFIG_MAPPED CUSTOM_CONFIG DEFAULT_COMPILE_PROFILES)
  cmake_parse_arguments(arg "${options}" "${onevalue}" "${multivalue}" ${ARGN})

  if(arg_UNPARSED_ARGUMENTS)
    message(
      FATAL_ERROR
      "[cs_initialize_project] unparsed arguments ${arg_UNPARSED_ARGUMENTS}: the arguments are "
      "NAMESPACE <namespace> CXX_STANDARD <standard> and the configurations (see the reference of the command)"
    )
  endif()

  # the namespace of the installed targets (<namespace>::<target>) and of the package (<namespace>Config.cmake)
  if(NOT arg_NAMESPACE)
    message(FATAL_ERROR "[cs_initialize_project] NAMESPACE <namespace> is required")
  endif()
  # a variable, not a global property: set in the directory of cs_initialize_project (this is called by the macro) and
  # inherited by its subdirectories, so a nested csCMake project has its own namespace
  set(CSCMAKE_NAMESPACE ${arg_NAMESPACE} PARENT_SCOPE)

  if(NOT arg_CXX_STANDARD)
    message(FATAL_ERROR "[cs_initialize_project] CXX_STANDARD <standard> is required (e.g. CXX_STANDARD 17)")
  endif()
  set(${required_cxx_standard} ${arg_CXX_STANDARD} PARENT_SCOPE)

  # compile profiles of every target of the project (cs_add_library / cs_add_executable): cscmake_checks_basic unless
  # given, NONE for none
  set(default_profiles cscmake_checks_basic)
  if(DEFINED arg_DEFAULT_COMPILE_PROFILES)
    set(default_profiles ${arg_DEFAULT_COMPILE_PROFILES})
  endif()
  if(default_profiles STREQUAL "NONE")
    set(default_profiles "")
  endif()
  set(CSCMAKE_DEFAULT_COMPILE_PROFILES "${default_profiles}" PARENT_SCOPE)

  # install RPATH of the targets (cs_add_library / cs_add_executable): on unless OFF
  # the compatibility of the installed package version (<namespace>ConfigVersion.cmake), set in every project
  _cs_version_compatibility("${arg_VERSION_COMPATIBILITY}" compatibility)
  set(CSCMAKE_VERSION_COMPATIBILITY ${compatibility} PARENT_SCOPE)

  _cs_set_coverage_minimum(${arg_NAMESPACE} LINES "${arg_COVERAGE_MINIMUM_LINES}")
  _cs_set_coverage_minimum(${arg_NAMESPACE} BRANCHES "${arg_COVERAGE_MINIMUM_BRANCHES}")

  if(DEFINED arg_INSTALL_RPATH)
    if(NOT arg_INSTALL_RPATH MATCHES "^(ON|OFF)$")
      message(FATAL_ERROR "[cs_initialize_project] INSTALL_RPATH is ON or OFF, got ${arg_INSTALL_RPATH}")
    endif()
    set(CSCMAKE_INSTALL_RPATH ${arg_INSTALL_RPATH} PARENT_SCOPE)
  endif()

  # the configurations belong to the build tree: the first csCMake project defines them; a nested project (added with
  # add_subdirectory) uses some of them, defined the same way, and registers nothing (_cs_check_build_configuration)
  get_property(nested GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATIONS SET)
  if(nested)
    _cs_report_nested_configurations(${arg_NAMESPACE})
  endif()

  _cs_add_default_configurations(${arg_NAMESPACE} "${nested}" ${arg_DEFAULT_CONFIG})
  _cs_add_mapped_configurations(${arg_NAMESPACE} "${nested}" ${arg_DEFAULT_CONFIG_MAPPED})
  _cs_add_custom_configurations(${arg_NAMESPACE} "${nested}" ${arg_CUSTOM_CONFIG})

  # a nested project: the derived variables come from the scope of the project that defined the configurations
  if(NOT nested)
    _cs_set_msvc_runtime_library_variables()
  endif()
endfunction()

# Record the minimum coverage (kind: LINES or BRANCHES; value: a percent, 0 when empty) of the project of namespace, for
# the target coverage.
#
# Writes:
#
# * global property _CSCMAKE_COVERAGE_MINIMUM_<kind>_<namespace>
function(_cs_set_coverage_minimum namespace kind value)
  if("${value}" STREQUAL "")
    set(value 0)
  endif()
  if(NOT value MATCHES "^[0-9]+(\\.[0-9]+)?$" OR value GREATER 100)
    message(FATAL_ERROR "[cs_initialize_project] COVERAGE_MINIMUM_${kind} is a percent, 0 to 100, got ${value}")
  endif()
  set_property(GLOBAL PROPERTY _CSCMAKE_COVERAGE_MINIMUM_${kind}_${namespace} ${value})
endfunction()

# Fail if config, requested by the nested csCMake project namespace, is not a configuration of the build defined the
# same way (definition).
#
# Reads:
#
# * global property CSCMAKE_BUILD_CONFIGURATION_<config>_DEFINITION
function(_cs_check_build_configuration namespace config definition)
  get_property(defined GLOBAL PROPERTY CSCMAKE_BUILD_CONFIGURATION_${config}_DEFINITION)
  if(NOT defined)
    cs_get_build_configurations(configs_list)
    message(
      FATAL_ERROR
      "[cs_initialize_project] configuration ${config} of ${namespace} is not a configuration of "
      "the build (${configs_list}): the first csCMake project of the build defines them; list only those, or add it "
      "to the first project"
    )
  endif()
  if(NOT defined STREQUAL definition)
    message(
      FATAL_ERROR
      "[cs_initialize_project] configuration ${config} of ${namespace} is '${definition}', in "
      "the build it is '${defined}'; define it the same way in both projects"
    )
  endif()
endfunction()

# Apply the configurations of the build: with multi-config generators set CMAKE_CONFIGURATION_TYPES, with single-config
# ones fail if CMAKE_BUILD_TYPE is empty or not one of them.
#
# Writes:
#
# * cache variable CMAKE_CONFIGURATION_TYPES: the configurations of the build (owned by csCMake)
function(_cs_process_configurations)
  cs_get_build_configurations(configs_list)

  get_property(generator_is_multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
  if(generator_is_multi_config)
    set(
      CMAKE_CONFIGURATION_TYPES
      "${configs_list}"
      CACHE STRING
      "csCMake: the configurations of cs_initialize_project (owned by csCMake)"
      FORCE
    )
  else()
    list(JOIN configs_list ", " configs_text)
    if("${CMAKE_BUILD_TYPE}" STREQUAL "")
      message(
        FATAL_ERROR
        "[cs_initialize_project] CMAKE_BUILD_TYPE is empty: a single-config generator builds one configuration of "
        "the project (${configs_text}); use a preset, or -DCMAKE_BUILD_TYPE=<config>"
      )
    endif()
    if(NOT CMAKE_BUILD_TYPE IN_LIST configs_list)
      message(
        FATAL_ERROR
        "[cs_initialize_project] CMAKE_BUILD_TYPE ${CMAKE_BUILD_TYPE} is not a configuration of the project "
        "(${configs_text}); use a preset of the project, or -DCMAKE_BUILD_TYPE=<one of them>"
      )
    endif()
  endif()
endfunction()

# Collect the CMake variables with a <CONFIG> part (cmake --help-variable-list), once per build tree.
#
# Writes:
#
# * global property CSCMAKE_PER_CONFIG_VARIABLES
function(_cs_process_build_configurations_variables)
  # once per build tree (a nested csCMake project finds it done)
  get_property(done GLOBAL PROPERTY CSCMAKE_PER_CONFIG_VARIABLES SET)
  if(done)
    return()
  endif()
  execute_process(COMMAND ${CMAKE_COMMAND} --help-variable-list OUTPUT_VARIABLE var_full_list)
  # one variable per line (names have no ";")
  string(REPLACE "\n" ";" var_full_list "${var_full_list}")

  foreach(var ${var_full_list})
    if("${var}" MATCHES "<CONFIG>")
      if("${var}" MATCHES "<LANG>")
        foreach(
          lang
          C
          CXX
          CSharp
          CUDA
          OBJC
          OBJCXX
          Fortran
          HIP
          ISPC
          Swift
          ASM
          ASM_NASM
          ASM_MARMASM
          ASM_MASM
          ASM-ATT
        )
          # (supported languages list from https://cmake.org/cmake/help/latest/command/project.html)
          string(REPLACE "<LANG>" "${lang}" lang_var "${var}")
          list(APPEND config_var_list "${lang_var}")
        endforeach()
      else()
        list(APPEND config_var_list "${var}")
      endif()
    endif()
  endforeach()

  set_property(GLOBAL PROPERTY CSCMAKE_PER_CONFIG_VARIABLES ${config_var_list})
endfunction()

# Create the configuration config_to_in as a copy of config_from_in: every per-<CONFIG> CMake variable defined for the
# base configuration (e.g. the flags of the enabled languages; not the ones of other languages) and the MSVC runtime
# library, imported targets mapped onto base_config_and_fallback.
#
# Writes:
#
# * cache variable <every per-<CONFIG> variable defined for the base>_<CONFIG>: copy of the base configuration,
#   overridable
# * cache variable CSCMAKE_MSVC_RUNTIME_LIBRARY_<CONFIG>: copy of the base configuration, overridable
# * variable CMAKE_MAP_IMPORTED_CONFIG_<CONFIG>: project scope
# * global property _CSCMAKE_BUILD_CONFIGURATION_<config>_IMPORTED_CONFIGS: the same list
function(_cs_copy_build_configuration config_from_in config_to_in base_config_and_fallback)
  _cs_get_per_config_variables(config_var_list)

  string(TOUPPER "${config_from_in}" config_from)
  string(TOUPPER "${config_to_in}" config_to)
  foreach(config_var ${config_var_list})
    string(REPLACE "<CONFIG>" "${config_from}" config_var_from "${config_var}")
    string(REPLACE "<CONFIG>" "${config_to}" config_var_to "${config_var}")
    if(NOT DEFINED "${config_var_from}")
      continue()
    endif()

    # cache variable, overridable (e.g. -DCMAKE_CXX_FLAGS_PARANOID=...); it keeps its value when the base configuration
    # changes: delete the cache entry to copy it again
    set(
      "${config_var_to}"
      "${${config_var_from}}"
      CACHE STRING
      "csCMake: copy of ${config_var_from} for the configuration ${config_to_in}"
    )
    mark_as_advanced("${config_var_to}")

    message(DEBUG "configuration ${config_to_in}: ${config_var_to} = ${${config_var_from}}")
  endforeach()

  # TODO(sc) consider also DEBUG_CONFIGURATIONS global property  ?

  _cs_set_in_project_scope(CMAKE_MAP_IMPORTED_CONFIG_${config_to} "${base_config_and_fallback}")
  set_property(
    GLOBAL
    PROPERTY _CSCMAKE_BUILD_CONFIGURATION_${config_to_in}_IMPORTED_CONFIGS "${base_config_and_fallback}"
  )
  message(DEBUG "configuration ${config_to_in}: imported targets use ${base_config_and_fallback}")

  # the MSVC runtime library of the configuration it is based on (overridable, like the copies above)
  set(
    CSCMAKE_MSVC_RUNTIME_LIBRARY_${config_to}
    "${CSCMAKE_MSVC_RUNTIME_LIBRARY_${config_from}}"
    CACHE STRING
    "csCMake: MSVC runtime library in the ${config_to_in} configuration (copied from ${config_from_in})"
  )
endfunction()

#.rst:
# Variables
# ^^^^^^^^^
#
# .. variable:: CSCMAKE_DEBUG_POSTFIX
#
#   Cache variable: output name postfix of the targets in the Debug configuration (default ``d``).
#
# .. variable:: CSCMAKE_RELEASE_POSTFIX
#
#   Cache variable: output name postfix in the Release configuration (default none).
#
# .. variable:: CSCMAKE_RELWITHDEBINFO_POSTFIX
#
#   Cache variable: output name postfix in the RelWithDebInfo configuration (default ``rd``).
#
# .. variable:: CSCMAKE_PARANOID_POSTFIX
#
#   Cache variable: output name postfix in the Paranoid configuration (default ``dp``).
#
# .. variable:: CSCMAKE_COVERAGE_POSTFIX
#
#   Cache variable: output name postfix in the Coverage configuration (default ``dc``).
#
# .. variable:: CSCMAKE_SANITIZE_POSTFIX
#
#   Cache variable: output name postfix in the Sanitize configuration (default ``ds``).
#
# .. variable:: CSCMAKE_<CONFIG>_POSTFIX
#
#   Output name postfix of a custom configuration (``POSTFIX`` of ``CUSTOM_CONFIG``), in the project scope.
#
# .. variable:: CSCMAKE_MSVC_RUNTIME_LIBRARY_<CONFIG>
#
#   Cache variable: MSVC runtime library of a configuration (``MultiThreadedDebugDLL`` in Debug, ``MultiThreadedDLL``
#   in Release and RelWithDebInfo; Paranoid, Coverage and Sanitize copy the one of Debug, a custom configuration the one
#   of its base configuration).
#
# .. variable:: CSCMAKE_MSVC_RUNTIME_LIBRARY_GENERATOR_EXPRESSION
#
#   The MSVC runtime library of every configuration as one generator expression (also
#   :variable:`CMAKE_MSVC_RUNTIME_LIBRARY`), in the project scope.
#
# Global properties
# ^^^^^^^^^^^^^^^^^
#
# .. prop_gbl:: CSCMAKE_BUILD_CONFIGURATIONS
#
#   The configurations of the build: default, mapped and custom ones.
#
# .. prop_gbl:: CSCMAKE_DEFAULT_BUILD_CONFIGURATIONS
#
#   The default configurations of the build (``DEFAULT_CONFIG``, those of CMake and of csCMake, and
#   ``DEFAULT_CONFIG_MAPPED``).
#
# .. prop_gbl:: CSCMAKE_BUILD_CONFIGURATION_<config>_DEFINITION
#
#   How a configuration is defined: ``default``, ``mapped <fallbacks>`` or ``custom <base and fallbacks> postfix
#   <postfix>`` (a nested project must define it the same way).
#
# .. prop_gbl:: CSCMAKE_BUILD_CONFIGURATION_<config>_BASE
#
#   The configuration a configuration is based on: the first one of ``BASED_ON`` for a custom configuration; ``Debug``
#   for Paranoid, ``Paranoid`` for Coverage and Sanitize; not set for the configurations of CMake. The whole chain:
#   :command:`cs_get_configuration_bases`.
#
# .. prop_gbl:: _CSCMAKE_BUILD_CONFIGURATION_<config>_IMPORTED_CONFIGS
#
#   Internal: the configurations of imported targets of a custom configuration (its
#   :variable:`CMAKE_MAP_IMPORTED_CONFIG_<CONFIG>`), passed on to the custom configurations based on it.
#
# .. prop_gbl:: _CSCMAKE_COVERAGE_MINIMUM_<kind>_<namespace>
#
#   Internal: ``COVERAGE_MINIMUM_LINES`` / ``COVERAGE_MINIMUM_BRANCHES`` of :command:`cs_initialize_project` (``LINES``,
#   ``BRANCHES``), 0 when not given.
#
# .. prop_gbl:: CSCMAKE_PER_CONFIG_VARIABLES
#
#   The CMake variables with a ``<CONFIG>`` part (``CMAKE_CXX_FLAGS_<CONFIG>``, ...), copied for custom configurations.
