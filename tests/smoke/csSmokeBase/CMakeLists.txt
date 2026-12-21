# chained-projects smoke test: base package, with components depending on each other
#
# "Sol" layout:
#
# * a "<package>Sol" top project
# * the package in a subproject named like the package
# * the namespace (= package name = folder name, needed by find_package) differs from the top project name
#
# See tests/smoke/README.md.
cmake_minimum_required(VERSION 3.31)
project(csSmokeBaseSol VERSION 1.0.0 LANGUAGES CXX)

include(csCMake)

# standard library checks: every one in Debug (Paranoid has them from csCMake), the cheap ones in the shipped
# configurations
cs_add_compile_profile_rule(PROFILE csSmokeBase_checks CONFIGS Debug PROFILES cscmake_hardening_debug)
cs_add_compile_profile_rule(PROFILE csSmokeBase_checks CONFIGS Release RelWithDebInfo PROFILES cscmake_hardening_fast)

cs_initialize_project(
  NAMESPACE csSmokeBase
  CXX_STANDARD 17
  DEFAULT_CONFIG Debug Release Paranoid Coverage Sanitize
  DEFAULT_CONFIG_MAPPED RelWithDebInfo
  MAPPED_TO "RelWithDebInfo,Release,"
  DEFAULT_COMPILE_PROFILES cscmake_checks_basic csSmokeBase_checks
  COVERAGE_MINIMUM_LINES 100
  COVERAGE_MINIMUM_BRANCHES 100
)

add_subdirectory(csSmokeBase)
