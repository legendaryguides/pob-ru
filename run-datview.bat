@echo off
rem Starts Dat View, the data exporter (src\Export). Hold Ctrl while it starts to re-extract game files.
cd /d "%~dp0runtime"
start "" "Path{space}of{space}Building-PoE2.exe" ../src/Export/Launch.lua
