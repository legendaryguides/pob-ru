@echo off
rem Starts Path of Building (PoE2, Russian) with translation reports:
rem   runtime\ru-report.txt - coverage of game data, written on start
rem   runtime\ru-ui-missing.txt - interface texts shown without a translation, written on exit
set POB_RU_REPORT=1
cd /d "%~dp0runtime"
start "" "Path{space}of{space}Building-PoE2.exe" ../src/Launch.lua
