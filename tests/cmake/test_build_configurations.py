"""Build configurations: those of csCMake (Paranoid, Coverage, Sanitize), a custom configuration based on a custom one
(csBuildConfigurations.cmake)."""

from __future__ import annotations

from pathlib import Path

import pytest

from tests.cmake.cmake_project import after_finalize, configure

pytestmark = pytest.mark.requires("cmake", "ninja")

FILES = {"lib.cpp": "int lib() { return 0; }\n"}


def _options_of_lib(init: str, rules: str = "") -> str:
    """A project with ``init`` (cs_initialize_project), ``rules``, a static library lib; reports its compile options and
    definitions after the finalization."""
    return (
        "enable_language(CXX)\n"
        + rules
        + init
        + "cs_add_library(lib STATIC lib.cpp)\n"
        + after_finalize(
            """
foreach(property COMPILE_OPTIONS COMPILE_DEFINITIONS LINK_OPTIONS)
  get_target_property(value lib ${property})
  cstest_report(${property} "${value}")
endforeach()
"""
        )
    )


# --- the configurations of csCMake ---------------------------------------------------------------------------------

CSCMAKE_CONFIGS = """
cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug Release {configs}
  DEFAULT_COMPILE_PROFILES NONE)
"""


def test_the_configurations_of_cscmake_are_copies_of_debug(tmp_path: Path) -> None:
    body = (
        "enable_language(CXX)\n"
        + CSCMAKE_CONFIGS.format(configs="Paranoid Coverage Sanitize")
        + """
foreach(config Paranoid Coverage Sanitize)
  string(TOUPPER ${config} upper)
  cstest_report(${config}_flags "$CACHE{CMAKE_CXX_FLAGS_${upper}}")
  cstest_report(${config}_map "${CMAKE_MAP_IMPORTED_CONFIG_${upper}}")
  cstest_report(${config}_postfix "${CSCMAKE_${upper}_POSTFIX}")
  cs_get_configuration_bases(${config} bases)
  cstest_report(${config}_bases "${bases}")
endforeach()
cstest_report(debug_flags "${CMAKE_CXX_FLAGS_DEBUG}")
"""
    )
    result = configure(tmp_path, body)

    assert result.returncode == 0, result.output
    for config, postfix in (("Paranoid", "dp"), ("Coverage", "dc"), ("Sanitize", "ds")):
        assert result.reports[f"{config}_flags"] == result.reports["debug_flags"]
        # the Paranoid build of a dependency first, then its Debug and Release builds
        assert result.report_list(f"{config}_map") == ["Paranoid", "Debug", "Release", ""]
        assert result.reports[f"{config}_postfix"] == postfix
    assert result.report_list("Paranoid_bases") == ["Debug"]
    assert result.report_list("Coverage_bases") == ["Paranoid", "Debug"]
    assert result.report_list("Sanitize_bases") == ["Paranoid", "Debug"]


def test_coverage_without_paranoid_is_still_based_on_it(tmp_path: Path) -> None:
    body = CSCMAKE_CONFIGS.format(configs="Coverage") + (
        'cs_get_configuration_bases(Coverage bases)\ncstest_report(bases "${bases}")\n'
    )
    result = configure(tmp_path, body)

    assert result.returncode == 0, result.output
    assert result.report_list("bases") == ["Paranoid", "Debug"]


def test_each_configuration_of_cscmake_has_its_own_instrumentation(tmp_path: Path) -> None:
    """Paranoid: every standard library check; Coverage and Sanitize too (based on Paranoid), plus the coverage
    instrumentation (Clang) or the sanitizers (GNU command line); never both."""
    result = configure(tmp_path, _options_of_lib(CSCMAKE_CONFIGS.format(configs="Paranoid Coverage Sanitize")), FILES)

    assert result.returncode == 0, result.output
    definitions = result.reports["COMPILE_DEFINITIONS"]
    assert "$<CONFIG:Paranoid,Coverage,Sanitize>" in definitions
    assert "_LIBCPP_HARDENING_MODE=_LIBCPP_HARDENING_MODE_DEBUG" in definitions
    # each generator expression holds its condition and its options
    options = result.report_list("COMPILE_OPTIONS")
    (coverage,) = [o for o in options if "-fprofile-instr-generate" in o]
    assert "$<CONFIG:Coverage>" in coverage and "Sanitize" not in coverage
    sanitize = [o for o in options if "-fsanitize=" in o]
    assert sanitize and all("$<CONFIG:Sanitize>" in o and "Coverage" not in o for o in sanitize)


def test_without_a_configuration_of_cscmake_no_rule_is_added(tmp_path: Path) -> None:
    result = configure(tmp_path, _options_of_lib(CSCMAKE_CONFIGS.format(configs="")), FILES)

    assert result.returncode == 0, result.output
    assert result.reports["COMPILE_DEFINITIONS"] == "value-NOTFOUND"
    assert result.reports["COMPILE_OPTIONS"] == "value-NOTFOUND"


def test_the_rules_of_paranoid_apply_to_coverage_and_sanitize(tmp_path: Path) -> None:
    rules = "cs_add_compile_profile_rule(PROFILE p CONFIGS Paranoid COMPILE_DEFINITIONS MY_ASSERTS)\n"
    init = CSCMAKE_CONFIGS.format(configs="Paranoid Coverage Sanitize").replace("NONE", "p")
    result = configure(tmp_path, _options_of_lib(init, rules), FILES)

    assert result.returncode == 0, result.output
    assert "$<$<AND:$<CONFIG:Paranoid,Coverage,Sanitize>,$<COMPILE_LANGUAGE:CXX>>:MY_ASSERTS>" in result.report_list(
        "COMPILE_DEFINITIONS"
    )


@pytest.mark.parametrize(
    ("init", "message"),
    [
        (
            "cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug\n"
            '  CUSTOM_CONFIG Paranoid BASED_ON "Debug,Release," POSTFIX "dp")\n',
            "CUSTOM_CONFIG Paranoid: Paranoid is a configuration of CMake or csCMake, list it in DEFAULT_CONFIG",
        ),
        (
            "cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug\n"
            '  DEFAULT_CONFIG_MAPPED Sanitize MAPPED_TO "Debug,")\n',
            "DEFAULT_CONFIG_MAPPED Sanitize: a configuration of CMake only",
        ),
        (
            "cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug Fast)\n",
            "DEFAULT_CONFIG Fast: not a configuration of CMake",
        ),
    ],
    ids=["custom", "mapped", "unknown"],
)
def test_the_configurations_of_cscmake_are_defined_by_cscmake_only(tmp_path: Path, init: str, message: str) -> None:
    result = configure(tmp_path, init)

    assert result.returncode != 0
    assert message in " ".join(result.output.split())


# --- a custom configuration based on a custom one ------------------------------------------------------------------

CUSTOM = """
enable_language(CXX)
cs_initialize_project(
  NAMESPACE cstest
  CXX_STANDARD 17
  DEFAULT_CONFIG Debug Release
  CUSTOM_CONFIG Checked BASED_ON "Debug,Release," POSTFIX "dk"
  CUSTOM_CONFIG Traced BASED_ON {traced_base} POSTFIX "dt"
  DEFAULT_COMPILE_PROFILES NONE)
"""


def test_a_configuration_based_on_a_custom_one_gets_its_flags_and_imported_configurations(tmp_path: Path) -> None:
    body = (
        CUSTOM.format(traced_base="Checked")
        + """
cstest_report(flags "$CACHE{CMAKE_CXX_FLAGS_TRACED}")
cstest_report(map "${CMAKE_MAP_IMPORTED_CONFIG_TRACED}")
cstest_report(postfix "${CSCMAKE_TRACED_POSTFIX}")
cs_get_configuration_bases(Traced bases)
cstest_report(bases "${bases}")
cs_get_configuration_bases(Checked bases)
cstest_report(checked_bases "${bases}")
cs_get_configuration_bases(Debug bases)
cstest_report(debug_bases "${bases}")
"""
    )
    result = configure(tmp_path, body, args=["-DCMAKE_CXX_FLAGS_CHECKED=-DCHECKED_FLAGS"])

    assert result.returncode == 0, result.output
    assert result.reports["flags"] == "-DCHECKED_FLAGS"
    # BASED_ON Checked alone: Checked, then the imported configurations of Checked
    assert result.report_list("map") == ["Checked", "Debug", "Release", ""]
    assert result.reports["postfix"] == "dt"
    assert result.report_list("bases") == ["Checked", "Debug"]
    assert result.report_list("checked_bases") == ["Debug"]
    assert result.report_list("debug_bases") == []


def test_the_imported_configurations_given_come_first(tmp_path: Path) -> None:
    body = (
        CUSTOM.format(traced_base='"Checked,Release,"') + 'cstest_report(map "${CMAKE_MAP_IMPORTED_CONFIG_TRACED}")\n'
    )
    result = configure(tmp_path, body)

    assert result.returncode == 0, result.output
    assert result.report_list("map") == ["Checked", "Release", "Debug", ""]


def test_a_custom_configuration_can_be_based_on_one_of_cscmake(tmp_path: Path) -> None:
    body = """
enable_language(CXX)
cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug Paranoid
  CUSTOM_CONFIG Traced BASED_ON Paranoid POSTFIX "dt")
cs_get_configuration_bases(Traced bases)
cstest_report(bases "${bases}")
cstest_report(map "${CMAKE_MAP_IMPORTED_CONFIG_TRACED}")
"""
    result = configure(tmp_path, body)

    assert result.returncode == 0, result.output
    assert result.report_list("bases") == ["Paranoid", "Debug"]
    assert result.report_list("map") == ["Paranoid", "Debug", "Release", ""]


def test_the_base_must_be_defined_before(tmp_path: Path) -> None:
    body = """
cs_initialize_project(
  NAMESPACE cstest
  CXX_STANDARD 17
  DEFAULT_CONFIG Debug
  CUSTOM_CONFIG Traced BASED_ON Checked POSTFIX "dt"
  CUSTOM_CONFIG Checked BASED_ON Debug POSTFIX "dk")
"""
    result = configure(tmp_path, body)

    assert result.returncode != 0
    assert "CUSTOM_CONFIG Traced: BASED_ON Checked is not a configuration defined before it" in " ".join(
        result.output.split()
    )


def test_the_rules_of_a_custom_base_apply_to_the_configurations_based_on_it(tmp_path: Path) -> None:
    """CONFIGS Checked also stands for Traced (based on Checked); CONFIGS Debug does not stand for Checked (based on
    Debug, a configuration of CMake), nor for Traced."""
    rules = """
cs_add_compile_profile_rule(PROFILE p CONFIGS Checked COMPILE_DEFINITIONS CHECKED_RULE)
cs_add_compile_profile_rule(PROFILE p CONFIGS Debug COMPILE_DEFINITIONS DEBUG_RULE)
cs_add_compile_profile_rule(PROFILE p CONFIGS Traced COMPILE_DEFINITIONS TRACED_RULE)
"""
    init = CUSTOM.format(traced_base="Checked").replace("enable_language(CXX)\n", "").replace("NONE", "p")
    result = configure(tmp_path, _options_of_lib(init, rules), FILES)

    assert result.returncode == 0, result.output
    assert result.report_list("COMPILE_DEFINITIONS") == [
        "$<$<AND:$<CONFIG:Checked,Traced>,$<COMPILE_LANGUAGE:CXX>>:CHECKED_RULE>",
        "$<$<AND:$<CONFIG:Debug>,$<COMPILE_LANGUAGE:CXX>>:DEBUG_RULE>",
        "$<$<AND:$<CONFIG:Traced>,$<COMPILE_LANGUAGE:CXX>>:TRACED_RULE>",
    ]


def test_a_nested_project_defines_a_configuration_based_on_a_custom_one_the_same_way(tmp_path: Path) -> None:
    body = CUSTOM.format(traced_base="Checked") + "add_subdirectory(inner)\n"
    inner = """
project(inner VERSION 1.0.0 LANGUAGES CXX)
cs_initialize_project(
  NAMESPACE inner
  CXX_STANDARD 17
  CUSTOM_CONFIG Traced BASED_ON {base} POSTFIX "dt")
"""
    same = configure(tmp_path / "same", body, {"inner/CMakeLists.txt": inner.format(base="Checked")})
    other = configure(tmp_path / "other", body, {"inner/CMakeLists.txt": inner.format(base="Debug")})

    assert same.returncode == 0, same.output
    assert other.returncode != 0
    assert "define it the same way in both projects" in " ".join(other.output.split())
