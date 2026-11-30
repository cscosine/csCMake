Commands by tier
================

The public commands of csCMake, grouped by what a project uses them for. Every other command (``_cs_*``) is internal
and may change in any release.

Core: what every project writes
-------------------------------

The lifecycle and the targets; a project needs these and nothing else.

* :command:`cs_initialize_project` (the project is finalized at the end of the same ``CMakeLists.txt``)
* :command:`cs_add_library`, :command:`cs_add_executable`
* :command:`cs_target_sources`, :command:`cs_target_link_libraries`, :command:`cs_find_package`
* :command:`cs_install_target`

Features: when the project needs them
-------------------------------------

* compile profiles (warnings, sanitizers, hardening): :command:`cs_add_compile_profile_rule`,
  :command:`cs_target_use_compile_profiles`; the shipped profiles: :doc:`csCompileProfilesShipped`
* each installed header compiles on its own: :command:`cs_target_check_installed_headers`
* OpenMP: :command:`cs_target_use_openmp`
* a folder that runs without the build and the dependency packages (with samples, data): :command:`cs_deployment`;
  the Qt plugins of a GUI application in it: :command:`cs_deployment_qt_gui`
* what CMake cannot know about the run-time environment of a target (plugins, libraries loaded at run time):
  :command:`cs_target_runtime_environment`

Queries: values for the project's own CMake code
------------------------------------------------

* the configurations of the build: :command:`cs_get_build_configurations`, :command:`cs_get_configuration_bases`
* the folders of generated headers: :command:`cs_get_generated_dir`, :command:`cs_get_generated_config_dir`
* the install folder of the headers: :command:`cs_get_install_include_dir`
* the targets of the project: :command:`cs_get_project_targets`

Troubleshooting: when something does not behave as expected
-----------------------------------------------------------

* a target (its component, headers, packages, profiles, run-time environment, dependencies, CMake properties):
  :command:`cs_print_target`
* the project (configurations, search paths, targets, components and their dependencies): :command:`cs_print_project`
* what csCMake does: ``cmake --log-level=VERBOSE`` (or ``DEBUG``), see :doc:`csDebug`
