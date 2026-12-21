"""Position independent code of the targets, set by cs_add_library / cs_add_executable (csTargets.cmake)."""

from __future__ import annotations

import sys
from pathlib import Path

import pytest

from tests.cmake.cmake_project import configure

# the targets compile: a C++ compiler on PATH (on Windows: the Visual Studio developer environment)
pytestmark = pytest.mark.requires("cmake", "ninja")

FILES = {"lib.cpp": "int lib() { return 0; }\n", "main.cpp": "int main() { return 0; }\n"}
TARGETS = """
{before_targets}
cs_add_library(static_lib STATIC lib.cpp)
cs_add_library(object_lib OBJECT lib.cpp)
cs_add_library(shared_lib SHARED lib.cpp)
cs_add_library(interface_lib INTERFACE)
cs_add_executable(app main.cpp)
{after_targets}
foreach(target static_lib object_lib shared_lib interface_lib app)
  get_target_property(pic ${{target}} POSITION_INDEPENDENT_CODE)
  cstest_report(${{target}} "${{pic}}")
endforeach()
cstest_report(pie_checked "${{CMAKE_CXX_LINK_PIE_SUPPORTED}}")
"""
# not set: the compiler's default
UNSET = "pic-NOTFOUND"


def _configure(  # type: ignore[no-untyped-def]
    tmp_path: Path,
    before_init: str = "",
    before_targets: str = "",
    after_targets: str = "",
    args: list[str] | None = None,
):
    body = (
        "enable_language(CXX)\n"
        + before_init
        + "cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug)\n"
        + TARGETS.format(before_targets=before_targets, after_targets=after_targets)
    )
    result = configure(tmp_path, body, FILES, args=args)
    assert result.returncode == 0, result.output
    return result


def test_default(tmp_path: Path) -> None:
    result = _configure(tmp_path)

    assert result.reports["static_lib"] == "ON"
    assert result.reports["object_lib"] == "ON"
    assert result.reports["app"] == "ON"
    assert result.reports["shared_lib"] == "True"  # CMake's own
    assert result.reports["interface_lib"] == UNSET
    # the PIE link check ran (its result depends on the platform)
    assert result.reports["pie_checked"] != ""


@pytest.mark.skipif(sys.platform != "linux", reason="the -fPIC / -pie flags of GCC and Clang on Linux")
def test_flags_on_linux(tmp_path: Path) -> None:
    _configure(tmp_path)

    build_ninja = (tmp_path / "build" / "build.ninja").read_text(encoding="utf-8")
    static_flags = next(line for line in build_ninja.splitlines() if "-fPIC" in line or "-fPIE" in line)
    assert "-fPIC" in static_flags
    app_link = build_ninja[build_ninja.index("build bin/appd:") :].split("\n\n", 1)[0]
    assert "-pie" in app_link.split()


def test_off_with_the_cache_variable(tmp_path: Path) -> None:
    result = _configure(tmp_path, args=["-DCSCMAKE_POSITION_INDEPENDENT_CODE=OFF"])

    assert {result.reports[t] for t in ("static_lib", "object_lib", "app")} == {UNSET}


def test_off_for_a_folder(tmp_path: Path) -> None:
    """The value of the folder when the target is created."""
    result = _configure(tmp_path, before_targets="set(CSCMAKE_POSITION_INDEPENDENT_CODE OFF)\n")

    assert result.reports["static_lib"] == UNSET


def test_the_own_value_of_a_target_wins(tmp_path: Path) -> None:
    result = _configure(tmp_path, after_targets="set_target_properties(app PROPERTIES POSITION_INDEPENDENT_CODE OFF)\n")

    assert result.reports["app"] == "OFF"
    assert result.reports["static_lib"] == "ON"


def test_the_project_cmake_position_independent_code_wins(tmp_path: Path) -> None:
    result = _configure(tmp_path, before_init="set(CMAKE_POSITION_INDEPENDENT_CODE OFF)\n")

    assert {result.reports[t] for t in ("static_lib", "object_lib", "app")} == {"OFF"}
