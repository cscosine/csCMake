"""The quality targets of the build: coverage (csQuality.cmake, scripts/csCoverage.cmake)."""

from __future__ import annotations

import json
import subprocess
from pathlib import Path

import pytest

from tests.cmake.cmake_project import after_finalize, configure

pytestmark = pytest.mark.requires("cmake", "ninja")

# a library with a test in its tests/ folder; the test runs half() for a positive value only: lines 2 / 3 of Lib.cpp,
# branches 1 / 2 (llvm-cov: 4 of its 6 lines)
FILES = {
    "mylib/CMakeLists.txt": "cs_add_library(mylib STATIC Lib.cpp)\nadd_subdirectory(tests)\n",
    "mylib/Lib.cpp": "int half(int x) {\n  if (x < 0) {\n    return -1;\n  }\n  return x / 2;\n}\n",
    "mylib/tests/CMakeLists.txt": (
        "cs_add_executable(mylibTests TestLib.cpp)\n"
        "target_link_libraries(mylibTests PRIVATE mylib)\n"
        "add_test(NAME mylibTests COMMAND mylibTests)\n"
    ),
    "mylib/tests/TestLib.cpp": "int half(int);\nint main() { return half(4) == 2 ? 0 : 1; }\n",
}


def _body(configs: str, minimum: str = "") -> str:
    return (
        "enable_language(CXX)\n"
        f"cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG {configs}{minimum})\n"
        "add_subdirectory(mylib)\n"
        + after_finalize(
            """
if(TARGET coverage)
  cstest_report(coverage yes)
endif()
"""
        )
    )


def _build(project: Path, target: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["cmake", "--build", str(project / "build"), "--target", target], capture_output=True, text=True
    )


def _text(output: str) -> str:
    return " ".join(output.split())


@pytest.mark.parametrize(("configs", "present"), [("Debug Coverage", True), ("Debug Paranoid Sanitize", False)])
def test_the_coverage_targets_exist_with_the_coverage_configuration(
    tmp_path: Path, configs: str, present: bool
) -> None:
    result = configure(tmp_path, _body(configs), FILES)

    assert result.returncode == 0, result.output
    assert ("coverage" in result.reports) == present


def test_coverage_is_built_in_the_coverage_configuration_only(tmp_path: Path) -> None:
    result = configure(tmp_path, _body("Debug Coverage"), FILES)  # single-config, Debug
    assert result.returncode == 0, result.output

    build = _build(tmp_path, "coverage")

    assert build.returncode != 0
    assert "build it in the Coverage configuration" in _text(build.stdout + build.stderr)


@pytest.mark.requires("g++")
def test_coverage_needs_clang(tmp_path: Path) -> None:
    result = configure(
        tmp_path, _body("Debug Coverage"), FILES, args=["-DCMAKE_BUILD_TYPE=Coverage", "-DCMAKE_CXX_COMPILER=g++"]
    )
    assert result.returncode == 0, result.output

    build = _build(tmp_path, "coverage")

    assert build.returncode != 0
    assert "coverage needs Clang or AppleClang" in _text(build.stdout + build.stderr)


def _configure_with_clang(tmp_path: Path, minimum: str = "") -> None:
    result = configure(
        tmp_path,
        _body("Debug Coverage", minimum),
        FILES,
        args=["-DCMAKE_BUILD_TYPE=Coverage", "-DCMAKE_CXX_COMPILER=clang++"],
    )
    assert result.returncode == 0, result.output


@pytest.mark.requires("clang++")
def test_coverage_reports_the_library_not_its_tests(tmp_path: Path) -> None:
    """The report has the library, not its test; no minimum given (0): the report only; a failing test fails."""
    _configure_with_clang(tmp_path)
    out = tmp_path / "build" / "coverage"

    report = _build(tmp_path, "coverage")
    assert report.returncode == 0, report.stdout
    assert "lines 66.66 %, branches 50.00 % (minimum 0 %, 0 %)" in _text(report.stdout + report.stderr)
    assert (out / "html" / "index.html").is_file()
    lcov = (out / "coverage.lcov").read_text(encoding="utf-8")
    assert "Lib.cpp" in lcov and "TestLib.cpp" not in lcov
    assert json.loads((out / "summary.json").read_text(encoding="utf-8"))["branches"] == 50.0

    test = tmp_path / "mylib" / "tests" / "TestLib.cpp"
    test.write_text(test.read_text(encoding="utf-8").replace("== 2", "== 3"), encoding="utf-8")
    failing = _build(tmp_path, "coverage")
    assert failing.returncode != 0
    assert "the tests failed" in _text(failing.stdout + failing.stderr)
    assert not (out / "summary.json").exists()


@pytest.mark.requires("clang++")
@pytest.mark.parametrize(
    ("minimum", "below"),
    [
        (" COVERAGE_MINIMUM_LINES 66 COVERAGE_MINIMUM_BRANCHES 50", ""),
        (" COVERAGE_MINIMUM_LINES 70", "lines 66.66 % < 70 %"),
        (" COVERAGE_MINIMUM_BRANCHES 50.5", "branches 50.00 % < 50.5 %"),
    ],
    ids=["reached", "lines", "branches"],
)
def test_coverage_fails_below_the_minimum_of_the_project(tmp_path: Path, minimum: str, below: str) -> None:
    """The test covers 66.66 % of the lines of the library, 50 % of its branches."""
    _configure_with_clang(tmp_path, minimum)

    build = _build(tmp_path, "coverage")

    assert (build.returncode != 0) == bool(below), build.stdout
    if below:
        assert f"the coverage is below the minimum of the project: {below}" in _text(build.stdout + build.stderr)


def test_the_minimum_is_a_percent(tmp_path: Path) -> None:
    result = configure(tmp_path, _body("Debug Coverage", " COVERAGE_MINIMUM_LINES 101"), FILES)

    assert result.returncode != 0
    assert "COVERAGE_MINIMUM_LINES is a percent, 0 to 100, got 101" in _text(result.output)
