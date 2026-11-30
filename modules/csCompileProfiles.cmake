#.rst:
# csCompileProfiles
# -----------------
#
# Compile profiles: named sets of rules. A rule applies compile options, compile definitions, link options and other
# profiles (``PROFILES``) under conditions on the build configuration, the compiler, its command-line style
# and the platform. Profiles are applied when the project is finalized (end of the ``CMakeLists.txt`` of
# :command:`cs_initialize_project`): the default profiles of the folder of the target
# (:variable:`CSCMAKE_DEFAULT_COMPILE_PROFILES`) and the ones given to :command:`cs_target_use_compile_profiles`.
# Compile options and definitions are ``PRIVATE``: consumers never get them. The link options of static and object
# libraries are ``INTERFACE`` too: link requirements, e.g. the sanitizer runtime.
#
# The profiles shipped with csCMake (``cscmake_*``): :doc:`csCompileProfilesShipped`.
#
# Commands
# ^^^^^^^^

include_guard(GLOBAL)
include(modules/csBuildConfigurations)
include(modules/csDebug)
include(modules/csInternal)

#.rst:
# .. command:: cs_add_compile_profile_rule
#
#   Add a rule to a compile profile (created by its first rule).
#
#   .. code-block:: cmake
#
#     cs_add_compile_profile_rule(PROFILE <name>
#       [CONFIGS <config>...]
#       [COMPILERS <CMAKE_CXX_COMPILER_ID>...]
#       [FRONTENDS GNU|MSVC...]
#       [PLATFORMS <CMAKE_SYSTEM_NAME>...]
#       [LANGUAGES <language>...]
#       [COMPILE_OPTIONS <option>...]
#       [COMPILE_DEFINITIONS <definition>...]
#       [LINK_OPTIONS <option>...]
#       [PROFILES <profile>...])
#
#   A condition not given matches anything; the conditions of the rule apply to the profiles of PROFILES too.
#
#   ``PROFILE``
#     Name of the profile.
#
#   ``CONFIGS``, ``COMPILERS``, ``FRONTENDS``, ``PLATFORMS``
#     Conditions (FRONTENDS: command-line style, GNU or MSVC). A configuration in CONFIGS also stands for the custom
#     configurations based on it when it is a custom configuration itself (``Coverage`` based on ``Paranoid`` gets the
#     ``CONFIGS Paranoid`` rules), not when it is a default one (``Paranoid`` based on ``Debug`` does not get the
#     ``CONFIGS Debug`` rules).
#
#   ``LANGUAGES``
#     The source languages the compile options and definitions of the rule apply to (``$<COMPILE_LANGUAGE:...>``):
#     ``CXX`` when not given, e.g. ``LANGUAGES C CXX`` for options valid in C too. The compiler conditions are on the
#     C++ compiler (the C compiler of a preset is of the same family). Visual Studio and Xcode cannot give the files of
#     one target different options per language (CMake applies the ``CXX`` ones to every file of a target with C++
#     sources).
#
#   ``COMPILE_OPTIONS``, ``COMPILE_DEFINITIONS``
#     Private to the targets.
#
#   ``LINK_OPTIONS``
#     Private, and interface for static and object libraries.
#
#   ``PROFILES``
#     Other profiles applied under the conditions of the rule.
#
#   :Writes: :prop_gbl:`CSCMAKE_COMPILE_PROFILES`, :prop_gbl:`CSCMAKE_COMPILE_PROFILE_<profile>_RULES`,
#     :prop_gbl:`_CSCMAKE_COMPILE_PROFILE_RULE_<rule>_<field>`, :prop_gbl:`_CSCMAKE_COMPILE_PROFILE_RULE_COUNT`
function(cs_add_compile_profile_rule)
  set(options "")
  set(onevalue PROFILE)
  set(
    multivalue
    CONFIGS
    COMPILERS
    FRONTENDS
    PLATFORMS
    LANGUAGES
    COMPILE_OPTIONS
    COMPILE_DEFINITIONS
    LINK_OPTIONS
    PROFILES
  )
  cmake_parse_arguments(arg "${options}" "${onevalue}" "${multivalue}" ${ARGN})
  if(arg_UNPARSED_ARGUMENTS OR NOT arg_PROFILE)
    message(
      FATAL_ERROR
      "[cs_add_compile_profile_rule] PROFILE <name> is required, and the other arguments are keywords with "
      "their values (CONFIGS, COMPILERS, ..., see the reference); unparsed: ${arg_UNPARSED_ARGUMENTS}"
    )
  endif()

  get_property(rule GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_COUNT)
  if(NOT rule)
    set(rule 0)
  endif()
  math(EXPR rule "${rule} + 1")
  set_property(GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_COUNT ${rule})

  foreach(field ${multivalue})
    set_property(GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_${rule}_${field} "${arg_${field}}")
  endforeach()
  set_property(GLOBAL APPEND PROPERTY CSCMAKE_COMPILE_PROFILE_${arg_PROFILE}_RULES ${rule})
  _cs_add_to_global_property_unique_value(CSCMAKE_COMPILE_PROFILES ${arg_PROFILE})

  _cs_log_level_at_least(DEBUG debug)
  if(debug)
    _cs_message_context(cs_add_compile_profile_rule)
    _cs_describe_compile_profile_rule(${rule} description)
    message(DEBUG "compile profile ${arg_PROFILE}: rule ${rule}: ${description}")
  endif()
endfunction()

# Return in description_out the fields of rule given to cs_add_compile_profile_rule, as "<FIELD> <values>; ...".
#
# Reads:
#
# * global property _CSCMAKE_COMPILE_PROFILE_RULE_<rule>_<field>
function(_cs_describe_compile_profile_rule rule description_out)
  set(parts "")
  foreach(
    field
    COMPILE_OPTIONS
    COMPILE_DEFINITIONS
    LINK_OPTIONS
    PROFILES
    CONFIGS
    COMPILERS
    FRONTENDS
    PLATFORMS
    LANGUAGES
  )
    get_property(values GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_${rule}_${field})
    if(NOT "${values}" STREQUAL "")
      list(JOIN values " " values)
      list(APPEND parts "${field} ${values}")
    endif()
  endforeach()
  list(JOIN parts "; " description)
  set(${description_out} "${description}" PARENT_SCOPE)
endfunction()

#.rst:
# .. command:: cs_target_use_compile_profiles
#
#   Use compile profiles for a target, in addition to the default profiles of the project.
#
#   .. code-block:: cmake
#
#     cs_target_use_compile_profiles(<target> <profile>...)
#
#   Applied when the project is finalized, so a rule added later in the project still applies.
#
#   ``<target>``
#     A target of the project (an alias of one is accepted).
#
#   ``<profile>``
#     Compile profiles (:command:`cs_add_compile_profile_rule`), applied after the default ones.
#
#   :Writes: :prop_tgt:`CSCMAKE_COMPILE_PROFILES`
function(cs_target_use_compile_profiles target_name)
  get_target_property(aliased ${target_name} ALIASED_TARGET)
  if(aliased)
    set(target_name ${aliased})
  endif()
  set_property(TARGET ${target_name} APPEND PROPERTY CSCMAKE_COMPILE_PROFILES ${ARGN})
  _cs_message_context(cs_target_use_compile_profiles)
  list(JOIN ARGN ", " profiles)
  message(VERBOSE "${CSCMAKE_NAMESPACE}: ${target_name} uses the compile profiles ${profiles}")
endfunction()

# Return the compile profiles of a target: cscmake_configurations when the build has a configuration of csCMake
# (Paranoid, Coverage, Sanitize), the default profiles of its folder, then its own ones, each once.
#
# Reads:
#
# * target property CSCMAKE_COMPILE_PROFILES
function(_cs_get_target_compile_profiles target_name profiles_out)
  get_property(profiles TARGET ${target_name} PROPERTY CSCMAKE_COMPILE_PROFILES)
  cs_get_build_configurations(build_configs)
  _cs_default_configuration_names(cmake_configs cscmake_configs)
  foreach(config ${cscmake_configs})
    if(config IN_LIST build_configs)
      list(PREPEND profiles cscmake_configurations)
      break()
    endif()
  endforeach()
  list(REMOVE_DUPLICATES profiles)
  set(${profiles_out} "${profiles}" PARENT_SCOPE)
endfunction()

# Apply the compile profiles of target_name (called by _cs_finalize_target); INTERFACE libraries are skipped (nothing to
# compile).
function(_cs_apply_compile_profiles target_name)
  get_target_property(type ${target_name} TYPE)
  if(type STREQUAL "INTERFACE_LIBRARY")
    return()
  endif()
  _cs_get_target_compile_profiles(${target_name} profiles)
  list(JOIN profiles ", " text)
  message(DEBUG "${target_name}: compile profiles ${text}")
  list(APPEND CMAKE_MESSAGE_INDENT "  ")
  foreach(profile ${profiles})
    _cs_apply_compile_profile(${target_name} ${profile} "" TRUE "")
  endforeach()
endfunction()

# Apply the rules of profile to target_name under the generator expression condition ("" = always); static_match is
# FALSE when the conditions above cannot match this build, allowed_configs the configurations they allow ("" = any).
#
# Reads:
#
# * global property CSCMAKE_COMPILE_PROFILE_<profile>_RULES, _CSCMAKE_COMPILE_PROFILE_RULE_<rule>_<field>
function(
  _cs_apply_compile_profile
  target_name
  profile
  condition
  static_match
  allowed_configs
)
  get_property(defined GLOBAL PROPERTY CSCMAKE_COMPILE_PROFILE_${profile}_RULES SET)
  if(NOT defined)
    message(
      FATAL_ERROR
      "[csCMake] compile profile ${profile} of ${target_name} is not defined: check the name, or define it "
      "with cs_add_compile_profile_rule(PROFILE ${profile} ...) in the project"
    )
  endif()
  get_property(rules GLOBAL PROPERTY CSCMAKE_COMPILE_PROFILE_${profile}_RULES)
  foreach(rule ${rules})
    _cs_compile_profile_rule_condition(${rule} rule_condition rule_static_match)
    _cs_genex_and("${condition}" "${rule_condition}" rule_condition)
    if(NOT static_match)
      set(rule_static_match FALSE)
    endif()
    get_property(rule_configs GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_${rule}_CONFIGS)
    _cs_configs_with_inheriting("${rule_configs}" rule_configs)
    _cs_intersect_configs("${allowed_configs}" "${rule_configs}" rule_configs rule_static_match)

    _cs_report_compile_profile_rule(${profile} ${rule} ${rule_static_match})
    _cs_apply_compile_profile_rule_options(${target_name} ${rule} "${rule_condition}")

    get_property(nested GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_${rule}_PROFILES)
    list(APPEND CMAKE_MESSAGE_INDENT "  ")
    foreach(nested_profile ${nested})
      _cs_apply_compile_profile(${target_name} ${nested_profile} "${rule_condition}" ${rule_static_match}
                                "${rule_configs}"
      )
    endforeach()
    list(POP_BACK CMAKE_MESSAGE_INDENT)
  endforeach()
endfunction()

# Report (DEBUG) a rule of profile applied to a target: its fields, and whether its compiler, frontend and platform
# match this build (static_match; a rule that does not match adds options under a condition that is never true).
function(_cs_report_compile_profile_rule profile rule static_match)
  _cs_log_level_at_least(DEBUG debug)
  if(NOT debug)
    return()
  endif()
  _cs_describe_compile_profile_rule(${rule} description)
  if(static_match)
    message(DEBUG "${profile} rule ${rule}: ${description}")
  else()
    message(DEBUG "${profile} rule ${rule} (not for this compiler or platform): ${description}")
  endif()
endfunction()

# Add the compile options, definitions and link options of rule to target_name under condition; the compile options and
# definitions only for the sources of the LANGUAGES of the rule (CXX when not given); the link options of a static or
# object library are also INTERFACE (link requirements, e.g. the sanitizer runtime).
function(_cs_apply_compile_profile_rule_options target_name rule condition)
  get_property(languages GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_${rule}_LANGUAGES)
  if(NOT languages)
    set(languages CXX)
  endif()
  list(JOIN languages "," languages)
  _cs_genex_and("${condition}" "$<COMPILE_LANGUAGE:${languages}>" compile_condition)
  foreach(field COMPILE_OPTIONS COMPILE_DEFINITIONS LINK_OPTIONS)
    get_property(values GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_${rule}_${field})
    if(NOT values)
      continue()
    endif()
    if(NOT field STREQUAL "LINK_OPTIONS")
      set(values "$<${compile_condition}:${values}>")
    elseif(condition)
      set(values "$<${condition}:${values}>")
    endif()
    if(field STREQUAL "COMPILE_OPTIONS")
      target_compile_options(${target_name} PRIVATE "${values}")
    elseif(field STREQUAL "COMPILE_DEFINITIONS")
      target_compile_definitions(${target_name} PRIVATE "${values}")
    else()
      target_link_options(${target_name} PRIVATE "${values}")
      get_target_property(type ${target_name} TYPE)
      if(type STREQUAL "STATIC_LIBRARY" OR type STREQUAL "OBJECT_LIBRARY")
        target_link_options(${target_name} INTERFACE "${values}")
      endif()
    endif()
  endforeach()
endfunction()

# Return in condition_out the generator expression condition of rule ("" = always) and in static_match_out whether its
# compiler, frontend and platform conditions match this build. Its configurations include the custom configurations
# inheriting their rules (_cs_configs_with_inheriting).
function(_cs_compile_profile_rule_condition rule condition_out static_match_out)
  set(terms "")
  set(static_match TRUE)
  # condition field, generator expression, configure-time value
  foreach(
    spec
    "CONFIGS;CONFIG"
    "COMPILERS;CXX_COMPILER_ID;${CMAKE_CXX_COMPILER_ID}"
    "PLATFORMS;PLATFORM_ID;${CMAKE_SYSTEM_NAME}"
  )
    list(GET spec 0 field)
    list(GET spec 1 genex)
    list(LENGTH spec spec_size)
    get_property(values GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_${rule}_${field})
    if(values AND field STREQUAL "CONFIGS")
      _cs_configs_with_inheriting("${values}" values)
    endif()
    if(values)
      list(JOIN values "," joined)
      list(APPEND terms "$<${genex}:${joined}>")
      if(spec_size EQUAL 3)
        list(GET spec 2 current)
        if(NOT current IN_LIST values)
          set(static_match FALSE)
        endif()
      endif()
    endif()
  endforeach()
  get_property(frontends GLOBAL PROPERTY _CSCMAKE_COMPILE_PROFILE_RULE_${rule}_FRONTENDS)
  if(frontends)
    set(frontend_terms "")
    foreach(frontend ${frontends})
      list(APPEND frontend_terms "$<CXX_COMPILER_FRONTEND_VARIANT:${frontend}>")
    endforeach()
    list(JOIN frontend_terms "," frontend_terms)
    list(APPEND terms "$<OR:${frontend_terms}>")
    if(NOT CMAKE_CXX_COMPILER_FRONTEND_VARIANT IN_LIST frontends)
      set(static_match FALSE)
    endif()
  endif()
  _cs_genex_and_list("${terms}" condition)
  set(${condition_out} "${condition}" PARENT_SCOPE)
  set(${static_match_out} ${static_match} PARENT_SCOPE)
endfunction()

# Return in configs_out the configurations allowed by both lists ("" = any); set the caller's static_match_var to FALSE
# when none of them is a configuration of this build.
function(_cs_intersect_configs allowed rule_configs configs_out static_match_var)
  if(NOT allowed)
    set(configs "${rule_configs}")
  elseif(NOT rule_configs)
    set(configs "${allowed}")
  else()
    set(configs "")
    foreach(config ${rule_configs})
      if(config IN_LIST allowed)
        list(APPEND configs ${config})
      endif()
    endforeach()
    if(NOT configs)
      set(${static_match_var} FALSE PARENT_SCOPE)
    endif()
  endif()
  if(configs)
    get_property(multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
    if(multi_config)
      set(build_configs ${CMAKE_CONFIGURATION_TYPES})
    else()
      set(build_configs ${CMAKE_BUILD_TYPE})
    endif()
    set(in_build FALSE)
    foreach(config ${configs})
      if(config IN_LIST build_configs)
        set(in_build TRUE)
      endif()
    endforeach()
    if(NOT in_build)
      set(${static_match_var} FALSE PARENT_SCOPE)
    endif()
  endif()
  set(${configs_out} "${configs}" PARENT_SCOPE)
endfunction()

# Return in out the conjunction of the two generator expression conditions ("" = always).
function(_cs_genex_and first_condition second_condition out)
  set(terms "")
  foreach(term "${first_condition}" "${second_condition}")
    if(term)
      list(APPEND terms "${term}")
    endif()
  endforeach()
  _cs_genex_and_list("${terms}" condition)
  set(${out} "${condition}" PARENT_SCOPE)
endfunction()

# Return in out the conjunction of the generator expression conditions of the list terms ("" when empty).
function(_cs_genex_and_list terms out)
  list(LENGTH terms count)
  if(count EQUAL 0)
    set(condition "")
  elseif(count EQUAL 1)
    set(condition "${terms}")
  else()
    list(JOIN terms "," joined)
    set(condition "$<AND:${joined}>")
  endif()
  set(${out} "${condition}" PARENT_SCOPE)
endfunction()

#.rst:
# Target properties
# ^^^^^^^^^^^^^^^^^
#
# .. prop_tgt:: CSCMAKE_COMPILE_PROFILES
#
#   The compile profiles of the target: the default ones of its folder (:variable:`CSCMAKE_DEFAULT_COMPILE_PROFILES`,
#   set by :command:`cs_add_library` / :command:`cs_add_executable`), then the ones of
#   :command:`cs_target_use_compile_profiles`. Applied after ``cscmake_configurations``, the rules of the configurations
#   of csCMake, when the build has one (:doc:`csCompileProfilesShipped`).
#
# Global properties
# ^^^^^^^^^^^^^^^^^
#
# .. prop_gbl:: CSCMAKE_COMPILE_PROFILES
#
#   The compile profiles defined in the build.
#
# .. prop_gbl:: CSCMAKE_COMPILE_PROFILE_<profile>_RULES
#
#   The rules of a profile (rule numbers).
#
# .. prop_gbl:: _CSCMAKE_COMPILE_PROFILE_RULE_<rule>_<field>
#
#   Internal: a field of a rule (``CONFIGS``, ``COMPILE_OPTIONS``, ...).
#
# .. prop_gbl:: _CSCMAKE_COMPILE_PROFILE_RULE_COUNT
#
#   Internal: the number of rules.
