cmake_minimum_required(VERSION 3.20)

# CMake build for the MASM samples of "Assembly Language for x86 Processors"
# (8th edition). One build tree per target architecture, because MASM uses
# ml.exe for 32-bit and ml64.exe for 64-bit output:
#
#   cmake --preset x86 && cmake --build --preset x86-debug
#   cmake --preset x64 && cmake --build --preset x64-debug
#
# or, without the presets:
#
#   cmake -S . -B build/x86 -G "Visual Studio 17 2022" -A Win32
#   cmake --build build/x86 --config Debug
#
#   cmake -S . -B build/x64 -G "Visual Studio 17 2022" -A x64
#   cmake --build build/x64 --config Debug
#
# MASM only works with the Visual Studio generators. The Ninja and Makefile
# generators have no MASM build rule; they hand the linker flags to ml.exe and
# fail with "A1000: cannot open file" (this is why the IDE defaults do not work).
#
# CXX is enabled only so that CMake initialises the MSVC linker and its flag
# sets; the project contains no C++ sources. Everything the samples need is in
# this repository: Irvine.zip and the project archives are extracted on demand,
# so no external C:\Irvine installation is required.
#
# No tests are registered here; run the executables manually if needed.

# Fail before the compiler checks: a non-Visual-Studio generator cannot build
# MASM targets at all.
if(NOT CMAKE_GENERATOR MATCHES "^Visual Studio")
  message(FATAL_ERROR
    "Generator '${CMAKE_GENERATOR}' cannot build MASM targets.\n"
    "Configure with the Visual Studio generator instead, for example:\n"
    "  cmake -S . -B build/x64 -G \"Visual Studio 17 2022\" -A x64\n"
    "or use the shipped presets:\n"
    "  cmake --preset x64")
endif()

project(asmbook LANGUAGES CXX ASM_MASM)

if(NOT MSVC)
  message(FATAL_ERROR "Use a Visual Studio generator: ml/ml64 come from the MSVC toolset.")
endif()

if(CMAKE_VS_PLATFORM_NAME STREQUAL "Win32")
  set(ASMBOOK_ARCH x86)
elseif(CMAKE_VS_PLATFORM_NAME STREQUAL "x64")
  set(ASMBOOK_ARCH x64)
else()
  message(FATAL_ERROR "Unsupported platform '${CMAKE_VS_PLATFORM_NAME}': use -A Win32 or -A x64.")
endif()

# ---------------------------------------------------------------------------
# Repository archives
# ---------------------------------------------------------------------------
# The zip files are the source of truth for the sample trees; they are
# extracted into the source tree on first configure only.

function(asmbook_extract_if_missing archive sentinel)
  if(EXISTS "${sentinel}")
    return()
  endif()
  message(STATUS "Extracting ${archive}")
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E tar xf "${CMAKE_CURRENT_SOURCE_DIR}/${archive}"
    WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
    RESULT_VARIABLE result)
  if(result)
    message(FATAL_ERROR "cmake -E tar failed for ${archive} (exit code ${result}).")
  endif()
  if(NOT EXISTS "${sentinel}")
    message(FATAL_ERROR "${archive} did not provide ${sentinel}.")
  endif()
endfunction()

asmbook_extract_if_missing(Irvine.zip "${CMAKE_CURRENT_SOURCE_DIR}/Irvine/Irvine32.inc")

set(ASMBOOK_IRVINE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/Irvine"
    CACHE PATH "Irvine library directory (headers and .lib/.obj files)")

# ---------------------------------------------------------------------------
# Sample targets
# ---------------------------------------------------------------------------

# Adds one MASM executable assembled from a single .asm file.
function(asmbook_add_sample target source)
  add_executable(${target} "${source}")
  target_include_directories(${target} PRIVATE "${ASMBOOK_IRVINE_DIR}")
  target_link_libraries(${target} PRIVATE kernel32.lib)
  target_link_options(${target} PRIVATE /SUBSYSTEM:CONSOLE)
  target_compile_options(${target} PRIVATE $<$<CONFIG:Debug>:/Zi>)

  if(ASMBOOK_ARCH STREQUAL "x86")
    # ml needs /coff, and Irvine32.lib has no SEH handlers.
    target_compile_options(${target} PRIVATE /coff)
    target_link_options(${target} PRIVATE /SAFESEH:NO)
  else()
    # The 64-bit samples have no CRT startup code; "main" is the entry point.
    target_link_options(${target} PRIVATE /ENTRY:main)
  endif()
endfunction()

if(ASMBOOK_ARCH STREQUAL "x86")
  asmbook_extract_if_missing(Project32_VS2022.zip
    "${CMAKE_CURRENT_SOURCE_DIR}/Project32_VS2022/Project.vcxproj")

  # Plain Win32 console program (chapter 3).
  asmbook_add_sample(AddTwo  "${CMAKE_CURRENT_SOURCE_DIR}/Project32_VS2022/AddTwo.asm")

  # Console program that calls the Irvine32 library (DumpRegs).
  asmbook_add_sample(AddSub2 "${CMAKE_CURRENT_SOURCE_DIR}/Project32_VS2022/AddSub2.asm")
  target_link_libraries(AddSub2 PRIVATE "${ASMBOOK_IRVINE_DIR}/Irvine32.lib" user32.lib)
else()
  asmbook_extract_if_missing(Project64_VS2022.zip
    "${CMAKE_CURRENT_SOURCE_DIR}/Project64_VS2022/Project64.vcxproj")

  # 64-bit console program (chapter 3, section 3.6).
  asmbook_add_sample(AddTwoSum_64
    "${CMAKE_CURRENT_SOURCE_DIR}/Project64_VS2022/AddTwoSum_64.asm")
endif()

# ---------------------------------------------------------------------------
# Every sample in the book's Examples tree
# ---------------------------------------------------------------------------
# One target per program (or per source file for library / C-mixed samples);
# see cmake/AsmSamples.cmake for the rules.
include(cmake/AsmSamples.cmake)
asmbook_add_book_samples("${CMAKE_CURRENT_SOURCE_DIR}/Irvine/Examples")