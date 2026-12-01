"""The quality targets of the build: coverage and tidy (csQuality.cmake, scripts/csCoverage.cmake, csTidy*.cmake)."""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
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


def _is_gnu(compiler: str) -> bool:
    """compiler is on PATH and is GCC (on macOS, g++ is Apple Clang)."""
    if shutil.which(compiler) is None:
        return False
    version = subprocess.run([compiler, "--version"], capture_output=True, text=True, check=False).stdout
    return "Free Software Foundation" in version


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


@pytest.mark.skipif(not _is_gnu("g++"), reason="g++ is GCC")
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
def test_coverage_of_a_build_without_tests_says_so(tmp_path: Path) -> None:
    """A project listing Coverage with no add_test: a message naming the cause, not a failure of the tests."""
    files = {name: text for name, text in FILES.items() if "tests" not in name}
    files["mylib/CMakeLists.txt"] = "cs_add_library(mylib STATIC Lib.cpp)\n"
    result = configure(
        tmp_path, _body("Debug Coverage"), files, args=["-DCMAKE_BUILD_TYPE=Coverage", "-DCMAKE_CXX_COMPILER=clang++"]
    )
    assert result.returncode == 0, result.output

    build = _build(tmp_path, "coverage")

    assert build.returncode != 0
    assert "no tests in Coverage" in _text(build.stdout + build.stderr)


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


# --- tidy ------------------------------------------------------------------------------------------------------------

# the clang-tidy of the dev venv (pyproject.toml: the version the cs-project-template pins)
CLANG_TIDY = Path(sys.executable).parent / ("clang-tidy.exe" if sys.platform == "win32" else "clang-tidy")
TEMPLATE_CLANG_TIDY = """Checks: >
  -*,
  clang-analyzer-core.*,
  bugprone-*,
  modernize-use-nullptr
HeaderFilterRegex: '.*'
"""

# a strict library with a header, its basic test, a target at level none: per file, the findings and their level
TIDY_FILES = {
    ".clang-tidy": TEMPLATE_CLANG_TIDY,
    "mylib/CMakeLists.txt": (
        "cs_add_library(mylib STATIC Lib.cpp)\n"
        "cs_target_sources(mylib PUBLIC Lib.hpp)\n"
        "target_include_directories(mylib PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})\n"
        "add_subdirectory(tests)\n"
        "add_subdirectory(vendored)\n"
    ),
    # T3 (modernize-use-nullptr) in the header of the strict library: an error, whichever file includes it
    "mylib/Lib.hpp": "#pragma once\nnamespace mylib {\ninline int* nothing() { return 0; }\nint half(int x);\n}\n",
    "mylib/Lib.cpp": '#include "Lib.hpp"\nnamespace mylib {\nint half(int x) { return x / 2; }\n}\n',
    "mylib/tests/CMakeLists.txt": (
        "set(CSCMAKE_DEFAULT_COMPILE_PROFILES cscmake_checks_basic)\n"
        "cs_add_executable(mylibTests TestLib.cpp)\n"
        "target_link_libraries(mylibTests PRIVATE mylib)\n"
    ),
    # T3 in the basic test: a warning; T1 (a null dereference): an error
    "mylib/tests/TestLib.cpp": (
        '#include "Lib.hpp"\nint main() {\n  int* p = 0;\n  if (mylib::half(4) == 3) { return *p; }\n'
        "  return mylib::nothing() == nullptr ? 0 : 1;\n}\n"
    ),
    # level none: not analysed
    "mylib/vendored/CMakeLists.txt": (
        "set(CSCMAKE_DEFAULT_COMPILE_PROFILES cscmake_checks_none)\ncs_add_library(vendored STATIC Vendored.cpp)\n"
    ),
    "mylib/vendored/Vendored.cpp": "int vendored() {\n  int* p = 0;\n  return *p;\n}\n",
}


def _tidy_body() -> str:
    return (
        "enable_language(CXX)\n"
        "cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug\n"
        "  DEFAULT_COMPILE_PROFILES cscmake_checks_strict)\n"
        "add_subdirectory(mylib)\n" + after_finalize("if(TARGET tidy)\n  cstest_report(tidy yes)\nendif()\n")
    )


def test_the_tidy_target_needs_a_compile_database(tmp_path: Path) -> None:
    ninja = configure(tmp_path / "ninja", _tidy_body(), TIDY_FILES)
    without = configure(tmp_path / "without", _tidy_body(), TIDY_FILES, args=["-DCMAKE_EXPORT_COMPILE_COMMANDS=OFF"])

    assert ninja.returncode == 0, ninja.output
    assert "tidy" in ninja.reports
    assert without.returncode == 0, without.output
    assert "tidy" not in without.reports


@pytest.mark.skipif(not CLANG_TIDY.is_file(), reason="the clang-tidy of the dev venv")
def test_tidy_judges_each_finding_by_the_level_of_the_target_owning_its_file(tmp_path: Path) -> None:
    result = configure(tmp_path, _tidy_body(), TIDY_FILES, args=[f"-DCSCMAKE_CLANG_TIDY={CLANG_TIDY}"])
    assert result.returncode == 0, result.output

    build = _build(tmp_path, "tidy")

    assert build.returncode != 0
    findings = (tmp_path / "build" / "tidy" / "findings.txt").read_text(encoding="utf-8").splitlines()
    found = sorted(line.split(": ", 1)[1] for line in findings)
    assert found == [
        "error: Dereference of null pointer (loaded from variable 'p') [clang-analyzer-core.NullDereference] "
        "(mylibTests: basic)",
        "error: use nullptr [modernize-use-nullptr] (mylib: strict)",
        "warning: use nullptr [modernize-use-nullptr] (mylibTests: basic)",
    ]
    # the header, seen from both files of the build, once; the target at level none not analysed
    assert sum("Lib.hpp:3:32" in line for line in findings) == 1
    assert not any("Vendored.cpp" in line for line in findings)
    assert "[tidy] Debug: 2 errors, 1 warnings" in _text(build.stdout + build.stderr)


@pytest.mark.skipif(not CLANG_TIDY.is_file(), reason="the clang-tidy of the dev venv")
@pytest.mark.skipif(sys.platform == "win32", reason="symbolic links need a privilege on Windows")
def test_tidy_judges_the_headers_of_a_project_reached_through_a_symbolic_link(tmp_path: Path) -> None:
    """The sources through a link to their folder, the build folder outside it (a workspace of links): the findings in
    the headers are reported too."""
    (tmp_path / "real").mkdir()
    link = tmp_path / "workspace" / "project"
    link.parent.mkdir()
    link.symlink_to(tmp_path / "real", target_is_directory=True)
    build_dir = tmp_path / "workspace" / "build"
    result = configure(
        link, _tidy_body(), TIDY_FILES, args=["-B", str(build_dir), f"-DCSCMAKE_CLANG_TIDY={CLANG_TIDY}"]
    )
    assert result.returncode == 0, result.output

    build = subprocess.run(["cmake", "--build", str(build_dir), "--target", "tidy"], capture_output=True, text=True)

    findings = (build_dir / "tidy" / "findings.txt").read_text(encoding="utf-8")
    assert "Lib.hpp:3:32: error: use nullptr [modernize-use-nullptr] (mylib: strict)" in findings
    assert "[tidy] Debug: 2 errors, 1 warnings" in _text(build.stdout + build.stderr)


@pytest.mark.skipif(not CLANG_TIDY.is_file(), reason="the clang-tidy of the dev venv")
def test_tidy_passes_with_warnings_only(tmp_path: Path) -> None:
    files = dict(TIDY_FILES)
    files["mylib/Lib.hpp"] = files["mylib/Lib.hpp"].replace("return 0;", "return nullptr;")
    files["mylib/tests/TestLib.cpp"] = files["mylib/tests/TestLib.cpp"].replace("return *p;", "return 2;")
    result = configure(tmp_path, _tidy_body(), files, args=[f"-DCSCMAKE_CLANG_TIDY={CLANG_TIDY}"])
    assert result.returncode == 0, result.output

    build = _build(tmp_path, "tidy")

    assert build.returncode == 0, build.stdout + build.stderr
    assert "[tidy] Debug: 0 errors, 1 warnings" in _text(build.stdout + build.stderr)


def test_tidy_fails_without_clang_tidy(tmp_path: Path) -> None:
    result = configure(tmp_path, _tidy_body(), TIDY_FILES, args=["-DCSCMAKE_CLANG_TIDY=/nonexistent/clang-tidy"])
    assert result.returncode == 0, result.output

    build = _build(tmp_path, "tidy")

    assert build.returncode != 0
    assert "clang-tidy not found" in _text(build.stdout + build.stderr)


# --- cscmake-checks.json ---------------------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("configs", "compiler", "checks"),
    [
        (
            "Debug Paranoid Coverage Sanitize",
            "clang++",
            {"tidy": "Paranoid", "coverage": "Coverage", "sanitize": "Sanitize"},
        ),
        ("Debug Paranoid Coverage Sanitize", "g++", {"tidy": "Paranoid", "sanitize": "Sanitize"}),
        ("Debug Release", "clang++", {"tidy": "Debug"}),
    ],
    ids=["clang-all", "gcc-no-coverage", "none"],
)
def test_the_checks_of_the_build(tmp_path: Path, configs: str, compiler: str, checks: dict[str, str]) -> None:
    if shutil.which(compiler) is None or (compiler == "g++" and not _is_gnu(compiler)):
        pytest.skip(f"{compiler} not on PATH, or not GCC")
    # Ninja Multi-Config: the configuration of tidy is Paranoid when the build has it
    result = configure(
        tmp_path,
        _body(configs),
        FILES,
        args=["-G", "Ninja Multi-Config", f"-DCMAKE_CXX_COMPILER={compiler}"],
    )
    assert result.returncode == 0, result.output

    written = json.loads((tmp_path / "build" / "cscmake-checks.json").read_text(encoding="utf-8"))

    assert written == {"version": 1, "checks": {name: {"configuration": c} for name, c in checks.items()}}
