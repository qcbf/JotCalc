# AGENTS.md

## GitHub 发版

日常开发和修复在本地进行，最多编译本地 Release 包。只有用户在当前任务明确要求发版时，才可发布新的 GitHub 版本或执行触发发布的推送、打标签等操作。一次发版指令仅授权当次发布，后续修复需要用户再次明确要求发版。

## Windows 打包

完成新功能后，默认执行 Windows Release 打包。产物放在 `build/jotcalc-windows-x64.zip`，并生成对应的 `.sha256` 校验文件。Windows 本地打包不代表发布 GitHub 版本。
