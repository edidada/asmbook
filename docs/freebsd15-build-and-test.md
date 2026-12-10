# FreeBSD 15.1 构建与运行记录

- 日期：2026-12-10
- 测试机：FreeBSD 15.1-RELEASE amd64（VM111，4 vCPU / 8 GiB）
- 分支：`freebsd`（基于 `ci`）

## 结论

仓库是 Irvine《Assembly Language for x86 Processors》的 Windows MASM 工程集合，依赖 Visual Studio 与 Irvine 库，FreeBSD 不适用，未构建。

## 内容与原因

- 245 个 `.asm`，配套 `Project32_VS2019/2022/2026`、`Project64_VS2019/2022/2026` 解决方案，以及 `Irvine.zip`。
- 构建需要 `ml.exe` / `ml64.exe`、Visual Studio 工程系统、Irvine32/Irvine64 库和 Win32 API。
- FreeBSD 没有 MASM 与 Visual Studio；JWasm 也不提供这些工程所需的 Windows 链接环境。
- 因此本轮只做仓库归档与分支处理，没有编译/运行结果。