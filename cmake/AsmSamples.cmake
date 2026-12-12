# Discovers the samples under Irvine/Examples and registers one CMake target per
# program (or per source file, when the file belongs to a multi-module or mixed
# C/C++ project).
#
# Rules
#   * Only sources for the current build tree are registered: the x86 tree
#     builds 32-bit and 16-bit sources, the x64 tree builds 64-bit sources.
#   * 16-bit real-mode samples are assembled with "ml -omf" through a custom
#     command. They are not linked: the DOS linker (Irvine/link16.exe) needs
#     per-sample options (COM vs EXE, stack, segments) applied by make16_*.bat.
#   * A 32-bit or 64-bit file that defines "main PROC" becomes an executable.
#   * A directory that holds several modules with exactly one "main PROC"
#     becomes one executable built from all of them.
#   * Anything else (library sources, C/C++ mixed samples) is assembled into an
#     object library, which still proves that the source assembles.

# Samples that do not assemble as shipped (upstream typos), or library sources
# that their own makeLib.bat builds. Kept out of the build with a note in the CI
# summary; paths are relative to Irvine/Examples.
set(ASMBOOK_EXCLUDED
  "Lib16/Irvine16.asm"          # 16-bit library source, built by Lib16/makeLib.bat
  "Lib16/floatio.asm"           # ditto
  "ch08/32 bit/Smallint.asm"    # "PROC" without a procedure name (book typo)
  "ch11/TimingLoop.asm"         # missing ";" before the inline comment (book typo)
  "ch13/ArraySum_bak/"          # compiler-generated .asm listings, not source
  "ch08/32 bit/public_and_extern/sub2.asm"  # spare module, not in Masm.vcxproj
)

# Detects the target architecture from the file content and path.
function(_asmbook_detect_arch file out_arch)
  file(READ "${file}" _text)
  string(TOLOWER "${file}" _path)
  string(TOLOWER "${_text}" _text)

  if(_text MATCHES "\\.model[ \t]+flat")
    set(_arch x86)
  elseif(_text MATCHES "irvine16\\.inc" OR
         _text MATCHES "\\.model[ \t]+(tiny|small|compact|medium|large|huge)" OR
         _text MATCHES "dgroup")
    set(_arch 16bit)
  elseif(_path MATCHES "64[- ]?bit|lib64|project64|_64\\.asm")
    set(_arch x64)
  elseif(_path MATCHES "ch1[5-7]")
    set(_arch 16bit)
  else()
    set(_arch x86)
  endif()

  set(${out_arch} "${_arch}" PARENT_SCOPE)
endfunction()

# Builds a unique target name from the path relative to the Examples root.
function(_asmbook_target_name root file out_name)
  file(RELATIVE_PATH _rel "${root}" "${file}")
  string(REGEX REPLACE "\\.[Aa][Ss][Mm]$" "" _rel "${_rel}")
  string(REGEX REPLACE "[^A-Za-z0-9]+" "_" _name "${_rel}")
  set(${out_name} "asm_${_name}" PARENT_SCOPE)
endfunction()

# Compile settings for one architecture (used by executables and object targets).
function(_asmbook_compile target arch)
  target_include_directories(${target} PRIVATE "${ASMBOOK_IRVINE_DIR}")
  target_compile_options(${target} PRIVATE $<$<CONFIG:Debug>:/Zi>)
  if(arch STREQUAL "x86")
    target_compile_options(${target} PRIVATE /coff)
  endif()
endfunction()

# Link settings for one architecture.
function(_asmbook_link target arch)
  if(arch STREQUAL "x86")
    target_link_libraries(${target} PRIVATE
      "${ASMBOOK_IRVINE_DIR}/Irvine32.lib" user32.lib kernel32.lib)
    target_link_options(${target} PRIVATE /SUBSYSTEM:CONSOLE /SAFESEH:NO)
  elseif(arch STREQUAL "x64")
    # Irvine64.obj holds the 64-bit library; its ADDR32 relocations need
    # /LARGEADDRESSAWARE:NO, exactly as in the book's project files.
    target_link_libraries(${target} PRIVATE
      "${ASMBOOK_IRVINE_DIR}/Irvine64.obj" kernel32.lib)
    target_link_options(${target} PRIVATE
      /SUBSYSTEM:CONSOLE /ENTRY:main /LARGEADDRESSAWARE:NO)
  endif()
endfunction()

# 16-bit: assemble only, with the segmented (OMF) output format.
function(_asmbook_add_16bit_object root file)
  _asmbook_target_name("${root}" "${file}" _name)
  get_filename_component(_dir "${file}" DIRECTORY)
  set(_obj "${CMAKE_CURRENT_BINARY_DIR}/${_name}.obj")
  add_custom_command(
    OUTPUT "${_obj}"
    COMMAND "${CMAKE_ASM_MASM_COMPILER}" /nologo /c /omf
            "/I${ASMBOOK_IRVINE_DIR}" "/I${_dir}" "/Fo${_obj}" "${file}"
    DEPENDS "${file}"
    COMMENT "Assembling 16-bit ${_name}.asm"
    VERBATIM)
  add_custom_target(${_name} ALL DEPENDS "${_obj}")
endfunction()

# One executable from one or more sources.
function(_asmbook_add_program root arch)
  set(_sources ${ARGN})
  list(GET _sources 0 _first)
  _asmbook_target_name("${root}" "${_first}" _name)
  add_executable(${_name} ${_sources})
  _asmbook_compile(${_name} "${arch}")
  _asmbook_link(${_name} "${arch}")
endfunction()

# One object library from a single source.
function(_asmbook_add_object root file arch)
  _asmbook_target_name("${root}" "${file}" _name)
  add_library(${_name} OBJECT "${file}")
  _asmbook_compile(${_name} "${arch}")
  get_filename_component(_dir "${file}" DIRECTORY)
  target_include_directories(${_name} PRIVATE "${_dir}")
endfunction()

function(asmbook_add_book_samples root)
  if(ASMBOOK_ARCH STREQUAL "x86")
    set(_allowed x86 16bit)
  else()
    set(_allowed x64)
  endif()

  file(GLOB_RECURSE _files "${root}/*.asm")
  list(SORT _files)

  set(_dirs)
  foreach(_f ${_files})
    get_filename_component(_d "${_f}" DIRECTORY)
    list(APPEND _dirs "${_d}")
  endforeach()
  list(REMOVE_DUPLICATES _dirs)

  foreach(_dir ${_dirs})
    file(GLOB _asm "${_dir}/*.asm")
    list(SORT _asm)
    file(GLOB _mixed "${_dir}/*.cpp" "${_dir}/*.c")

    # Keep the sources this build tree can actually assemble.
    set(_sources)
    foreach(_f ${_asm})
      file(RELATIVE_PATH _rel "${root}" "${_f}")
      set(_skip FALSE)
      foreach(_item ${ASMBOOK_EXCLUDED})
        string(FIND "${_rel}" "${_item}" _pos)
        if(_pos EQUAL 0)
          set(_skip TRUE)
        endif()
      endforeach()
      if(_skip)
        continue()
      endif()
      _asmbook_detect_arch("${_f}" _a)
      if(_a IN_LIST _allowed)
        list(APPEND _sources "${_f}")
      endif()
    endforeach()
    if(NOT _sources)
      continue()
    endif()

    # Library sources (Irvine32.asm, Irvine64.asm, floatio.asm) are always
    # assembled on their own; linking uses the prebuilt .lib/.obj instead.
    set(_programs)
    foreach(_f ${_sources})
      get_filename_component(_leaf "${_f}" NAME)
      if(_leaf MATCHES "^(Irvine16|Irvine32|Irvine64|floatio)\\.asm$")
        _asmbook_detect_arch("${_f}" _arch)
        _asmbook_add_object("${root}" "${_f}" "${_arch}")
      else()
        list(APPEND _programs "${_f}")
      endif()
    endforeach()
    if(NOT _programs)
      continue()
    endif()

    set(_mains)
    set(_archs)
    foreach(_f ${_programs})
      file(READ "${_f}" _text)
      if(_text MATCHES "main[ \t]+[Pp][Rr][Oo][Cc]")
        list(APPEND _mains "${_f}")
      endif()
      _asmbook_detect_arch("${_f}" _a)
      list(APPEND _archs "${_a}")
    endforeach()
    list(REMOVE_DUPLICATES _archs)

    list(LENGTH _programs _n_sources)
    list(LENGTH _mains _n_mains)
    list(LENGTH _archs _n_archs)

    # Several modules that form one program.
    if(_n_sources GREATER 1 AND _n_mains EQUAL 1 AND NOT _mixed AND _n_archs EQUAL 1)
      list(GET _archs 0 _arch)
      if(_arch STREQUAL "16bit")
        foreach(_f ${_programs})
          _asmbook_add_16bit_object("${root}" "${_f}")
        endforeach()
      else()
        _asmbook_add_program("${root}" "${_arch}" ${_programs})
      endif()
      continue()
    endif()

    # Individual programs and plain sources.
    foreach(_f ${_programs})
      _asmbook_detect_arch("${_f}" _arch)
      if(_arch STREQUAL "16bit")
        _asmbook_add_16bit_object("${root}" "${_f}")
      elseif("${_f}" IN_LIST _mains AND NOT _mixed)
        _asmbook_add_program("${root}" "${_arch}" "${_f}")
      else()
        _asmbook_add_object("${root}" "${_f}" "${_arch}")
      endif()
    endforeach()
  endforeach()
endfunction()