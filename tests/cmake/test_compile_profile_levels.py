"""The levels of checks cscmake_checks_basic / _standard / _strict: built with the compiler of the host
(csCompileProfilesShipped.cmake)."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

import pytest

from tests.cmake.cmake_project import configure

# GCC or Clang on PATH: the E1 / E2 examples below are errors there (MSVC has no counterpart of some of them)
pytestmark = [
    pytest.mark.requires("cmake", "ninja"),
    pytest.mark.skipif(sys.platform == "win32", reason="GCC / Clang command line"),
]

# a source per set of errors (E1: basic, E2: standard, E3: strict); E2 is an uninitialized read that GCC reports
# without optimization too (Debug)
SOURCES = {
    "e1.cpp": "struct B { virtual ~B() = default; virtual void f() {} };\nstruct D : B { void f() {} };\n",
    "e2.cpp": "int e2();\nint e2() { int x; return x; }\n",
    "e3.cpp": "int e3(long v);\nint e3(long v) { return v; }\n",
}


def _failing_sources(tmp_path: Path, profiles: str, use: str = "") -> set[str]:
    """The sources that fail to compile with the default profiles ``profiles`` (and ``use`` after the targets)."""
    body = (
        "enable_language(CXX)\n"
        "cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug\n"
        f"  DEFAULT_COMPILE_PROFILES {profiles})\n"
        "foreach(source e1 e2 e3)\n"
        "  cs_add_library(${source} OBJECT ${source}.cpp)\n"
        "endforeach()\n" + use
    )
    result = configure(tmp_path, body, SOURCES)
    assert result.returncode == 0, result.output
    failing = set()
    for source in ("e1", "e2", "e3"):
        build = subprocess.run(
            ["cmake", "--build", str(tmp_path / "build"), "--target", source], capture_output=True, text=True
        )
        if build.returncode != 0:
            failing.add(source)
    return failing


@pytest.mark.parametrize(
    ("level", "errors"),
    [
        ("cscmake_checks_basic", {"e1"}),
        ("cscmake_checks_standard", {"e1", "e2"}),
        ("cscmake_checks_strict", {"e1", "e2", "e3"}),
    ],
)
def test_each_level_makes_more_warnings_errors(tmp_path: Path, level: str, errors: set[str]) -> None:
    assert _failing_sources(tmp_path, level) == errors


@pytest.mark.parametrize("profiles", ["NONE", "cscmake_checks_none"])
def test_without_a_level_or_with_none_nothing_fails(tmp_path: Path, profiles: str) -> None:
    assert _failing_sources(tmp_path, profiles) == set()


def test_none_and_another_level_is_the_other_level(tmp_path: Path) -> None:
    assert _failing_sources(tmp_path, "cscmake_checks_none cscmake_checks_basic") == {"e1"}


def test_a_target_with_two_levels_gets_the_stricter(tmp_path: Path) -> None:
    """A folder at standard, one target raised to strict (cs_target_use_compile_profiles)."""
    use = "cs_target_use_compile_profiles(e3 cscmake_checks_strict)\n"

    assert _failing_sources(tmp_path, "cscmake_checks_standard", use) == {"e1", "e2", "e3"}


@pytest.mark.requires("clang++")
@pytest.mark.parametrize(("level", "fails"), [("cscmake_checks_standard", False), ("cscmake_checks_strict", True)])
def test_clang_checks_the_documentation_comments(tmp_path: Path, level: str, fails: bool) -> None:
    """A Doxygen comment naming no parameter: a warning of every level (Clang), an error in strict only."""
    body = (
        "enable_language(CXX)\n"
        "cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug\n"
        f"  DEFAULT_COMPILE_PROFILES {level})\n"
        "cs_add_library(doc OBJECT doc.cpp)\n"
    )
    source = "/// @brief Half.\n/// @param y the value\nint half(int x);\nint half(int x) { return x / 2; }\n"
    result = configure(tmp_path, body, {"doc.cpp": source}, args=["-DCMAKE_CXX_COMPILER=clang++"])
    assert result.returncode == 0, result.output

    build = subprocess.run(["cmake", "--build", str(tmp_path / "build")], capture_output=True, text=True)

    assert "-Wdocumentation" in build.stdout
    assert (build.returncode != 0) == fails, build.stdout
