@echo off
chcp 65001 >nul
title Glow Fitness - Gate
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -Path '%~dp0' | Unblock-File; & '%~dp0GlowGate.ps1'"
if errorlevel 1 pause
