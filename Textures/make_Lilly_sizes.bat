@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Make Lilly sizes

rem Drag and drop an image onto this .bat file.
rem Creates Lilly_1024.png, Lilly_512.png, Lilly_256.png,
rem Lilly_128.png, Lilly_64.png and Lilly_32.png next to this .bat file.
rem Each output is exactly that many pixels square.
rem A 2px black outline is drawn in the transparent area, following
rem the alpha silhouette of the image. It is not a square border.
rem The original image pixels are drawn back on top, unchanged.
rem A non-square image is center-cropped to a square before resizing.
rem Double-clicking with no dropped file uses image_ea203065.png next to this .bat file, if present.

set "OUTDIR=%~dp0"
set "FAILED="

if "%~1"=="" goto :default

:loop
if "%~1"=="" goto :done
call :process "%~1"
shift
goto :loop

:default
if exist "%~dp0image_ea203065.png" goto :default_run
echo Drag and drop an image file onto this .bat file.
pause
exit /b 1

:default_run
call :process "%~dp0image_ea203065.png"
goto :done

:done
echo.
if defined FAILED goto :done_failed
echo Done. Files were saved to:
echo %OUTDIR%
pause
exit /b 0

:done_failed
echo Finished with errors. Check the messages above.
pause
exit /b 1

:process
set "INPUT=%~1"
echo Processing: "%~1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; Add-Type -AssemblyName System.Drawing; $src=$env:INPUT; $outDir=$env:OUTDIR; $img=[System.Drawing.Image]::FromFile($src); try { $side=[Math]::Min($img.Width,$img.Height); $sx=[int](($img.Width-$side)/2); $sy=[int](($img.Height-$side)/2); $matrix=New-Object System.Drawing.Imaging.ColorMatrix; $matrix.Matrix00=0; $matrix.Matrix11=0; $matrix.Matrix22=0; $attr=New-Object System.Drawing.Imaging.ImageAttributes; $attr.SetColorMatrix($matrix); try { foreach ($size in @(1024,512,256,128,64,32)) { $resized=New-Object System.Drawing.Bitmap($size,$size,[System.Drawing.Imaging.PixelFormat]::Format32bppArgb); try { $g=[System.Drawing.Graphics]::FromImage($resized); try { $g.Clear([System.Drawing.Color]::Transparent); $g.InterpolationMode=[System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic; $g.SmoothingMode=[System.Drawing.Drawing2D.SmoothingMode]::HighQuality; $g.PixelOffsetMode=[System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality; $g.CompositingQuality=[System.Drawing.Drawing2D.CompositingQuality]::HighQuality; $dest=New-Object System.Drawing.Rectangle(0,0,$size,$size); $g.DrawImage($img,$dest,$sx,$sy,$side,$side,[System.Drawing.GraphicsUnit]::Pixel) } finally { $g.Dispose() }; $final=New-Object System.Drawing.Bitmap($size,$size,[System.Drawing.Imaging.PixelFormat]::Format32bppArgb); try { $g=[System.Drawing.Graphics]::FromImage($final); try { $g.Clear([System.Drawing.Color]::Transparent); $g.InterpolationMode=[System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor; $g.PixelOffsetMode=[System.Drawing.Drawing2D.PixelOffsetMode]::None; $g.CompositingMode=[System.Drawing.Drawing2D.CompositingMode]::SourceOver; foreach ($dy in -2..2) { foreach ($dx in -2..2) { if ([Math]::Abs($dx) -eq 2 -and [Math]::Abs($dy) -eq 2) { continue }; $dest=New-Object System.Drawing.Rectangle($dx,$dy,$size,$size); $g.DrawImage($resized,$dest,0,0,$size,$size,[System.Drawing.GraphicsUnit]::Pixel,$attr) } }; $g.DrawImage($resized,0,0,$size,$size) } finally { $g.Dispose() }; $out=Join-Path $outDir ('Lilly_{0}.png' -f $size); $final.Save($out,[System.Drawing.Imaging.ImageFormat]::Png); Write-Host ('Created: {0} ({1}x{1})' -f $out,$size) } finally { $final.Dispose() } } finally { $resized.Dispose() } } } finally { $attr.Dispose() } } finally { $img.Dispose() }"
if not errorlevel 1 exit /b 0
echo Failed: "%~1"
set "FAILED=1"
exit /b 1
