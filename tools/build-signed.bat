@echo off
rem 一键编译并签名，产物为 entry\build\default\outputs\default\entry-default-signed.hap
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-signed.ps1" %*
