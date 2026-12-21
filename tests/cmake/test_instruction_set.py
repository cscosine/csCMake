"""The instruction set of the generic x64 variants of Linux: the flag of the presets, the check of
cs_initialize_project (config-architecture-variants.json, csInstructionSet.cmake)."""

from __future__ import annotations

import json
import os
import platform
import subprocess
from pathlib import Path

import pytest

from tests.cmake.cmake_project import REPO_ROOT

pytestmark = [
    pytest.mark.requires("cmake", "ninja", "g++"),
    pytest.mark.skipif(
        platform.system() != "Linux" or platform.machine() != "x86_64", reason="the presets of Linux x64"
    ),
]

PRESET = "csv1-linux-ubuntu24.04-x64-generic-gcc-default-ninjamulticonfig"
CMAKELISTS = """cmake_minimum_required(VERSION 3.31)
project(cstest VERSION 1.0.0 LANGUAGES CXX)
message(STATUS "CSTEST flags=${CMAKE_CXX_FLAGS}")
include(csCMake)
cs_initialize_project(NAMESPACE cstest CXX_STANDARD 17 DEFAULT_CONFIG Debug)
"""
FAILURE = "the preset is of a generic x64 machine"


def _configure(
    project: Path, cxxflags: str | None = None, setup_environment: dict[str, str] | None = None, *args: str
) -> subprocess.CompletedProcess[str]:
    """Configure a csCMake project in ``project`` with PRESET, ``CXXFLAGS`` in the environment of the user and
    ``setup_environment`` in its project setup."""
    presets = REPO_ROOT / "presets"
    setup = {
        "version": 10,
        "include": [(presets / "csCMakeProjectSetup.json").as_posix()],
        "configurePresets": [
            {
                "name": "cscmake-project-setup",
                "hidden": True,
                "binaryDir": "${sourceDir}/build",
                "cacheVariables": {"CMAKE_MODULE_PATH": REPO_ROOT.as_posix()},
                "environment": setup_environment or {},
            }
        ],
    }
    project.mkdir(exist_ok=True)
    (project / "CMakeLists.txt").write_text(CMAKELISTS, encoding="utf-8")
    (project / "csCMakeProjectSetup.json").write_text(json.dumps(setup), encoding="utf-8")
    include = {"version": 10, "include": [(presets / "csv1" / f"{PRESET}-base.json").as_posix()]}
    (project / "CMakePresets.json").write_text(json.dumps(include), encoding="utf-8")
    env = {k: v for k, v in os.environ.items() if k not in ("CFLAGS", "CXXFLAGS", "CSCMAKE_INSTRUCTION_SET")}
    if cxxflags is not None:
        env["CXXFLAGS"] = cxxflags
    return subprocess.run(
        ["cmake", "--preset", PRESET, *args], cwd=project, env=env, capture_output=True, text=True, check=False
    )


def _flags(result: subprocess.CompletedProcess[str]) -> list[str]:
    line = next(line for line in result.stdout.splitlines() if "CSTEST flags=" in line)
    return line.split("=", 1)[1].split()


def test_the_baseline_is_explicit(tmp_path: Path) -> None:
    result = _configure(tmp_path / "project")

    assert result.returncode == 0, result.stdout + result.stderr
    assert _flags(result) == ["-march=x86-64"]


def test_the_flags_of_the_user_are_kept(tmp_path: Path) -> None:
    result = _configure(tmp_path / "project", cxxflags="-DCSTEST_MINE")

    assert result.returncode == 0, result.stdout + result.stderr
    assert _flags(result) == ["-march=x86-64", "-DCSTEST_MINE"]


@pytest.mark.parametrize("option", ["-march=x86-64-v3", "-mavx2"])
def test_newer_processors_fail(tmp_path: Path, option: str) -> None:
    result = _configure(tmp_path / "project", cxxflags=option)

    assert result.returncode != 0
    assert FAILURE in " ".join(result.stderr.split())
    assert option in result.stderr


def test_a_build_folder_without_the_flag_fails(tmp_path: Path) -> None:
    """CXXFLAGS counts at the first configure only: the flags in the cache of the build folder are checked."""
    result = _configure(tmp_path / "project", None, None, "-DCMAKE_CXX_FLAGS=-march=x86-64-v3")

    assert result.returncode != 0
    assert "delete it and configure again" in " ".join(result.stderr.split())


def test_a_project_builds_for_newer_processors_on_purpose(tmp_path: Path) -> None:
    result = _configure(tmp_path / "project", None, {"CXXFLAGS": "-march=x86-64-v3", "CSCMAKE_INSTRUCTION_SET": ""})

    assert result.returncode == 0, result.stdout + result.stderr
    assert _flags(result) == ["-march=x86-64-v3"]
