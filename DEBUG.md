# 本机调试指南（MASM / Irvine 示例）

适用对象：本仓库中的《Assembly Language for x86 Processors》第 8 版示例工程（`Project32_VS2019|2022|2026`、`Project64_VS2019|2022|2026`）。

本机环境（已核对）：

| 项目 | 值 |
| --- | --- |
| 操作系统 | Windows 10.0.26300（26100 内核家族，64 位栈对齐规则适用，见 4.1） |
| Visual Studio | VS2022 17.13（`C:\Program Files\Microsoft Visual Studio\2022\Enterprise`） |
|  | VS2026 18.10（`C:\Program Files\Microsoft Visual Studio\18\Enterprise`） |
| 已装 MSVC 工具集 | 14.29（v142）、14.38、14.43（v143）；v145 随 VS2026 |
| Irvine 库 | `C:\Irvine` **不存在**，需先按第 0 步解压 |
| 命令行调试器 | 未安装 cdb/windbg（`Windows Kits\10\Debuggers\x64` 下只有 dbghelp 等 DLL） |

## 0. 一次性准备

1）解压 Irvine 库到 `C:\Irvine`。工程文件的 `MASM IncludePaths` 和 `Linker AdditionalLibraryDirectories` 都写死 `c:\Irvine`，缺了会 `LNK1104: 无法打开文件"irvine32.lib"`。

```powershell
Expand-Archive -LiteralPath Irvine.zip -DestinationPath C:\
Test-Path C:\Irvine\Irvine32.lib   # 应为 True
```

2）解压要调试的工程包（目录已存在就跳过，不要重复解压）：

```powershell
Expand-Archive -LiteralPath Project32_VS2022.zip -DestinationPath .
```

3）64 位样本先补栈对齐，否则一运行就 `0xC0000005`，见 4.1。

## 1. 用 Visual Studio 调试（推荐）

1. 打开对应解决方案：`Project32_VS2022\Project.sln` 或 `Project64_VS2022\Project64.sln`。
   - VS2022 打开 v142/v143 工程可直接构建（本机 14.29/14.38/14.43 都在）；v145 工程用 VS2026 打开。
2. 工具栏把配置切成 **Debug**，平台选 **Win32**（32 位）或 **x64**（64 位）。Release 配置没有调试符号，不要用它排查。
3. 在 `main PROC` 后的第一条指令、以及 `mov sum,rax` / `mov finalVal,eax` 这类写入行按 **F9** 下断点。
4. **F5** 启动调试；**F10** 逐过程、**F11** 逐语句、**Shift+F11** 跳出、**Ctrl+F10** 运行到光标处、**Shift+F5** 停止。
5. 通过菜单 **调试 > 窗口** 打开需要的视图：
   - **寄存器**：看 `EAX/RAX`、`RIP`、`RSP`、标志位
   - **内存 > 内存 1**：地址栏输入 `&finalVal` 或 `&sum`（会按当前位宽显示 dword/qword）
   - **反汇编**：源码与机器码对照，适合确认 `mov sum,rax` 是否编译成 RIP 相对寻址
   - **调用堆栈**、**监视**：x64 样本没有 CRT，调用栈很浅属于正常现象
6. 断点命中后可点 **调试 > 逐指令**（反汇编窗口内单步），观察 x64 入口 `main` 的 `RSP` 是否为 8 mod 16。

各样本的预期观察点：

| 样本 | 观察位置 | 预期 |
| --- | --- | --- |
| `AddTwo.asm`（32 位） | 调用 `ExitProcess` 前 | `EAX = 0000000Bh`（5+6） |
| `AddSub2.asm`（32 位，需手工换工程项或命令行编译） | `mov finalVal,eax` 之后 | `finalVal = 00030000h`；`DumpRegs` 会在控制台打印寄存器 |
| `AddTwoSum_64.asm`（64 位） | `mov sum,rax` 之后 | `RAX = 000000000000000Bh`，`sum` 同为 0Bh |

调试输出路径（容易抓到上一次的旧 exe）：

- 32 位 Debug：`Project32_VS20xx\Debug\Project.exe`
- 64 位 Debug：`Project64_VS20xx\x64\Debug\Project.exe`

每个工程在 Debug 配置下还会生成 `<ProjectName>.lst` 汇编列表文件（`AssembledCodeListingFile` 设置），可直接对照源码与生成的指令/偏移。

## 2. 不建工程：命令行汇编 + 链接 + VS 调试

适合快速验证单个 `.asm`，也便于确认“是代码问题还是工程配置问题”。

32 位：

```bat
call "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars32.bat"
ml /c /coff /Zi /Fl /Fo AddTwo.obj AddTwo.asm
link /DEBUG /SUBSYSTEM:CONSOLE /OUT:AddTwo.exe AddTwo.obj ^
     irvine32.lib user32.lib kernel32.lib /LIBPATH:C:\Irvine
devenv /debugexe AddTwo.exe
```

64 位（注意 `/ENTRY:main`，样本没有 CRT 启动代码）：

```bat
call "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat"
ml64 /c /Zi /Fl /Fo AddTwoSum_64.obj AddTwoSum_64.asm
link /DEBUG /SUBSYSTEM:CONSOLE /ENTRY:main /OUT:AddTwoSum_64.exe AddTwoSum_64.obj
devenv /debugexe AddTwoSum_64.exe
```

`devenv /debugexe` 会以“无工程调试”方式打开 exe，因为有 `/Zi`，断点可以直接下在 `.asm` 源码行上。核对产物位数：

```bat
dumpbin /headers AddTwo.exe | findstr machine
:: 14C = x86，8664 = x64
```

## 3. 命令行调试器（可选，需先安装）

本机没有 cdb/windbg。安装方式：打开 Visual Studio Installer > 修改 > 单个组件，勾选 **Debugging Tools for Windows**；或用 Windows SDK 安装器勾选同名组件。装好后位于 `C:\Program Files (x86)\Windows Kits\10\Debuggers\x64\cdb.exe`。

```bat
cdb -o -g AddTwo.exe
0:000> bp AddTwo!main
0:000> g
0:000> r              :: 寄存器
0:000> u .            :: 反汇编当前地址起
0:000> p              :: 单步（逐过程）
0:000> t              :: 单步（逐指令）
0:000> dd finalVal L4 :: 32 位看 4 个 dword
0:000> dq sum L4      :: 64 位看 4 个 qword
0:000> .symfix; .reload
```

## 4. 本仓库特有的坑

### 4.1 64 位样本在 26100+ 直接崩溃（0xC0000005）

现象：编译链接都成功，运行立刻退出，`%ERRORLEVEL% = -1073741819`。CI 的 Windows Server 2025（build 26100）上已实测复现；本机 10.0.26300 属于同一内核家族，按同样方式处理。

原因：教材的 64 位模板在入口 `main` 里直接 `call ExitProcess`，既没有把 `RSP` 对齐到 16 字节，也没有预留 32 字节影子空间，不符合 Win64 ABI；从 Windows 11 24H2（build 26100）起，`ExitProcess` 内部 `wil` 代码使用 `movdqa` 对齐写，于是访问违例。

处理：在第一条指令前加标准序言（CI 也是这么修的）：

```asm
main proc
    sub rsp,28h        ; 32 字节影子空间 + 8 字节对齐
    mov rax,5
```

### 4.2 Project64_VS2019 的工程文件没有 MASM 源项

`Project64_VS2019\Project64_VS2015.vcxproj` 里没有任何 `<MASM Include=...>`（压缩包原件即如此），MSBuild 只链接不汇编，报 `LNK2019/LNK1561 unresolved external symbol main`。手工在 `Microsoft.Cpp.targets` 导入前补一行：

```xml
  <ItemGroup>
    <MASM Include="AddTwoSum_64.asm" />
  </ItemGroup>
```

### 4.3 Project32_VS2019 汇编的是 temp.asm

原包如此，工程里挂的不是 `AddTwo.asm`。要调试 `AddTwo.asm` 就换工程项或走第 2 节命令行。

### 4.4 不想写 C 盘

把工程里两处 `c:\Irvine` 改成仓库内的 `Irvine` 目录（MASM 的 `IncludePaths`、链接器的 `AdditionalLibraryDirectories`），或把 `Irvine\` 整个复制到 `C:\Irvine`。

### 4.5 32 位链接必须关闭 SAFESEH

工程里 `ImageHasSafeExceptionHandlers=false`（即 `/SAFESEH:NO`）。手工链接若忘了会报 `LNK2026: 模块对于 SAFE SEH 映像是不安全的`。

### 4.6 32/64 位输出目录不同

32 位 Debug 在工程根的 `Debug\`，64 位在 `x64\Debug\`。VS 里“生成成功”但跑起来还是旧行为时，先确认实际启动的是哪个 exe。

## 5. 常见错误对照

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `LNK1104 无法打开 irvine32.lib` | `C:\Irvine` 未解压 | 见第 0 步 |
| `LNK2019 无法解析的外部符号 main` | 64 位工程缺 MASM 项 / 缺 `/ENTRY:main` | 见 4.2、第 2 节 |
| `LNK2026 SAFE SEH` | 未关 SAFESEH | `/SAFESEH:NO` |
| 运行即 `0xC0000005`（64 位） | 入口栈未对齐 | 见 4.1 |
| 断点灰色、提示“尚未为该文档加载任何符号” | 用了 Release 配置，或 exe 与 pdb 不在一处 | 切 Debug 重新生成，确认 `.pdb` 与 exe 同目录 |
| 反汇编与源码行错位 | 优化过的 Release 二进制 | 用 Debug 配置调试 |
| `ml`/`ml64`/`link` 找不到 | 没进开发者命令提示 | 先执行 `vcvars32.bat` / `vcvars64.bat` |

## 6. 快速自检

```powershell
# 工具链在位
Test-Path 'C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat'
# 库在位
Test-Path C:\Irvine\Irvine32.lib, C:\Irvine\Irvine64.obj
# 产物位数（14C = x86，8664 = x64）
cmd /c '"C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat" && dumpbin /headers .\Project64_VS2022\x64\Debug\Project.exe | findstr machine'
```

相关文件：`.github/workflows/build-run-vs-matrix.yml`（VS2019/2022/2026 × x86/x64 的 CI 构建与运行矩阵，其中 4.1、4.2 两处修复也在 CI 里自动执行）。
