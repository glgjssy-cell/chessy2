@echo off
chcp 936 >nul
title 一键推送 - chessy2
cd /d "%~dp0"

echo ============================================
echo   一键推送：chess 项目 -^> chessy2 仓库
echo ============================================
echo.

where git >nul 2>nul
if errorlevel 1 (
  echo [错误] 未找到 git，请先安装 Git 并加入 PATH。
  goto :fail
)

echo [1/4] 当前变更：
git status --short
echo.

set "msg="
set /p "msg=请输入提交说明（直接回车则自动用当前时间）: "
if "%msg%"=="" set "msg=自动提交 %date% %time%"

echo.
echo [2/4] 暂存所有变更...
git add -A
if errorlevel 1 goto :fail

echo [3/4] 提交变更...
git diff --cached --quiet
if errorlevel 1 (
  git commit -m "%msg%"
  if errorlevel 1 goto :fail
) else (
  echo 没有需要提交的变更，跳过提交。
)

echo.
echo [4/4] 推送到 origin/main ...
git push origin main
if errorlevel 1 goto :fail

echo.
echo ===== 推送完成 =====
timeout /t 3 >nul
exit /b 0

:fail
echo.
echo ===== 操作失败，请查看上方错误信息 =====
pause
exit /b 1
