# 本机构建与调试指南（MASM / Irvine 示例）

适用对象：本仓库中的《Assembly Language for x86 Processors》第 8 版示例（`Project32_*`、`Project64_*`、`Irvine/`）。

本机环境（已核对）：

| 项目 | 值 |
| --- | --- |
| 操作系统 | Windows 10.0.26300（26100 内核家族，64 位栈对齐规则适用，见 5.1） |
| Visual Studio | VS2022 17.13（`C:\Program Files\Microsoft Visual Studio\2022\Enterprise`） |
|  | VS2026 18.10（`C:\Program Files\Microsoft Visual Studio\18\Enterprise`） |
| 已装 MSVC 工具集 | 14.29（v142）、14.38、14.43（v143）；v145 随 VS2026 |
| CMake | 3.30.8（`C:\Program Files\CMake`） |
| Irvine 库 | 仓库内 `Irvine/`，由 `Irvine.zip` 解压；**不再使用 `C:\Irvine`** |
| 命令行调试器 | 未安装 cdb/windbg（`Windows Kits\10\Debuggers\x64` 下只有 dbghelp 等 DLL） |

## 0. 一次性准备

库和示例的全部文件都在仓库里，`Irvine.zip`、`Project32_VS2022.zip`、`Project64_VS2022.zip` 是唯一事实来源；缺目录时 CMake 会自动解压到仓库根（`Irvine/`、`Project32_VS2022/`…），已存在则跳过。也可以手工解压：

```powershell
cd D:\develops\git\github\asm\asmbook
Expand-Archive -LiteralPath Irvine.zip -DestinationPath .        # 得到 Irvine\
Expand-Archive -LiteralPath Project32_VS2022.zip -DestinationPath .
Expand-Archive -LiteralPath Project64_VS2022.zip -DestinationPath .
```

注意：仓库自带的 `.vcxproj` 里仍然写死 `c:\Irvine`，直接打开原始 `.sln` 会报 `LNK1104: 无法打开文件"irvine32.lib"`。**用 CMake 生成的解决方案构建和调试，就不会碰这个路径**（见第 1 节）。

## 1. CMake 构建（推荐）

每套架构单独一个构建目录：32 位用 `ml.exe`，64 位用 `ml64.exe`，由生成器平台决定。

```powershell
cd D:\develops\git\github\asm\asmbook

# 预设（CMakePresets.json），推荐
cmake --preset x86 ; cmake --build --preset x86-debug
cmake --preset x64 ; cmake --build --preset x64-debug

# 或者手写参数
cmake -S . -B build/x86 -G "Visual Studio 17 2022" -A Win32
cmake --build build/x86 --config Debug
cmake -S . -B build/x64 -G "Visual Studio 17 2022" -A x64
cmake --build build/x64 --config Debug
```

产物：

| 目标 | 架构 | 路径 |
| --- | --- | --- |
| `AddTwo` | x86 | `build/x86/Debug/AddTwo.exe` |
| `AddSub2` | x86（链接 `Irvine32.lib`） | `build/x86/Debug/AddSub2.exe` |
| `AddTwoSum_64` | x64 | `build/x64/Debug/AddTwoSum_64.exe` |

除这 3 个手写目标外，`cmake/AsmSamples.cmake` 会把 `Irvine/Examples` 里**所有**样本都纳入构建：

- 单个 `main PROC` 的文件 → 各自一个 exe（目标名形如 `asm_ch05_32_bit_RevStr`）
- 多模块目录（只有一个 `main`）→ 合成一个 exe（如 `ModSum`、`Binary_Search`）
- 32 位 / 64 位库源码与 C 混合样本 → 汇编成 object 库（`asm_*`）
- 16 位实模式样本 → `ml /c /omf` 汇编成 OMF obj（不链接，DOS 链接参数由 `make16_*.bat` 决定）

CI 实测：x86 树 129 个 exe + 37 个 16 位 obj，x64 树 17 个 exe（以 CI 实测为准）。少数上游文件无法汇编（`ch08/Smallint.asm` 的 `PROC` 缺过程名、`ch11/TimingLoop.asm` 注释前缺分号）以及 `ch13/ArraySum_bak` 里编译器生成的清单文件，已列入 `ASMBOOK_EXCLUDED` 并附原因。

要点：

- **只能用 Visual Studio 生成器**。CMake 的 Ninja / Makefile 生成器没有 MASM 规则，会把链接选项塞给 `ml64.exe` 并报 `A1000: cannot open file`；脚本在第 6 行就会直接拦下非 VS 生成器。
- `CMakeLists.txt` 里开启了 `CXX` 语言只是为了让 CMake 初始化 MSVC 链接器及其标志；仓库没有 C++ 源码。
- MASM 头文件搜索路径来自 `ASMBOOK_IRVINE_DIR`（默认仓库内 `Irvine/`），可用 `-DASMBOOK_IRVINE_DIR=<目录>` 覆盖。
- 32 位链接必须 `/SAFESEH:NO`（`Irvine32.lib` 没有 SEH 表）；64 位必须 `/ENTRY:main`（样本没有 CRT 启动代码）。这些已在脚本里设置。
- **不注册任何测试**：没有 `enable_testing()` / `add_test`，`ctest` 是空的；需要运行时手工执行 exe。

### CLion

CLion 默认用 Ninja（`-G Ninja`），对它来说 `CMAKE_VS_PLATFORM_NAME` 为空，而且 Ninja 根本编不了 MASM，所以必须换成 VS 生成器。两种做法：

1. **用预设**（推荐）：`设置 | 构建、执行、部署 | CMake` 里启用预设配置文件，或在 CMake 选项填 `--preset x64`（32 位用 `--preset x86`）。预设默认是禁用状态，需要手动勾选。
2. **改生成器**：同一页的 `生成器` 选 `Visual Studio 17 2022`，并确保架构是 `x64` / `Win32`。

切换生成器后执行 `工具 | CMake | 重置 CMake 缓存并重新加载`，否则旧的 Ninja 缓存会继续被使用。

## 2. 用 Visual Studio 调试

1. 打开 CMake 生成的解决方案：`build/x86/asmbook.sln`（32 位）或 `build/x64/asmbook.sln`（64 位）。不要用仓库里的原始 `.sln`，它指向 `c:\Irvine`。
2. 配置选 **Debug**；平台由构建目录决定，不需要再改。
3. 在 `main PROC` 后第一条指令、`mov sum,rax` / `mov finalVal,eax` 这类写入行按 **F9** 下断点。
4. **F5** 启动调试；**F10** 逐过程、**F11** 逐语句、**Shift+F11** 跳出、**Ctrl+F10** 运行到光标处、**Shift+F5** 停止。
5. 菜单 **调试 > 窗口** 打开需要的视图：
   - **寄存器**：`EAX/RAX`、`RIP`、`RSP`、标志位
   - **内存 > 内存 1**：地址栏输入 `&finalVal` 或 `&sum`
   - **反汇编**：源码与机器码对照（例如确认 `mov sum,rax` 是 RIP 相对寻址）
   - **调用堆栈**、**监视**：64 位样本没有 CRT，栈很浅属正常

预期观察点：

| 样本 | 观察位置 | 预期 |
| --- | --- | --- |
| `AddTwo.asm`（32 位） | 调用 `ExitProcess` 前 | `EAX = 0000000Bh`（5+6） |
| `AddSub2.asm`（32 位） | `mov finalVal,eax` 之后 | `finalVal = 00030000h`；`DumpRegs` 在控制台打印寄存器 |
| `AddTwoSum_64.asm`（64 位） | `mov sum,rax` 之后 | `RAX = 000000000000000Bh`，`sum` 同为 0Bh |

CMake 的 Debug 配置已加 `/Zi`，exe 与 pdb 在 `build/<arch>/Debug/` 同目录；汇编列表文件（`.lst`）仍由原始工程的 `AssembledCodeListingFile` 设置产生，CMake 构建不生成。

## 3. 命令行汇编 + 链接 + VS 调试

适合逐个验证单个 `.asm`，也便于区分“代码问题”还是“工程配置问题”。

32 位（库路径改成仓库内的 `Irvine`）：

```bat
call "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars32.bat"
ml /c /coff /Zi /Fl /Fo AddTwo.obj AddTwo.asm
link /DEBUG /SUBSYSTEM:CONSOLE /SAFESEH:NO /OUT:AddTwo.exe AddTwo.obj ^
     irvine32.lib user32.lib kernel32.lib /LIBPATH:D:\develops\git\github\asm\asmbook\Irvine
devenv /debugexe AddTwo.exe
```

64 位（注意 `/ENTRY:main`）：

```bat
call "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat"
ml64 /c /Zi /Fl /Fo AddTwoSum_64.obj AddTwoSum_64.asm
link /DEBUG /SUBSYSTEM:CONSOLE /ENTRY:main /OUT:AddTwoSum_64.exe AddTwoSum_64.obj
devenv /debugexe AddTwoSum_64.exe
```

`devenv /debugexe` 以“无工程调试”打开 exe，因为有 `/Zi`，断点可直接下在 `.asm` 源码行。核对位数：

```bat
dumpbin /headers AddTwo.exe | findstr machine
:: 14C = x86，8664 = x64
```

## 4. 命令行调试器（可选，需先安装）

本机没有 cdb/windbg。安装：Visual Studio Installer > 修改 > 单个组件，勾选 **Debugging Tools for Windows**；或用 Windows SDK 安装器勾选同名组件，装好后在 `C:\Program Files (x86)\Windows Kits\10\Debuggers\x64\cdb.exe`。

```bat
cdb -o -g AddTwo.exe
0:000> bp AddTwo!main
0:000> g
0:000> r              :: 寄存器
0:000> u .            :: 反汇编
0:000> p              :: 单步（逐过程）
0:000> t              :: 单步（逐指令）
0:000> dd finalVal L4 :: 32 位看 4 个 dword
0:000> dq sum L4      :: 64 位看 4 个 qword
```

## 5. 本仓库特有的坑

### 5.1 64 位样本在 26100+ 直接崩溃（0xC0000005）

现象：编译链接都成功，运行立刻退出，`%ERRORLEVEL% = -1073741819`。CI 的 Windows Server 2025（build 26100）已实测复现；本机 10.0.26300 属同一内核家族，按同样方式处理。

原因：教材 64 位模板在入口 `main` 里直接 `call ExitProcess`，既没有把 `RSP` 对齐到 16 字节，也没有预留 32 字节影子空间，不符合 Win64 ABI；从 Windows 11 24H2（26100）起，`ExitProcess` 内部 `wil` 代码使用 `movdqa` 对齐写，于是访问违例。

处理（CMake 与 CI 都不改写源码，需手动加在样本里）：

```asm
main proc
    sub rsp,28h        ; 32 字节影子空间 + 8 字节对齐
    mov rax,5
```

### 5.2 Project64_VS2019 的工程文件没有 MASM 源项

`Project64_VS2019\Project64_VS2015.vcxproj` 里没有任何 `<MASM Include=...>`（压缩包原件即如此），MSBuild 只链接不汇编，报 `LNK2019/LNK1561 unresolved external symbol main`。手工补在 `Microsoft.Cpp.targets` 导入前：

```xml
  <ItemGroup>
    <MASM Include="AddTwoSum_64.asm" />
  </ItemGroup>
```

### 5.3 Project32_VS2019 汇编的是 temp.asm

原包如此，工程里挂的不是 `AddTwo.asm`；CMake 直接按文件路径选源，不受影响。

### 5.4 库路径

CMake 一律用仓库内 `Irvine/`；只有直接打开原始 `.vcxproj` 时才需要把 `MASM IncludePaths` 与 `Linker AdditionalLibraryDirectories` 里的 `c:\Irvine` 改成仓库路径（或建一个目录联接）。`C:\Irvine` 不再是必需项。

### 5.5 32 位链接必须关闭 SAFESEH

`Irvine32.lib` 没有 SEH 表，忘了会报 `LNK2026: 模块对于 SAFE SEH 映像是不安全的`（原始工程用 `ImageHasSafeExceptionHandlers=false`，CMake 用 `/SAFESEH:NO`）。

### 5.6 32/64 位输出目录不同

CMake 构建：`build/x86/<Config>/`、`build/x64/<Config>/`；原始工程：32 位在 `<工程>\Debug\`、64 位在 `<工程>\x64\Debug\`。“生成成功但行为没变”时先确认跑的是哪个 exe。

## 6. 常见错误对照

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `LNK1104 无法打开 irvine32.lib` | 打开的是仓库原始 `.sln`，仍指向 `c:\Irvine` | 用 CMake 生成的解决方案，或改工程里的库路径 |
| `LNK2019 无法解析的外部符号 main` | 64 位工程缺 MASM 项 / 缺 `/ENTRY:main` | 见 5.2、第 1/3 节 |
| `LNK2026 SAFE SEH` | 未关 SAFESEH | `/SAFESEH:NO` |
| 运行即 `0xC0000005`（64 位） | 入口栈未对齐 | 见 5.1 |
| 断点灰色、提示“尚未为该文档加载任何符号” | 用了 Release，或 exe 与 pdb 不在一起 | 切 Debug 重新生成 |
| 反汇编与源码行错位 | 优化过的 Release 二进制 | 用 Debug 配置调试 |
| `ml`/`ml64`/`link` 找不到 | 没进开发者命令提示 | 先执行 `vcvars32.bat` / `vcvars64.bat` |
| CMake 配置报 `CMAKE_EXE_LINKER_FLAGS` 缺失 | `project()` 只启用了 `ASM_MASM` | 保持 `LANGUAGES CXX ASM_MASM` |

## 7. 快速自检

```powershell
cd D:\develops\git\github\asm\asmbook
# 库在位（仓库内，不再看 C:\Irvine）
Test-Path .\Irvine\Irvine32.lib, .\Irvine\Irvine64.obj
# 构建产物位数（14C = x86，8664 = x64）
cmd /c '"C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat" && dumpbin /headers .\build\x64\Debug\AddTwoSum_64.exe | findstr machine'
```

相关文件：`CMakeLists.txt`（本机构建）、`.github/workflows/build-run-vs-matrix.yml`（VS2019/2022/2026 × x86/x64 的 CI 矩阵，5.1、5.2 两处修复在 CI 中自动执行）。