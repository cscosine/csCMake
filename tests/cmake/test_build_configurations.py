"""Build configurations: a custom configuration based on a custom one (csBuildConfigurations.cmake)."""

from __future__ import annotations

from pathlib import Path

import pytest

from tests.cmake.cmake_project import after_finalize, configure

pytestmark = pytest.mark.requires("cmake", "ninja")

INIT = """
enable_language(CXX)
cs_initialize_project(
  NAMESPACE cstest
  CXX_STANDARD 17
  DEFAULT_CONFIG Debug Release
  CUSTOM_CONFIG Paranoid BASED_ON "Debug,Release," POSTFIX "dp"
  CUSTOM_CONFIG Coverage BASED_ON {coverage_base} POSTFIX "dc"
  DEFAULT_COMPILE_PROFILES NONE)
"""


def test_a_configuration_based_on_a_custom_one_gets_its_flags_and_imported_configurations(tmp_path: Path) -> None:
    body = (
        INIT.format(coverage_base="Paranoid")
        + """
cstest_report(flags "$CACHE{CMAKE_CXX_FLAGS_COVERAGE}")
cstest_report(map "${CMAKE_MAP_IMPORTED_CONFIG_COVERAGE}")
cstest_report(postfix "${CSCMAKE_COVERAGE_POSTFIX}")
cs_get_configuration_bases(Coverage bases)
cstest_report(bases "${bases}")
cs_get_configuration_bases(Paranoid bases)
cstest_report(paranoid_bases "${bases}")
cs_get_configuration_bases(Debug bases)
cstest_report(debug_bases "${bases}")
"""
    )
    result = configure(tmp_path, body, args=["-DCMAKE_CXX_FLAGS_PARANOID=-DPARANOID_FLAGS"])

    assert result.returncode == 0, result.output
    assert result.reports["flags"] == "-DPARANOID_FLAGS"
    # BASED_ON Paranoid alone: Paranoid, then the imported configurations of Paranoid
    assert result.report_list("map") == ["Paranoid", "Debug", "Release", ""]
    assert result.reports["postfix"] == "dc"
    assert result.report_list("bases") == ["Paranoid", "Debug"]
    assert result.report_list("paranoid_bases") == ["Debug"]
    assert result.report_list("debug_bases") == []


def test_the_imported_configurations_given_come_first(tmp_path: Path) -> None:
    body = (
        INIT.format(coverage_base='"Paranoid,Release,"')
        + 'cstest_report(map "${CMAKE_MAP_IMPORTED_CONFIG_COVERAGE}")\n'
    )
    result = configure(tmp_path, body)

    assert result.returncode == 0, result.output
    assert result.report_list("map") == ["Paranoid", "Release", "Debug", ""]


def test_the_base_must_be_defined_before(tmp_path: Path) -> None:
    body = """
cs_initialize_project(
  NAMESPACE cstest
  CXX_STANDARD 17
  DEFAULT_CONFIG Debug
  CUSTOM_CONFIG Coverage BASED_ON Paranoid POSTFIX "dc"
  CUSTOM_CONFIG Paranoid BASED_ON Debug POSTFIX "dp")
"""
    result = configure(tmp_path, body)

    assert result.returncode != 0
    assert "CUSTOM_CONFIG Coverage: BASED_ON Paranoid is not a configuration defined before it" in " ".join(
        result.output.split()
    )


def test_the_rules_of_a_custom_base_apply_to_the_configurations_based_on_it(tmp_path: Path) -> None:
    """CONFIGS Paranoid also stands for Coverage (based on Paranoid); CONFIGS Debug does not stand for Paranoid (based
    on Debug, a default configuration), nor for Coverage."""
    body = (
        INIT.format(coverage_base="Paranoid")
        + """
cs_add_compile_profile_rule(PROFILE p CONFIGS Paranoid COMPILE_DEFINITIONS PARANOID_RULE)
cs_add_compile_profile_rule(PROFILE p CONFIGS Debug COMPILE_DEFINITIONS DEBUG_RULE)
cs_add_compile_profile_rule(PROFILE p CONFIGS Coverage COMPILE_DEFINITIONS COVERAGE_RULE)
cs_add_library(lib STATIC lib.cpp)
cs_target_use_compile_profiles(lib p)
"""
        + after_finalize(
            """
get_target_property(value lib COMPILE_DEFINITIONS)
cstest_report(definitions "${value}")
"""
        )
    )
    result = configure(tmp_path, body, {"lib.cpp": "int lib() { return 0; }\n"})

    assert result.returncode == 0, result.output
    definitions = result.report_list("definitions")
    assert definitions == [
        "$<$<AND:$<CONFIG:Paranoid,Coverage>,$<COMPILE_LANGUAGE:CXX>>:PARANOID_RULE>",
        "$<$<AND:$<CONFIG:Debug>,$<COMPILE_LANGUAGE:CXX>>:DEBUG_RULE>",
        "$<$<AND:$<CONFIG:Coverage>,$<COMPILE_LANGUAGE:CXX>>:COVERAGE_RULE>",
    ]


def test_a_nested_project_defines_a_configuration_based_on_a_custom_one_the_same_way(tmp_path: Path) -> None:
    body = INIT.format(coverage_base="Paranoid") + "add_subdirectory(inner)\n"
    inner = """
project(inner VERSION 1.0.0 LANGUAGES CXX)
cs_initialize_project(
  NAMESPACE inner
  CXX_STANDARD 17
  CUSTOM_CONFIG Coverage BASED_ON {base} POSTFIX "dc")
"""
    same = configure(tmp_path / "same", body, {"inner/CMakeLists.txt": inner.format(base="Paranoid")})
    other = configure(tmp_path / "other", body, {"inner/CMakeLists.txt": inner.format(base="Debug")})

    assert same.returncode == 0, same.output
    assert other.returncode != 0
    assert "define it the same way in both projects" in " ".join(other.output.split())
